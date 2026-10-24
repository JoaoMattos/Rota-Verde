import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { StatusPedido, derivarStatus, ehEncerrado } from './fluxo';

/** Em que a sincronização mexeu: serve aos testes e ao botão do painel. */
export interface ResultadoSincronizacao {
  criado: boolean;
  mudou: boolean;
  encerrado: boolean;
}

const NADA: ResultadoSincronizacao = { criado: false, mudou: false, encerrado: false };

/** Situações de pagamento que contam como "pago" para o pedido andar. */
const PAGO = ['em_custodia', 'liberado'];

/** Coletas em que pode haver compra em andamento. */
const EM_ANDAMENTO = ['negociando', 'agendada', 'em_transito'];

const SELECAO_COLETA = {
  id: true,
  status: true,
  compradorId: true,
  geradorId: true,
  tipoLogistica: true,
  transportadoraId: true,
  agendadaPara: true,
  motivoCancelamento: true,
  atualizadoEm: true,
} satisfies Prisma.ColetaSelect;

type ColetaDoPedido = Prisma.ColetaGetPayload<{ select: typeof SELECAO_COLETA }>;
type PedidoGravado = Prisma.PedidoGetPayload<object>;

/**
 * PEDIDOS — cada compra fechada vira um pedido numerado, com status e
 * histórico.
 *
 * QUEM CHAMA: o middleware de requisições (`metricas.middleware.ts`), depois
 * de toda chamada que muda uma coleta, uma negociação, um pagamento ou um
 * frete; o painel, antes de listar; e a própria API ao subir. Os fluxos de
 * compra, pagamento e transporte não sabem que o pedido existe: um único
 * ponto de sincronização não esquece rota nenhuma, e a regra do status mora
 * só em `fluxo.ts`.
 *
 * NUNCA LANÇA. Rastreio é registro: uma falha aqui não pode desfazer uma
 * compra nem um pagamento. Sem a tabela (migração não aplicada), desliga-se
 * por 10 minutos e o painel mostra o motivo.
 */
@Injectable()
export class PedidosService implements OnApplicationBootstrap {
  private readonly logger = new Logger(PedidosService.name);
  private desligadoAte = 0;
  private ultimoErro: string | null = null;
  private ultimaVarredura = 0;

  constructor(private readonly prisma: PrismaService) {}

  /** Ao subir, cria os pedidos das compras que ainda não têm (ver migração). */
  onApplicationBootstrap() {
    if (process.env.JEST_WORKER_ID) return;
    setTimeout(() => void this.sincronizarPendentes(), 5_000).unref?.();
  }

  estado() {
    return {
      ativo: Date.now() >= this.desligadoAte,
      ultimoErro: this.ultimoErro,
    };
  }

  // -------------------------------------------------------------------
  // Pontos de entrada
  // -------------------------------------------------------------------

  /** Depois de uma requisição que mexeu em `entidade` #`entidadeId`. */
  async aposRequisicao(entidade: string | null, entidadeId: number | null, detalhe: string) {
    if (!entidade || !entidadeId || !this.ativo()) return;
    try {
      const coletaId = await this.coletaDe(entidade, entidadeId);
      if (coletaId) await this.sincronizar(coletaId, detalhe);
    } catch (e) {
      this.falhou(e);
    }
  }

  /** Acerta o pedido da coleta com o estado real. Nunca lança. */
  async sincronizar(coletaId: number, detalhe?: string): Promise<ResultadoSincronizacao> {
    if (!this.ativo()) return NADA;
    try {
      return await this.sincronizarOuFalhar(coletaId, detalhe);
    } catch (e) {
      this.falhou(e);
      return NADA;
    }
  }

  /**
   * Varre as coletas que podem estar fora de sincronia: com pedido aberto,
   * com compra em andamento sem pedido, ou concluídas sem pedido nenhum
   * (compras anteriores à tabela). Pega também o que mudou sem passar por
   * requisição de escrita — as expirações, que acontecem ao consultar.
   */
  async sincronizarPendentes(detalhe = 'Sincronização geral') {
    const total = { verificadas: 0, criados: 0, atualizados: 0, encerrados: 0 };
    if (!this.ativo()) return { ...total, ...this.estado() };
    try {
      const coletas = await this.prisma.coleta.findMany({
        where: {
          OR: [
            { pedidos: { some: { aberto: true } } },
            {
              compradorId: { not: null },
              status: { in: EM_ANDAMENTO as any },
              pedidos: { none: { aberto: true } },
            },
            { compradorId: { not: null }, status: 'finalizada', pedidos: { none: {} } },
          ],
        },
        select: {
          id: true,
          atualizadoEm: true,
          pagamentos: { select: { criadoEm: true }, orderBy: { criadoEm: 'asc' }, take: 1 },
        },
        take: 2_000,
      });
      // Em ordem cronológica da compra, para os números dos pedidos
      // reconstituídos seguirem a ordem em que as compras aconteceram.
      const quando = (c: (typeof coletas)[number]) =>
        (c.pagamentos[0]?.criadoEm ?? c.atualizadoEm).getTime();
      coletas.sort((a, b) => quando(a) - quando(b) || a.id - b.id);

      for (const c of coletas) {
        const r = await this.sincronizarOuFalhar(c.id, detalhe);
        total.verificadas += 1;
        if (r.criado) total.criados += 1;
        if (r.mudou) total.atualizados += 1;
        if (r.encerrado) total.encerrados += 1;
      }
    } catch (e) {
      this.falhou(e);
    }
    return { ...total, ...this.estado() };
  }

