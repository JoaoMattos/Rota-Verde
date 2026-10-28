import { Injectable, NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { PedidosService } from '../pedidos/pedidos.service';
import {
  DESCRICAO_STATUS,
  ROTULO_STATUS,
  STATUS_PEDIDO,
  StatusPedido,
  idDoNumero,
  montarFluxo,
  numeroDoPedido,
} from '../pedidos/fluxo';
import { TAXA_COMPRA, TAXA_TRANSPORTE, TAXA_VENDA } from '../comum/calculo-financeiro';
import { AdminEventosService } from './admin-eventos.service';
import { AdminAnunciosService } from './admin-anuncios.service';
import { mascararCpf } from './admin-contas.service';
import { montarCsv } from './csv';
import { nomeDoArquivoDoDocumento } from '../documentos/documentos.service';
import { gerarPdfDanfe, gerarPdfMtr } from '../documentos/pdf/gerar-pdf';
import { reais } from './periodo';

export interface FiltroPedidos {
  busca?: string;
  status?: string;
  logistica?: string;
  desde?: string;
  ate?: string;
  pagina?: number;
  tamanho?: number;
}

export const LIMITE_EXPORTACAO_PEDIDOS = 10_000;

export const ROTULO_LOGISTICA: Record<string, string> = {
  retirada: 'Retirada pelo comprador',
  entrega_gerador: 'Entrega pelo vendedor',
  terceirizada: 'Transportadora',
};

const ROTULO_ORIGEM: Record<string, string> = {
  preco_fixo: 'Preço fixo aceito',
  proposta: 'Proposta de preço aceita',
  reconstituido: 'Reconstituído do histórico',
};

/** Folga nas bordas da janela do pedido: os carimbos vêm de tabelas diferentes. */
const FOLGA_MS = 5 * 60_000;

const pessoaCurta = { select: { id: true, nomeCompleto: true, email: true } } as const;

const SELECAO_LISTA = {
  id: true,
  coletaId: true,
  compradorId: true,
  status: true,
  origem: true,
  iniciadoEm: true,
  encerradoEm: true,
  atualizadoEm: true,
  motivoEncerramento: true,
  comprador: pessoaCurta,
  vendedor: pessoaCurta,
  coleta: {
    select: {
      tipoLogistica: true,
      precoFinal: true,
      precoSugerido: true,
      precoFrete: true,
      transportadora: pessoaCurta,
      materiais: { select: { descricao: true } },
      pagamentos: {
        orderBy: { id: 'desc' },
        select: {
          id: true,
          compradorId: true,
          situacao: true,
          meio: true,
          valorTotal: true,
          criadoEm: true,
        },
      },
      documentos: { select: { tipo: true, situacao: true, pagamentoId: true } },
    },
  },
} satisfies Prisma.PedidoSelect;

type LinhaPedido = Prisma.PedidoGetPayload<{ select: typeof SELECAO_LISTA }>;

const nomeDe = (p: { id: number; nomeCompleto: string } | null | undefined) =>
  p ? { id: p.id, nome: p.nomeCompleto } : null;

/** O pedido existe de `iniciadoEm` até `encerradoEm` (ou agora), com folga. */
function janelaDo(p: { iniciadoEm: Date; encerradoEm: Date | null }) {
  return {
    gte: new Date(p.iniciadoEm.getTime() - FOLGA_MS),
    ...(p.encerradoEm ? { lte: new Date(p.encerradoEm.getTime() + FOLGA_MS) } : {}),
  };
}

const ultimoDe = <T>(lista: T[]): T | undefined => lista[lista.length - 1];

const naJanela = (d: Date, j: { gte: Date; lte?: Date }) =>
  d >= j.gte && (!j.lte || d <= j.lte);

export function resumoDoPedido(p: LinhaPedido) {
  const janela = janelaDo(p);
  const pagamentos = p.coleta.pagamentos.filter(
    (pg) => pg.compradorId === p.compradorId && naJanela(pg.criadoEm, janela),
  );
  const ids = new Set(pagamentos.map((pg) => pg.id));
  const ultimo = pagamentos[0] ?? null;
  const status = p.status as StatusPedido;
  return {
    id: p.id,
    numero: numeroDoPedido(p.id),
    status,
    statusRotulo: ROTULO_STATUS[status] ?? p.status,
    origem: p.origem,
    coletaId: p.coletaId,
    comprador: nomeDe(p.comprador),
    vendedor: nomeDe(p.vendedor),
    transportadora: nomeDe(p.coleta.transportadora),
    logistica: p.coleta.tipoLogistica,
    materiais: p.coleta.materiais.map((m) => m.descricao).join(', '),
    valorMaterial: reais(p.coleta.precoFinal ?? p.coleta.precoSugerido),
    frete: p.coleta.precoFrete === null ? null : reais(p.coleta.precoFrete),
    pagamento: ultimo
      ? { situacao: ultimo.situacao, meio: ultimo.meio, valor: reais(ultimo.valorTotal) }
      : null,
    documentos: p.coleta.documentos
      .filter((d) => d.pagamentoId !== null && ids.has(d.pagamentoId))
      .map((d) => ({ tipo: d.tipo, situacao: d.situacao })),
    iniciadoEm: p.iniciadoEm.toISOString(),
    encerradoEm: p.encerradoEm?.toISOString() ?? null,
    atualizadoEm: p.atualizadoEm.toISOString(),
    motivoEncerramento: p.motivoEncerramento,
  };
}

/**
 * PEDIDOS NO PAINEL — cada compra, com número, status e todos os dados dela.
 *
 * Quem cria e anda com o pedido é `PedidosService`; aqui só se lê. Antes de
 * listar, porém, o painel pede uma sincronização das compras pendentes (no
 * máximo uma por minuto): é a rede de segurança para o que muda sem passar
 * por uma escrita, como a compra que expira por prazo ao ser consultada.
 */
@Injectable()
export class AdminPedidosService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly pedidos: PedidosService,
    private readonly eventos: AdminEventosService,
    private readonly anuncios: AdminAnunciosService,
  ) {}

  montarFiltro(f: FiltroPedidos): Prisma.PedidoWhereInput {
    const e: Prisma.PedidoWhereInput[] = [];
    if (f.status && (STATUS_PEDIDO as readonly string[]).includes(f.status)) {
      e.push({ status: f.status });
    }
    if (f.logistica && ROTULO_LOGISTICA[f.logistica]) {
      e.push({ coleta: { tipoLogistica: f.logistica as any } });
    }
    if (f.desde || f.ate) {
      e.push({
        iniciadoEm: {
          ...(f.desde ? { gte: new Date(f.desde) } : {}),
          ...(f.ate ? { lte: new Date(f.ate) } : {}),
        },
      });
    }
    const busca = f.busca?.trim();
    if (busca) {
      const numero = idDoNumero(busca);
      const pessoa = (texto: string): Prisma.UsuarioWhereInput => ({
        OR: [
          { nomeCompleto: { contains: texto } },
          { email: { contains: texto } },
          { cnpj: { contains: texto } },
          { empresa: { razaoSocial: { contains: texto } } },
        ],
      });
      e.push(
        numero !== null
          ? { OR: [{ id: numero }, { coletaId: numero }] }
          : {
              OR: [
                { comprador: pessoa(busca) },
                { vendedor: pessoa(busca) },
                { coleta: { materiais: { some: { descricao: { contains: busca } } } } },
                { coleta: { enderecoOrigem: { contains: busca } } },
              ],
            },
      );
    }
    return e.length > 0 ? { AND: e } : {};
  }

  async listar(f: FiltroPedidos) {
    const pagina = f.pagina ?? 1;
    const tamanho = f.tamanho ?? 25;
    const sincronizacao = await this.pedidos.sincronizarPendentesSeVencido();
    try {
      const where = this.montarFiltro(f);
      const [total, linhas, porStatus] = await Promise.all([
        this.prisma.pedido.count({ where }),
        this.prisma.pedido.findMany({
          where,
          orderBy: { id: 'desc' },
          skip: (pagina - 1) * tamanho,
          take: tamanho,
          select: SELECAO_LISTA,
        }),
        // Sem o filtro de status: as fichas servem para trocar de status.
        this.prisma.pedido.groupBy({
          by: ['status'],
          where: this.montarFiltro({ ...f, status: undefined }),
          _count: { _all: true },
        }),
      ]);
      const contagem = Object.fromEntries(STATUS_PEDIDO.map((s) => [s, 0])) as Record<string, number>;
      for (const g of porStatus) contagem[g.status] = g._count._all;
      return {
        disponivel: true,
        motivo: null,
        sincronizacao,
        pagina,
        tamanho,
        total,
        porStatus: contagem,
        itens: linhas.map(resumoDoPedido),
      };
    } catch (e) {
      if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === 'P2021') {
        return {
          disponivel: false,
          motivo:
            'A tabela pedido ainda não existe no banco. Rode backend/db/migration-pedido.sql no phpMyAdmin.',
          sincronizacao,
          pagina,
          tamanho,
          total: 0,
          porStatus: Object.fromEntries(STATUS_PEDIDO.map((s) => [s, 0])),
          itens: [],
        };
      }
      throw e;
    }
  }

  async sincronizarAgora() {
    return this.pedidos.sincronizarPendentes('Sincronização pedida no painel');
  }

  async detalhar(id: number) {
    const pedido = await this.prisma.pedido.findUnique({
      where: { id },
      include: { eventos: { orderBy: { criadoEm: 'asc' } } },
    });
    if (!pedido) throw new NotFoundException(`Pedido ${numeroDoPedido(id)} não encontrado`);

    const janela = janelaDo(pedido);
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: pedido.coletaId },
      select: {
        id: true,
        status: true,
        modeloPreco: true,
        precoSugerido: true,
        precoFinal: true,
        precoFrete: true,
        freteSugerido: true,
        tipoLogistica: true,
        transportadoraId: true,
        enderecoOrigem: true,
        enderecoDestino: true,
        quantidadeEstimada: true,
        observacoes: true,
        agendadaPara: true,
        finalizadaEm: true,
        canceladaEm: true,
        motivoCancelamento: true,
        criadoEm: true,
        materiais: {
          select: {
            descricao: true,
            categoria: true,
            quantidadeEstimadaKg: true,
            quantidadeRealKg: true,
          },
        },
      },
    });
    if (!coleta) throw new NotFoundException(`A coleta do pedido ${numeroDoPedido(id)} não existe mais`);

    const [pagamentos, negociacoes, propostas, reserva, avaliacoes, fotos] = await Promise.all([
      this.prisma.pagamento.findMany({
        where: { coletaId: coleta.id, compradorId: pedido.compradorId, criadoEm: janela },
        orderBy: { id: 'asc' },
        select: {
          id: true,
          meio: true,
          situacao: true,
          simulado: true,
          provedor: true,
          valorMaterial: true,
          valorFrete: true,
          comissaoComprador: true,
          valorTotal: true,
          tipoLogistica: true,
          cartaoBandeira: true,
          cartaoFinal: true,
          cartaoParcelas: true,
          tentativa: true,
          motivoRecusa: true,
          criadoEm: true,
          pagoEm: true,
          liberadoEm: true,
          encerradoEm: true,
          eventos: {
            orderBy: { criadoEm: 'asc' },
            select: { id: true, de: true, para: true, ator: true, detalhe: true, criadoEm: true },
          },
        },
      }),
      this.prisma.negociacao.findMany({
        where: {
          coletaId: coleta.id,
          proponenteId: { in: [pedido.compradorId, pedido.vendedorId] },
          criadoEm: { lte: janela.lte ?? new Date() },
        },
        orderBy: { criadoEm: 'asc' },
        select: {
          id: true,
          valorProposto: true,
          status: true,
          rodada: true,
          proponenteId: true,
          criadoEm: true,
          respondidaEm: true,
        },
      }),
      this.prisma.propostaTransporte.findMany({
        where: { coletaId: coleta.id, criadoEm: janela },
        orderBy: { criadoEm: 'asc' },
        select: {
          id: true,
          status: true,
          modeloPrecoTransporte: true,
          valorFrete: true,
          valorFretePropostos: true,
          prazoEstimado: true,
          transportadoraId: true,
          criadoEm: true,
          respondidaEm: true,
        },
      }),
      this.prisma.disponibilidade.findFirst({
        where: { coletaId: coleta.id, reservadoPor: pedido.compradorId },
        orderBy: { reservadoEm: 'desc' },
        select: {
          dia: true,
          horaInicio: true,
          horaFim: true,
          reservadoEm: true,
          confirmado: true,
          tiposLogistica: true,
        },
      }),
      this.prisma.avaliacao.findMany({
        where: { coletaId: coleta.id, criadoEm: janela },
        select: {
          nota: true,
          comentario: true,
          criadoEm: true,
          avaliador: { select: { id: true, nomeCompleto: true } },
          avaliado: { select: { id: true, nomeCompleto: true } },
        },
      }),
      this.fotosDeEntrega(coleta.id),
    ]);

    const idsPagamento = pagamentos.map((p) => p.id);
    const [transacao, documentos] = await Promise.all([
      idsPagamento.length > 0
        ? this.prisma.transacao.findFirst({ where: { pagamentoId: { in: idsPagamento } } })
        : Promise.resolve(null),
      idsPagamento.length > 0
        ? this.prisma.documento.findMany({
            where: { pagamentoId: { in: idsPagamento } },
            orderBy: { id: 'asc' },
            select: {
              id: true,
              tipo: true,
              situacao: true,
              ambiente: true,
              simulado: true,
              aviso: true,
              numero: true,
              serie: true,
              chaveAcesso: true,
              motivoRecusa: true,
              pendencias: true,
              tentativa: true,
              emitidoEm: true,
              criadoEm: true,
              eventos: {
                orderBy: { criadoEm: 'asc' },
                select: { id: true, de: true, para: true, ator: true, detalhe: true, criadoEm: true },
              },
            },
          })
        : Promise.resolve([]),
    ]);
    const comConteudo = new Set(
      documentos.length > 0
        ? (
            await this.prisma.documento.findMany({
              where: { id: { in: documentos.map((d) => d.id) }, conteudo: { not: null } },
              select: { id: true },
            })
          ).map((d) => d.id)
        : [],
    );

    const idsPartes = [
      pedido.compradorId,
      pedido.vendedorId,
      coleta.transportadoraId,
      ...propostas.map((p) => p.transportadoraId),
    ].filter((x): x is number => !!x);
    const partes = await this.partes(idsPartes);
    const nome = (uid: number | null) => (uid ? partes.get(uid)?.nome ?? `conta #${uid}` : null);

    const status = pedido.status as StatusPedido;
    const valorMaterial = reais(coleta.precoFinal ?? coleta.precoSugerido);
    const freteEfetivo =
      transacao?.valorFrete !== undefined && transacao?.valorFrete !== null
        ? reais(transacao.valorFrete)
        : ultimoDe(pagamentos)?.valorFrete !== undefined && ultimoDe(pagamentos)?.valorFrete !== null
          ? reais(ultimoDe(pagamentos)!.valorFrete)
          : coleta.precoFrete === null
            ? null
            : reais(coleta.precoFrete);
    const entrouEmTransporte = pedido.eventos.find((e) => e.para === 'em_transporte')?.criadoEm ?? null;
    const negAceita = ultimoDe(negociacoes.filter((n) => n.status === 'aceita')) ?? null;

    const [linhaDoTempo, requisicoes] = await Promise.all([
      this.eventos.listar({
        coletaId: coleta.id,
        desde: janela.gte,
        ate: janela.lte ?? new Date(),
        limite: 300,
      }),
      this.anuncios.requisicoesDaColeta(
        coleta.id,
        {
          pagamentos: idsPagamento,
          negociacoes: negociacoes.map((n) => n.id),
          propostas: propostas.map((p) => p.id),
          documentos: documentos.map((d) => d.id),
        },
        janela.gte,
      ),
    ]);

    return {
      pedido: {
        id: pedido.id,
        numero: numeroDoPedido(pedido.id),
        status,
        statusRotulo: ROTULO_STATUS[status] ?? pedido.status,
        statusDescricao: DESCRICAO_STATUS[status] ?? null,
        origem: pedido.origem,
        origemRotulo: ROTULO_ORIGEM[pedido.origem] ?? pedido.origem,
        coletaId: coleta.id,
        iniciadoEm: pedido.iniciadoEm.toISOString(),
        encerradoEm: pedido.encerradoEm?.toISOString() ?? null,
        atualizadoEm: pedido.atualizadoEm.toISOString(),
        motivoEncerramento: pedido.motivoEncerramento,
      },
      fluxo: montarFluxo(status, coleta.tipoLogistica, pedido.eventos, pedido.origem === 'reconstituido'),
      historico: pedido.eventos.map((e) => ({
        id: e.id,
        de: e.de,
        deRotulo: e.de ? ROTULO_STATUS[e.de as StatusPedido] ?? e.de : null,
        para: e.para,
        paraRotulo: ROTULO_STATUS[e.para as StatusPedido] ?? e.para,
        detalhe: e.detalhe,
        em: e.criadoEm.toISOString(),
      })),
      geral: {
        coletaStatus: coleta.status,
        modeloPreco: coleta.modeloPreco,
        valorMaterial,
        precoAnunciado: coleta.precoSugerido === null ? null : reais(coleta.precoSugerido),
        valorNegociado: negAceita ? reais(negAceita.valorProposto) : null,
        freteAnunciado: coleta.precoFrete === null ? null : reais(coleta.precoFrete),
        freteSugerido: coleta.freteSugerido === null ? null : reais(coleta.freteSugerido),
        quantidadeEstimada: coleta.quantidadeEstimada,
        materiais: coleta.materiais.map((m) => ({
          descricao: m.descricao,
          categoria: m.categoria,
          estimadoKg: m.quantidadeEstimadaKg === null ? null : Number(m.quantidadeEstimadaKg),
          realKg: m.quantidadeRealKg === null ? null : Number(m.quantidadeRealKg),
        })),
        observacoes: coleta.observacoes,
        anunciadoEm: coleta.criadoEm.toISOString(),
        negociacoes: negociacoes.map((n) => ({
          id: n.id,
          valor: reais(n.valorProposto),
          status: n.status,
          rodada: n.rodada,
          proponente: n.proponenteId === pedido.compradorId ? 'comprador' : 'vendedor',
          criadoEm: n.criadoEm.toISOString(),
          respondidaEm: n.respondidaEm?.toISOString() ?? null,
        })),
      },
      vendedor: partes.get(pedido.vendedorId) ?? null,
      comprador: partes.get(pedido.compradorId) ?? null,
      transporte: {
        modalidade: coleta.tipoLogistica,
        modalidadeRotulo: coleta.tipoLogistica ? ROTULO_LOGISTICA[coleta.tipoLogistica] : 'Ainda não escolhida',
        responsavel:
          coleta.tipoLogistica === 'retirada'
            ? 'Comprador (retira no local)'
            : coleta.tipoLogistica === 'entrega_gerador'
              ? 'Vendedor (entrega com meios próprios)'
              : coleta.tipoLogistica === 'terceirizada'
                ? coleta.transportadoraId
                  ? 'Transportadora contratada'
                  : 'Transportadora (aguardando aceite do frete)'
                : null,
        transportadora: coleta.transportadoraId ? partes.get(coleta.transportadoraId) ?? null : null,
        valorFrete: freteEfetivo,
        propostas: propostas.map((p) => ({
          id: p.id,
          status: p.status,
          modelo: p.modeloPrecoTransporte === 'negociavel' ? 'Leilão' : 'Preço fixo',
          valor: p.valorFrete === null ? null : reais(p.valorFrete),
          valorProposto: p.valorFretePropostos === null ? null : reais(p.valorFretePropostos),
          prazo: p.prazoEstimado,
          transportadora: p.transportadoraId ? { id: p.transportadoraId, nome: nome(p.transportadoraId) } : null,
          criadoEm: p.criadoEm.toISOString(),
          respondidaEm: p.respondidaEm?.toISOString() ?? null,
        })),
      },
      entrega: {
        janela: reserva
          ? {
              dia: reserva.dia.toISOString().slice(0, 10),
              inicio: reserva.horaInicio.toISOString().slice(11, 16),
              fim: reserva.horaFim.toISOString().slice(11, 16),
              reservadaEm: reserva.reservadoEm?.toISOString() ?? null,
              confirmada: reserva.confirmado,
            }
          : null,
        agendadaPara: coleta.agendadaPara?.toISOString() ?? null,
        origem: coleta.enderecoOrigem,
        destino: coleta.enderecoDestino,
        emTransporteDesde: entrouEmTransporte?.toISOString() ?? null,
        finalizadaEm: coleta.status === 'finalizada' ? coleta.finalizadaEm?.toISOString() ?? null : null,
        confirmadaPor: coleta.status === 'finalizada' ? nome(pedido.compradorId) : null,
        fotosDeEntrega: coleta.status === 'finalizada' ? fotos : 0,
        pesoRealKg: coleta.materiais.some((m) => m.quantidadeRealKg !== null)
          ? coleta.materiais.reduce((s, m) => s + Number(m.quantidadeRealKg ?? 0), 0)
          : null,
        avaliacoes: avaliacoes.map((a) => ({
          nota: a.nota,
          comentario: a.comentario,
          criadoEm: a.criadoEm.toISOString(),
          avaliador: nomeDe(a.avaliador),
          avaliado: nomeDe(a.avaliado),
        })),
      },
      pagamento: {
        situacaoAtual: ultimoDe(pagamentos)?.situacao ?? null,
        cobrancas: pagamentos.map((p) => ({
          id: p.id,
          meio: p.meio,
          situacao: p.situacao,
          simulado: p.simulado,
          provedor: p.provedor,
          valorMaterial: reais(p.valorMaterial),
          valorFrete: p.valorFrete === null ? null : reais(p.valorFrete),
          comissaoComprador: reais(p.comissaoComprador),
          valorTotal: reais(p.valorTotal),
          cartao: p.cartaoFinal ? `${p.cartaoBandeira ?? 'cartão'} final ${p.cartaoFinal}` : null,
          parcelas: p.cartaoParcelas,
          tentativa: p.tentativa,
          motivoRecusa: p.motivoRecusa,
          criadoEm: p.criadoEm.toISOString(),
          pagoEm: p.pagoEm?.toISOString() ?? null,
          liberadoEm: p.liberadoEm?.toISOString() ?? null,
          encerradoEm: p.encerradoEm?.toISOString() ?? null,
          eventos: p.eventos.map((e) => ({ ...e, criadoEm: e.criadoEm.toISOString() })),
        })),
      },
      comissao: {
        regra: { compra: TAXA_COMPRA, venda: TAXA_VENDA, transporte: TAXA_TRANSPORTE },
        transacao: transacao
          ? {
              valorCompra: reais(transacao.valorCompra),
              comissaoComprador: reais(transacao.comissaoComprador),
              comissaoVendedor: reais(transacao.comissaoVendedor),
              valorFrete: transacao.valorFrete === null ? null : reais(transacao.valorFrete),
              freteAbsorvidoVendedor:
                transacao.freteAbsorvidoVendedor === null ? null : reais(transacao.freteAbsorvidoVendedor),
              comissaoTransporte:
                transacao.comissaoTransporte === null ? null : reais(transacao.comissaoTransporte),
              totalPlataforma: reais(transacao.totalPlataforma),
              liquidoVendedor:
                Math.round(
                  (reais(transacao.valorCompra) -
                    reais(transacao.comissaoVendedor) -
                    (transacao.freteAbsorvidoVendedor === null ? 0 : reais(transacao.freteAbsorvidoVendedor))) *
                    100,
                ) / 100,
              repasseTransportadora:
                transacao.valorFrete === null
                  ? null
                  : Math.round(
                      (reais(transacao.valorFrete) - reais(transacao.comissaoTransporte ?? 0)) * 100,
                    ) / 100,
              registradaEm: transacao.criadoEm.toISOString(),
            }
          : null,
      },
      documentos: documentos.map((d) => ({
        id: d.id,
        tipo: d.tipo,
        situacao: d.situacao,
        ambiente: d.ambiente,
        simulado: d.simulado,
        aviso: d.aviso,
        numero: d.numero,
        serie: d.serie,
        chaveAcesso: d.chaveAcesso,
        motivoRecusa: d.motivoRecusa,
        pendencias: Array.isArray(d.pendencias) ? d.pendencias.length : 0,
        tentativa: d.tentativa,
        emitidoEm: d.emitidoEm?.toISOString() ?? null,
        criadoEm: d.criadoEm.toISOString(),
        temConteudo: comConteudo.has(d.id),
        eventos: d.eventos.map((e) => ({ ...e, criadoEm: e.criadoEm.toISOString() })),
      })),
      linhaDoTempo: linhaDoTempo.itens,
      requisicoes,
    };
  }

  /**
   * O XML da NF-e ou o JSON do MTR, com o aviso de simulação junto — o mesmo
   * embrulho que o participante recebe em GET /documentos/item/:id.
   */
  async conteudoDoDocumento(pedidoId: number, documentoId: number) {
    const d = await this.documentoDoPedido(pedidoId, documentoId);
    return {
      id: d.id,
      pedido: numeroDoPedido(pedidoId),
      tipo: d.tipo,
      situacao: d.situacao,
      contentType: d.contentType ?? 'text/plain; charset=utf-8',
      nomeArquivo: nomeDoArquivoDoDocumento(d),
      simulado: d.simulado,
      aviso: d.aviso,
      conteudo: d.conteudo as string,
    };
  }

  /** O DANFE ou o MTR impresso, gerado na hora como em documentos.service. */
  async pdfDoDocumento(pedidoId: number, documentoId: number) {
    const d = await this.documentoDoPedido(pedidoId, documentoId);
    const arquivo =
      d.tipo === 'nfe'
        ? await gerarPdfDanfe(d.conteudo as string)
        : await gerarPdfMtr(d.conteudo as string, d.codigoBarras ?? null);
    return {
      arquivo,
      nomeArquivo: nomeDoArquivoDoDocumento(d)
        .replace(/-nfe\.xml$/i, '-danfe.pdf')
        .replace(/\.(xml|json)$/i, '.pdf'),
    };
  }

  /** O documento, só se for deste pedido: o painel não serve o que é de outra compra. */
  private async documentoDoPedido(pedidoId: number, documentoId: number) {
    const pedido = await this.prisma.pedido.findUnique({ where: { id: pedidoId } });
    if (!pedido) throw new NotFoundException(`Pedido ${numeroDoPedido(pedidoId)} não encontrado`);
    const doc = await this.prisma.documento.findUnique({
      where: { id: documentoId },
      select: {
        id: true,
        coletaId: true,
        tipo: true,
        situacao: true,
        simulado: true,
        aviso: true,
        numero: true,
        chaveAcesso: true,
        codigoBarras: true,
        contentType: true,
        conteudo: true,
        pagamento: { select: { compradorId: true, criadoEm: true } },
      },
    });
    const doPedido =
      !!doc &&
      doc.coletaId === pedido.coletaId &&
      !!doc.pagamento &&
      doc.pagamento.compradorId === pedido.compradorId &&
      naJanela(doc.pagamento.criadoEm, janelaDo(pedido));
    if (!doc || !doPedido) {
      throw new NotFoundException(`Documento #${documentoId} não pertence ao pedido ${numeroDoPedido(pedidoId)}`);
    }
    if (!doc.conteudo) {
      throw new NotFoundException('Este documento não tem conteúdo: a emissão não chegou a produzir arquivo.');
    }
    return doc;
  }

  async exportar(f: FiltroPedidos) {
    const linhas = await this.prisma.pedido.findMany({
      where: this.montarFiltro(f),
      orderBy: { id: 'asc' },
      take: LIMITE_EXPORTACAO_PEDIDOS,
      select: SELECAO_LISTA,
    });
    const itens = linhas.map(resumoDoPedido);
    const csv = montarCsv(
      [
        'numero',
        'status',
        'origem',
        'iniciado_em',
        'encerrado_em',
        'comprador',
        'comprador_email',
        'vendedor',
        'vendedor_email',
        'transportadora',
        'logistica',
        'materiais',
        'valor_material',
        'frete',
        'pagamento',
        'meio',
        'total_cobrado',
        'coleta_id',
        'motivo_encerramento',
      ],
      linhas.map((l, i) => {
        const r = itens[i];
        return [
          r.numero,
          r.statusRotulo,
          r.origem,
          l.iniciadoEm,
          l.encerradoEm,
          r.comprador?.nome ?? '',
          l.comprador?.email ?? '',
          r.vendedor?.nome ?? '',
          l.vendedor?.email ?? '',
          r.transportadora?.nome ?? '',
          r.logistica ? ROTULO_LOGISTICA[r.logistica] : '',
          r.materiais,
          r.valorMaterial,
          r.frete,
          r.pagamento?.situacao ?? '',
          r.pagamento?.meio ?? '',
          r.pagamento?.valor ?? '',
          r.coletaId,
          r.motivoEncerramento ?? '',
        ];
      }),
    );
    return { csv, linhas: linhas.length, truncado: linhas.length >= LIMITE_EXPORTACAO_PEDIDOS };
  }

  /**
   * Vendedor, comprador e transportadora, pessoa física ou empresa. CPF
   * mascarado como na tela Contas; CNPJ inteiro, que é dado público.
   */
  private async partes(ids: number[]) {
    const unicos = [...new Set(ids)];
    const contas = await this.prisma.usuario.findMany({
      where: { id: { in: unicos } },
      select: {
        id: true,
        nomeCompleto: true,
        email: true,
        cpf: true,
        cnpj: true,
        telefone: true,
        endereco: true,
        numero: true,
        complemento: true,
        cidade: true,
        estado: true,
        cep: true,
        ativo: true,
        empresa: {
          select: {
            id: true,
            razaoSocial: true,
            nomeFantasia: true,
            cnpj: true,
            inscricaoEstadual: true,
            tipo: true,
            telefone: true,
            email: true,
          },
        },
      },
    });
    return new Map(
      contas.map((u) => {
        const juridica = !!u.empresa || !!u.cnpj;
        return [
          u.id,
          {
            id: u.id,
            nome: u.nomeCompleto,
            tipoPessoa: juridica ? 'Pessoa jurídica' : 'Pessoa física',
            documento: juridica
              ? u.empresa?.cnpj ?? u.cnpj
              : mascararCpf(u.cpf),
            documentoTipo: juridica ? 'CNPJ' : 'CPF',
            email: u.email,
            telefone: u.telefone ?? u.empresa?.telefone ?? null,
            endereco: [u.endereco, u.numero, u.complemento].filter(Boolean).join(', ') || null,
            cidade: u.cidade ? `${u.cidade}${u.estado ? '/' + u.estado : ''}` : null,
            cep: u.cep,
            ativo: u.ativo,
            empresa: u.empresa
              ? {
                  id: u.empresa.id,
                  razaoSocial: u.empresa.razaoSocial,
                  nomeFantasia: u.empresa.nomeFantasia,
                  cnpj: u.empresa.cnpj,
                  inscricaoEstadual: u.empresa.inscricaoEstadual,
                  tipo: u.empresa.tipo,
                }
              : null,
          },
        ] as const;
      }),
    );
  }

  /** Quantas fotos o comprador mandou ao confirmar o recebimento (sem trazer o base64). */
  private async fotosDeEntrega(coletaId: number): Promise<number> {
    try {
      const r = await this.prisma.$queryRaw<{ n: bigint | number | null }[]>`
        SELECT JSON_LENGTH(fotos) AS n FROM coleta WHERE id = ${coletaId}`;
      return Number(r[0]?.n ?? 0);
    } catch {
      return 0;
    }
  }
}
