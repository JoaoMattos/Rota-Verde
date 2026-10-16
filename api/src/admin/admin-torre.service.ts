import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { MetricasService } from '../metricas/metricas.service';
import { contarPorFaixa, ultimasHoras } from './periodo';

/** Status em que a coleta ainda está viva no marketplace. */
const STATUS_VIVOS = [
  'disponivel',
  'negociando',
  'agendada',
  'em_transito',
] as const;

/** Quem fez qualquer requisição autenticada nos últimos 5 minutos conta como "online". */
const JANELA_ONLINE_MS = 5 * 60_000;

export type SeveridadeEvento = 'normal' | 'alerta';

export interface EventoPainel {
  /** Instante em ISO. */
  em: string;
  tipo: string;
  texto: string;
  severidade: SeveridadeEvento;
  coletaId: number | null;
}

/**
 * Junta eventos de origens diferentes numa linha do tempo única.
 *
 * Pura e exportada para ser testada sem banco: a ordem e o corte são a
 * parte que erra em silêncio (um evento antigo na frente de um novo faz o
 * painel parecer parado).
 */
export function mesclarEventos(
  listas: EventoPainel[][],
  limite: number,
): EventoPainel[] {
  return listas
    .flat()
    .sort((a, b) => b.em.localeCompare(a.em))
    .slice(0, limite);
}

const SITUACOES_DE_ALERTA_PAGAMENTO = new Set([
  'recusado',
  'expirado',
  'estornado',
]);

/**
 * A "Torre de controle": contadores, mapa e eventos ao vivo.
 *
 * Cada pergunta ao banco é pequena e limitada (`take`), porque a tela
 * consulta a cada 10 segundos e cada administrador aberto é uma carga fixa
 * sobre um banco compartilhado com o resto do sistema.
 */