  /**
   * A varredura do painel, no máximo uma por minuto: a lista se atualiza a
   * cada 30 s, e varrer a cada consulta seria trabalho repetido.
   */
  async sincronizarPendentesSeVencido(intervaloMs = 60_000) {
    if (Date.now() - this.ultimaVarredura < intervaloMs) return null;
    this.ultimaVarredura = Date.now();
    return this.sincronizarPendentes('Consulta do painel');
  }

  // -------------------------------------------------------------------
  // O núcleo
  // -------------------------------------------------------------------

  private async sincronizarOuFalhar(coletaId: number, detalhe?: string) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      select: SELECAO_COLETA,
    });
    if (!coleta) return NADA;

    const resultado = { ...NADA };
    let aberto = await this.prisma.pedido.findFirst({ where: { coletaId, aberto: true } });

    // 1. A compra foi desfeita (ou passou a outra empresa): o pedido aberto
    //    de quem saiu é encerrado como cancelado.
    if (aberto && aberto.compradorId !== coleta.compradorId) {
      const motivo = coleta.motivoCancelamento ?? 'Compra desfeita: desistência, recusa do vendedor ou prazo vencido';
      if (await this.mudarStatus(aberto, 'cancelado', detalhe, motivo)) {
        resultado.mudou = resultado.encerrado = true;
      }
      aberto = null;
    }

    // 2. Compra sem pedido: abre um.
    if (!aberto && coleta.compradorId) {
      aberto = await this.abrir(coleta, detalhe);
      if (aberto) resultado.criado = true;
    }
    if (!aberto) return resultado;

    // 3. O status que o estado real manda ter.
    const novo = await this.statusDerivado(coleta, aberto);
    if (novo !== aberto.status) {
      const motivo = novo === 'cancelado' ? coleta.motivoCancelamento ?? 'Coleta cancelada' : null;
      if (await this.mudarStatus(aberto, novo, detalhe, motivo)) {
        resultado.mudou = true;
        resultado.encerrado = ehEncerrado(novo);
      }
    }
    return resultado;
  }

  private async statusDerivado(coleta: ColetaDoPedido, pedido: PedidoGravado): Promise<StatusPedido> {
    const [pago, reserva] = await Promise.all([
      this.prisma.pagamento.count({
        where: {
          coletaId: coleta.id,
          compradorId: pedido.compradorId,
          situacao: { in: PAGO as any },
        },
      }),
      this.prisma.disponibilidade.count({
        where: { coletaId: coleta.id, reservado: true, reservadoPor: pedido.compradorId },
      }),
    ]);
    return derivarStatus({
      coletaStatus: coleta.status,
      compradorAtualId: coleta.compradorId,
      pedidoCompradorId: pedido.compradorId,
      temReserva: reserva > 0 || coleta.agendadaPara !== null,
      pago: pago > 0,
      tipoLogistica: coleta.tipoLogistica,
      transportadoraDefinida: coleta.transportadoraId !== null,
    });
  }

  /**
   * Abre o pedido de uma compra.
   *
   * Compra que acabou de fechar (coleta "negociando", sem horário reservado)
   * nasce agora, com a origem lida da negociação. Compra encontrada já mais
   * adiante no fluxo — porque é anterior à tabela, ou porque a API estava
   * fora quando ela fechou — é RECONSTITUÍDA: a data de início é estimada
   * pelo primeiro rastro que ela deixou, e o histórico diz isso.
   */
  private async abrir(coleta: ColetaDoPedido, detalhe?: string): Promise<PedidoGravado | null> {
    const compradorId = coleta.compradorId as number;
    if (coleta.status === 'finalizada') {
      // Compra concluída só ganha pedido se nunca teve um.
      const ja = await this.prisma.pedido.count({ where: { coletaId: coleta.id, compradorId } });
      if (ja > 0) return null;
    } else if (!EM_ANDAMENTO.includes(coleta.status)) {
      return null;
    }

    const reserva = await this.prisma.disponibilidade.findFirst({
      where: { coletaId: coleta.id, reservado: true, reservadoPor: compradorId },
      select: { reservadoEm: true },
    });
    const aoVivo = coleta.status === 'negociando' && !reserva && !coleta.agendadaPara;

    const aceita = await this.prisma.negociacao.findFirst({
      where: { coletaId: coleta.id, status: 'aceita' },
      orderBy: { respondidaEm: 'desc' },
      select: { respondidaEm: true },
    });
    let iniciadoEm = new Date();
    if (!aoVivo) {
      const primeiroPagamento = await this.prisma.pagamento.findFirst({
        where: { coletaId: coleta.id, compradorId },
        orderBy: { criadoEm: 'asc' },
        select: { criadoEm: true },
      });
      const rastros = [aceita?.respondidaEm, reserva?.reservadoEm, primeiroPagamento?.criadoEm]
        .filter((d): d is Date => !!d)
        .map((d) => d.getTime());
      iniciadoEm = new Date(rastros.length > 0 ? Math.min(...rastros) : coleta.atualizadoEm.getTime());
    }

    const origem = !aoVivo ? 'reconstituido' : aceita ? 'proposta' : 'preco_fixo';
    const inicial: StatusPedido = 'aguardando_agendamento';
    try {
      const pedido = await this.prisma.pedido.create({
        data: {
          coletaId: coleta.id,
          compradorId,
          vendedorId: coleta.geradorId,
          status: inicial,
          origem,
          aberto: true,
          iniciadoEm,
        },
      });
      await this.prisma.pedidoEvento.create({
        data: {
          pedidoId: pedido.id,
          de: null,
          para: inicial,
          detalhe: aoVivo
            ? (detalhe ?? 'Preço fechado')
            : 'Pedido reconstituído a partir do histórico da compra',
          criadoEm: iniciadoEm,
        },
      });
      return pedido;
    } catch (e) {
      // Outra requisição abriu o pedido no mesmo instante: o índice único
      // (coleta_id, aberto) barrou o segundo. Fica o que já existe.
      if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === 'P2002') {
        return this.prisma.pedido.findFirst({ where: { coletaId: coleta.id, aberto: true } });
      }
      throw e;
    }
  }

  /**
   * Troca o status e registra o evento. A troca é condicionada ao status
   * lido: se outra requisição já mudou o pedido, esta desiste, e o evento
   * não sai duplicado.
   */
  private async mudarStatus(
    pedido: PedidoGravado,
    novo: StatusPedido,
    detalhe?: string,
    motivo?: string | null,
  ): Promise<boolean> {
    const encerra = ehEncerrado(novo);
    const agora = new Date();
    const anterior = pedido.status;
    const r = await this.prisma.pedido.updateMany({
      where: { id: pedido.id, status: anterior },
      data: {
        status: novo,
        ...(encerra
          ? { aberto: null, encerradoEm: agora, motivoEncerramento: motivo?.slice(0, 255) ?? null }
          : {}),
      },
    });
    if (r.count === 0) return false;
    await this.prisma.pedidoEvento.create({
      data: {
        pedidoId: pedido.id,
        de: anterior,
        para: novo,
        detalhe: (detalhe ?? null)?.slice(0, 255) ?? null,
        criadoEm: agora,
      },
    });
    pedido.status = novo;
    return true;
  }

  /** De qual coleta é a negociação, o pagamento ou a proposta de frete. */
  private async coletaDe(entidade: string, id: number): Promise<number | null> {
    switch (entidade) {
      case 'coleta':
        return id;
      case 'negociacao':
        return (await this.prisma.negociacao.findUnique({ where: { id }, select: { coletaId: true } }))
          ?.coletaId ?? null;
      case 'pagamento':
        return (await this.prisma.pagamento.findUnique({ where: { id }, select: { coletaId: true } }))
          ?.coletaId ?? null;
      case 'proposta_transporte':
        return (
          await this.prisma.propostaTransporte.findUnique({ where: { id }, select: { coletaId: true } })
        )?.coletaId ?? null;
      default:
        return null;
    }
  }

  private ativo() {
    return Date.now() >= this.desligadoAte;
  }

  private falhou(e: unknown) {
    const tabelaAusente =
      e instanceof Prisma.PrismaClientKnownRequestError && e.code === 'P2021';
    this.ultimoErro = tabelaAusente
      ? 'A tabela pedido ainda não existe no banco. Rode backend/db/migration-pedido.sql no phpMyAdmin.'
      : `Falha ao sincronizar pedido: ${(e as Error)?.message ?? e}`.slice(0, 300);
    this.desligadoAte = Date.now() + (tabelaAusente ? 10 * 60_000 : 60_000);
    this.logger.warn(this.ultimoErro);
  }
}
