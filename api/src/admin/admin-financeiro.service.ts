import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import {
  Periodo,
  faixasDoPeriodo,
  indiceDaFaixa,
  janelaDoPeriodo,
  reais,
  variacaoPercentual,
} from './periodo';

const SITUACOES = [
  'aguardando',
  'em_custodia',
  'liberado',
  'recusado',
  'expirado',
  'estornado',
  'cancelado',
] as const;

const MEIOS = ['pix', 'credito', 'debito'] as const;

/**
 * O painel financeiro (tela "Dinheiro").
 *
 * SOMENTE LEITURA, e de propósito. Mexer em pagamento é do fluxo de compra
 * (PagamentosService); o administrador aqui observa, não corrige. A correção
 * manual de um pagamento seria uma operação com dupla confirmação e trilha
 * própria, e não pertence a uma tela de acompanhamento.
 *
 * Nenhum valor é calculado aqui: tudo vem do que `transacao` e `pagamento` já
 * gravaram. A regra de comissão mora em `comum/calculo-financeiro.ts` e este
 * serviço não a repete — somar o que foi registrado não pode divergir dela.
 */
@Injectable()
export class AdminFinanceiroService {
  constructor(private readonly prisma: PrismaService) {}

  async resumo(periodo: Periodo, agora: Date = new Date()) {
    const janela = janelaDoPeriodo(periodo, agora);
    const faixas = faixasDoPeriodo(periodo, janela);
    const dentro = { gte: janela.desde, lte: janela.ate };
    const daquiUmaHora = new Date(agora.getTime() + 3_600_000);

    const [
      atual,
      anterior,
      transacoes,
      porSituacao,
      custodia,
      liberado,
      estornado,
      pixAExpirar,
      porMeio,
      eventos,
    ] = await Promise.all([
      this.prisma.transacao.aggregate({
        where: { criadoEm: dentro },
        _sum: { totalPlataforma: true, valorCompra: true },
      }),
      this.prisma.transacao.aggregate({
        where: { criadoEm: { gte: janela.anteriorDesde, lt: janela.desde } },
        _sum: { totalPlataforma: true, valorCompra: true },
      }),
      this.prisma.transacao.findMany({
        where: { criadoEm: dentro },
        select: {
          criadoEm: true,
          comissaoComprador: true,
          comissaoVendedor: true,
          comissaoTransporte: true,
          totalPlataforma: true,
        },
      }),
      this.prisma.pagamento.groupBy({
        by: ['situacao'],
        where: { criadoEm: dentro },
        _count: { _all: true },
      }),
      // Custódia e Pix a expirar são ESTOQUE de agora, não fluxo do período:
      // o dinheiro parado hoje não depende da janela escolhida.
      this.prisma.pagamento.aggregate({
        where: { situacao: 'em_custodia' },
        _sum: { valorTotal: true },
        _count: { _all: true },
      }),
      this.prisma.pagamento.aggregate({
        where: { situacao: 'liberado', liberadoEm: dentro },
        _sum: { valorTotal: true },
        _count: { _all: true },
      }),
      this.prisma.pagamento.aggregate({
        where: { situacao: 'estornado', atualizadoEm: dentro },
        _sum: { valorTotal: true },
        _count: { _all: true },
      }),
      this.prisma.pagamento.aggregate({
        where: {
          situacao: 'aguardando',
          meio: 'pix',
          pixExpiraEm: { gte: agora, lte: daquiUmaHora },
        },
        _sum: { valorTotal: true },
        _count: { _all: true },
      }),
      this.prisma.pagamento.groupBy({
        by: ['meio'],
        where: { criadoEm: dentro },
        _count: { _all: true },
      }),
      this.prisma.pagamentoEvento.findMany({
        orderBy: { criadoEm: 'desc' },
        take: 20,
        include: {
          pagamento: {
            select: { coletaId: true, valorTotal: true, simulado: true },
          },
        },
      }),
    ]);

    // ---- gráfico de receita por faixa, por origem da comissão ----
    const serie = faixas.map((f) => ({
      inicio: f.inicio.toISOString(),
      fim: f.fim.toISOString(),
      comprador: 0,
      vendedor: 0,
      transporte: 0,
      total: 0,
    }));
    let origemComprador = 0;
    let origemVendedor = 0;
    let origemTransporte = 0;
    for (const t of transacoes) {
      const comprador = Number(t.comissaoComprador ?? 0);
      const vendedor = Number(t.comissaoVendedor ?? 0);
      const transporte = Number(t.comissaoTransporte ?? 0);
      origemComprador += comprador;
      origemVendedor += vendedor;
      origemTransporte += transporte;

      const i = indiceDaFaixa(t.criadoEm, faixas);
      if (i >= 0) {
        serie[i].comprador += comprador;
        serie[i].vendedor += vendedor;
        serie[i].transporte += transporte;
        serie[i].total += Number(t.totalPlataforma ?? 0);
      }
    }
    for (const s of serie) {
      s.comprador = reais(s.comprador);
      s.vendedor = reais(s.vendedor);
      s.transporte = reais(s.transporte);
      s.total = reais(s.total);
    }

    // ---- funil e meios: toda chave existe, mesmo com zero ----
    const funil: Record<string, number> = {};
    for (const s of SITUACOES) funil[s] = 0;
    for (const linha of porSituacao) {
      funil[linha.situacao] = linha._count._all;
    }

    const meios: Record<string, number> = {};
    for (const m of MEIOS) meios[m] = 0;
    for (const linha of porMeio) meios[linha.meio] = linha._count._all;

    const receita = reais(atual._sum.totalPlataforma);
    const volume = reais(atual._sum.valorCompra);

    return {
      periodo,
      desde: janela.desde.toISOString(),
      ate: janela.ate.toISOString(),
      indicadores: {
        receita: {
          valor: receita,
          variacao: variacaoPercentual(
            receita,
            reais(anterior._sum.totalPlataforma),
          ),
        },
        volume: {
          valor: volume,
          variacao: variacaoPercentual(
            volume,
            reais(anterior._sum.valorCompra),
          ),
        },
        taxa: volume > 0 ? Math.round((receita / volume) * 1000) / 10 : null,
        emCustodia: {
          valor: reais(custodia._sum.valorTotal),
          quantidade: custodia._count._all,
        },
        liberado: {
          valor: reais(liberado._sum.valorTotal),
          quantidade: liberado._count._all,
        },
        estornado: {
          valor: reais(estornado._sum.valorTotal),
          quantidade: estornado._count._all,
        },
        pixAExpirar: {
          valor: reais(pixAExpirar._sum.valorTotal),
          quantidade: pixAExpirar._count._all,
        },
      },
      serie,
      origemReceita: {
        comprador: reais(origemComprador),
        vendedor: reais(origemVendedor),
        transporte: reais(origemTransporte),
      },
      funil,
      meios,
      livroRazao: eventos.map((e) => ({
        id: e.id,
        em: e.criadoEm.toISOString(),
        coletaId: e.pagamento?.coletaId ?? null,
        de: e.de,
        para: e.para,
        ator: e.ator,
        valor: reais(e.pagamento?.valorTotal),
        detalhe: e.detalhe,
        simulado: e.simulado,
      })),
    };
  }
}