@Injectable()
export class AdminTorreService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly metricas: MetricasService,
  ) {}

  async visao(agora: Date = new Date()) {
    const horas = ultimasHoras(12, agora);
    const desdeHoras = horas[0].inicio;

    const [porStatus, pontos, eventos, novasColetas, pagamentosConfirmados] =
      await Promise.all([
        this.prisma.coleta.groupBy({
          by: ['status'],
          where: {
            ativo: true,
            deletadoEm: null,
            status: { in: [...STATUS_VIVOS] },
          },
          _count: { _all: true },
        }),
        this.prisma.coleta.findMany({
          where: {
            ativo: true,
            deletadoEm: null,
            status: { in: [...STATUS_VIVOS] },
          },
          select: { id: true, status: true, latOrigem: true, lngOrigem: true },
          orderBy: { criadoEm: 'desc' },
          take: 800,
        }),
        this.eventosRecentes(),
        this.prisma.coleta.findMany({
          where: { criadoEm: { gte: desdeHoras } },
          select: { criadoEm: true },
        }),
        this.prisma.pagamentoEvento.findMany({
          where: { para: 'em_custodia', criadoEm: { gte: desdeHoras } },
          select: { criadoEm: true },
        }),
      ]);

    const contagem: Record<string, number> = {};
    for (const s of STATUS_VIVOS) contagem[s] = 0;
    for (const linha of porStatus) contagem[linha.status] = linha._count._all;

    const medidas = this.metricas.resumoUltimaHora();
    const ultimosCinco = medidas.requisicoesPorMinuto.slice(-5);
    const porMinuto =
      ultimosCinco.reduce((soma, n) => soma + n, 0) / ultimosCinco.length;

    return {
      geradoEm: agora.toISOString(),
      contadores: {
        pedidosAtivos:
          contagem.disponivel + contagem.negociando + contagem.agendada,
        emTransito: contagem.em_transito,
        usuariosOnline: this.metricas.usuariosAtivos(JANELA_ONLINE_MS),
        requisicoesPorMinuto: Math.round(porMinuto * 10) / 10,
        taxaErros5xx: medidas.taxaErros,
        erros5xx: medidas.erros5xx,
        requisicoesNaHora: medidas.requisicoes,
        p95Ms: medidas.p95Ms === null ? null : Math.round(medidas.p95Ms),
      },
      porStatus: contagem,
      mapa: pontos.map((p) => ({
        id: p.id,
        status: p.status,
        lat: p.latOrigem,
        lng: p.lngOrigem,
      })),
      eventos,
      series: {
        requisicoesPorMinuto: medidas.requisicoesPorMinuto,
        erros5xxPorMinuto: medidas.erros5xxPorMinuto,
        novosPedidosPorHora: contarPorFaixa(
          novasColetas.map((c) => c.criadoEm),
          horas,
        ),
        pagamentosPorHora: contarPorFaixa(
          pagamentosConfirmados.map((p) => p.criadoEm),
          horas,
        ),
      },
    };
  }

  private async eventosRecentes(): Promise<EventoPainel[]> {
    const [pagamentos, documentos, novas, canceladas, cadastros, falhasLogin] =
      await Promise.all([
        this.prisma.pagamentoEvento.findMany({
          orderBy: { criadoEm: 'desc' },
          take: 12,
          include: { pagamento: { select: { coletaId: true } } },
        }),
        this.prisma.documentoEvento.findMany({
          orderBy: { criadoEm: 'desc' },
          take: 12,
          include: { documento: { select: { coletaId: true, tipo: true } } },
        }),
        this.prisma.coleta.findMany({
          orderBy: { criadoEm: 'desc' },
          take: 8,
          select: { id: true, criadoEm: true },
        }),
        this.prisma.coleta.findMany({
          where: { canceladaEm: { not: null } },
          orderBy: { canceladaEm: 'desc' },
          take: 8,
          select: { id: true, canceladaEm: true },
        }),
        this.prisma.usuario.findMany({
          orderBy: { criadoEm: 'desc' },
          take: 6,
          select: { id: true, criadoEm: true },
        }),
        this.prisma.logAuditoria.findMany({
          where: {
            acao: 'login',
            dadosDepois: { path: '$.resultado', equals: 'falha' },
          },
          orderBy: { criadoEm: 'desc' },
          take: 8,
          select: { criadoEm: true, entidadeId: true },
        }),
      ]);

    return mesclarEventos(
      [
        pagamentos.map((e) => ({
          em: e.criadoEm.toISOString(),
          tipo: 'PAGAMENTO',
          texto: `#${e.pagamento?.coletaId ?? '?'} · ${e.de ?? '—'} → ${e.para}${
            e.detalhe ? ` · ${e.detalhe}` : ''
          }`,
          severidade: (SITUACOES_DE_ALERTA_PAGAMENTO.has(e.para)
            ? 'alerta'
            : 'normal') as SeveridadeEvento,
          coletaId: e.pagamento?.coletaId ?? null,
        })),
        documentos.map((e) => ({
          em: e.criadoEm.toISOString(),
          tipo: 'DOCUMENTO',
          texto: `${String(e.documento?.tipo ?? '').toUpperCase()} #${
            e.documento?.coletaId ?? '?'
          } · ${e.de ?? '—'} → ${e.para}`,
          severidade: (e.para === 'falhou' || e.para === 'rejeitado'
            ? 'alerta'
            : 'normal') as SeveridadeEvento,
          coletaId: e.documento?.coletaId ?? null,
        })),
        novas.map((c) => ({
          em: c.criadoEm.toISOString(),
          tipo: 'NOVA_COLETA',
          texto: `Coleta #${c.id} publicada`,
          severidade: 'normal' as SeveridadeEvento,
          coletaId: c.id,
        })),
        canceladas.map((c) => ({
          em: (c.canceladaEm as Date).toISOString(),
          tipo: 'CANCELADA',
          texto: `Coleta #${c.id} cancelada`,
          severidade: 'normal' as SeveridadeEvento,
          coletaId: c.id,
        })),
        cadastros.map((u) => ({
          em: u.criadoEm.toISOString(),
          tipo: 'CADASTRO',
          texto: `Nova conta (usuário #${u.id})`,
          severidade: 'normal' as SeveridadeEvento,
          coletaId: null,
        })),
        falhasLogin.map((l) => ({
          em: l.criadoEm.toISOString(),
          tipo: 'LOGIN_FALHO',
          texto: l.entidadeId
            ? `Falha de login na conta #${l.entidadeId}`
            : 'Falha de login com e-mail desconhecido',
          severidade: 'alerta' as SeveridadeEvento,
          coletaId: null,
        })),
      ],
      25,
    );
  }
}
