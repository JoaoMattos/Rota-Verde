import { Injectable } from '@nestjs/common';
import { MensagemEvento, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { reais } from './periodo';

/**
 * Os processos do Rota Verde, na ordem em que uma operação os atravessa.
 * É a lista de filtros da tela "Logs → Processos".
 */
export const PROCESSOS = [
  'cadastro',
  'oferta',
  'negociacao',
  'agendamento',
  'compra',
  'pagamento',
  'transporte',
  'entrega',
  'documentos',
  'avaliacao',
  'administracao',
] as const;

export type Processo = (typeof PROCESSOS)[number];

export interface EventoProcesso {
  /** Única entre todas as origens: `<origem>:<id>[:<fase>]`. */
  chave: string;
  em: string;
  processo: Processo;
  tipo: string;
  titulo: string;
  detalhe: string | null;
  coletaId: number | null;
  atorId: number | null;
  ator: { id: number; nome: string } | null;
  severidade: 'normal' | 'alerta';
}

export interface FiltroEventos {
  desde?: Date;
  ate?: Date;
  processos?: Processo[];
  coletaId?: number;
  usuarioId?: number;
  limite?: number;
}

const DIA_MS = 86_400_000;

const emReais = (valor: unknown) =>
  reais(valor).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });

const ROTULO_EVENTO_MENSAGEM: Record<
  string,
  { processo: Processo; titulo: string }
> = {
  compra_aceita: { processo: 'compra', titulo: 'Vendedor aceitou a compra' },
  compra_cancelada: {
    processo: 'compra',
    titulo: 'Compra desfeita; oferta voltou ao mapa',
  },
  transporte_a_caminho: {
    processo: 'entrega',
    titulo: 'Entrega iniciada (material a caminho)',
  },
};

const SITUACOES_DE_ALERTA = new Set([
  'recusado',
  'expirado',
  'estornado',
  'falhou',
  'rejeitado',
]);

/** Junta listas de eventos em ordem decrescente de tempo e corta no limite. */
export function ordenarEventos(
  listas: EventoProcesso[][],
  limite: number,
): EventoProcesso[] {
  return listas
    .flat()
    .sort((a, b) => b.em.localeCompare(a.em) || b.chave.localeCompare(a.chave))
    .slice(0, limite);
}

/**
 * A LINHA DO TEMPO DOS PROCESSOS.
 *
 * O Rota Verde não tem uma tabela de "eventos": cada processo deixa rastro
 * na própria tabela (a coleta guarda quando foi criada e cancelada, a
 * negociação quando foi respondida, o pagamento tem `pagamento_evento`, o
 * documento tem `documento_evento`, o aceite do vendedor vira mensagem de
 * sistema no chat). Este serviço LÊ essas origens e as costura numa linha
 * só, sem gravar nada.
 *
 * É usado por duas telas: "Logs → Processos" (todos os pedidos) e o detalhe
 * de um pedido (filtrado pela coleta) — por isso o filtro por coleta e por
 * usuário mora aqui, e não em cada tela.
 *
 * Paginação por tempo: cada origem devolve até `limite` itens até `ate`; a
 * junção corta em `limite` e devolve `proximoAte` = o instante do último
 * item. A próxima página pede `ate = proximoAte`. Como DATETIME(0) tem
 * resolução de segundo, a página seguinte pode repetir itens do mesmo
 * segundo; a `chave` existe para o cliente descartar repetidos.
 */
@Injectable()
export class AdminEventosService {
  constructor(private readonly prisma: PrismaService) {}

  async listar(f: FiltroEventos = {}) {
    const limite = Math.min(Math.max(f.limite ?? 100, 1), 500);
    const ate = f.ate ?? new Date();
    const desde = f.desde ?? new Date(ate.getTime() - 30 * DIA_MS);
    const janela = { gte: desde, lte: ate };
    const quer = (p: Processo) =>
      !f.processos || f.processos.length === 0 || f.processos.includes(p);

    // Quais coletas interessam, quando há filtro por coleta ou por usuário.
    let coletaIds: number[] | null = null;
    if (f.coletaId) {
      coletaIds = [f.coletaId];
    } else if (f.usuarioId) {
      const doUsuario = await this.prisma.coleta.findMany({
        where: {
          OR: [
            { geradorId: f.usuarioId },
            { compradorId: f.usuarioId },
            { transportadoraId: f.usuarioId },
          ],
        },
        select: { id: true },
        take: 5000,
      });
      coletaIds = doUsuario.map((c) => c.id);
    }

    const porColeta = coletaIds ? { coletaId: { in: coletaIds } } : {};
    const u = f.usuarioId;
    const vazio = Promise.resolve([] as EventoProcesso[]);

    const listas = await Promise.all([
      quer('cadastro') && !f.coletaId ? this.cadastros(janela, limite, u) : vazio,
      quer('oferta') ? this.ofertas(janela, limite, coletaIds) : vazio,
      quer('negociacao') ? this.negociacoes(janela, limite, porColeta, u) : vazio,
      quer('agendamento') ? this.agendamentos(janela, limite, porColeta, u) : vazio,
      quer('compra') || quer('entrega')
        ? this.marcosDoChat(janela, limite, porColeta, quer)
        : vazio,
      quer('pagamento') ? this.pagamentos(janela, limite, coletaIds) : vazio,
      quer('transporte') ? this.transportes(janela, limite, porColeta, u) : vazio,
      quer('entrega') ? this.entregas(janela, limite, coletaIds) : vazio,
      quer('documentos') ? this.documentos(janela, limite, coletaIds) : vazio,
      quer('avaliacao') ? this.avaliacoes(janela, limite, porColeta, u) : vazio,
      quer('administracao') ? this.administracao(janela, limite, f) : vazio,
    ]);

    const itens = ordenarEventos(listas, limite);
    await this.preencherAtores(itens);

    return {
      desde: desde.toISOString(),
      ate: ate.toISOString(),
      itens,
      proximoAte: itens.length === limite ? itens[itens.length - 1].em : null,
    };
  }

  // -------------------------------------------------------------------
  // Origens
  // -------------------------------------------------------------------

  private async cadastros(
    janela: Prisma.DateTimeFilter,
    limite: number,
    usuarioId?: number,
  ): Promise<EventoProcesso[]> {
    const linhas = await this.prisma.usuario.findMany({
      where: { criadoEm: janela, ...(usuarioId ? { id: usuarioId } : {}) },
      orderBy: { criadoEm: 'desc' },
      take: limite,
      select: { id: true, nomeCompleto: true, criadoEm: true },
    });
    return linhas.map((l) => ({
      chave: `usuario:${l.id}`,
      em: l.criadoEm.toISOString(),
      processo: 'cadastro',
      tipo: 'conta_criada',
      titulo: `Conta criada: ${l.nomeCompleto}`,
      detalhe: null,
      coletaId: null,
      atorId: l.id,
      ator: null,
      severidade: 'normal',
    }));
  }

  private async ofertas(
    janela: Prisma.DateTimeFilter,
    limite: number,
    coletaIds: number[] | null,
  ): Promise<EventoProcesso[]> {
    const filtroId = coletaIds ? { id: { in: coletaIds } } : {};
    const [criadas, canceladas] = await Promise.all([
      this.prisma.coleta.findMany({
        where: { criadoEm: janela, ...filtroId },
        orderBy: { criadoEm: 'desc' },
        take: limite,
        select: {
          id: true,
          criadoEm: true,
          geradorId: true,
          quantidadeEstimada: true,
          materiais: { select: { descricao: true }, take: 3 },
        },
      }),
      this.prisma.coleta.findMany({
        where: { canceladaEm: janela, ...filtroId },
        orderBy: { canceladaEm: 'desc' },
        take: limite,
        select: {
          id: true,
          canceladaEm: true,
          geradorId: true,
          motivoCancelamento: true,
        },
      }),
    ]);

    return [
      ...criadas.map(
        (c): EventoProcesso => ({
          chave: `coleta:${c.id}:criada`,
          em: c.criadoEm.toISOString(),
          processo: 'oferta',
          tipo: 'oferta_publicada',
          titulo: `Oferta #${c.id} publicada`,
          detalhe:
            [c.materiais.map((m) => m.descricao).join(', '), c.quantidadeEstimada]
              .filter(Boolean)
              .join(' · ') || null,
          coletaId: c.id,
          atorId: c.geradorId,
          ator: null,
          severidade: 'normal',
        }),
      ),
      ...canceladas.map(
        (c): EventoProcesso => ({
          chave: `coleta:${c.id}:cancelada`,
          em: (c.canceladaEm as Date).toISOString(),
          processo: 'oferta',
          tipo: 'oferta_cancelada',
          titulo: `Oferta #${c.id} cancelada`,
          detalhe: c.motivoCancelamento ?? null,
          coletaId: c.id,
          atorId: null,
          ator: null,
          severidade: 'alerta',
        }),
      ),
    ];
  }

  private async negociacoes(
    janela: Prisma.DateTimeFilter,
    limite: number,
    porColeta: object,
    usuarioId?: number,
  ): Promise<EventoProcesso[]> {
    const doUsuario = usuarioId
      ? { OR: [porColeta, { proponenteId: usuarioId }] }
      : porColeta;
    const selecao = {
      id: true,
      coletaId: true,
      proponenteId: true,
      valorProposto: true,
      status: true,
      rodada: true,
      criadoEm: true,
      respondidaEm: true,
    } as const;

    const [criadas, respondidas] = await Promise.all([
      this.prisma.negociacao.findMany({
        where: { criadoEm: janela, ...doUsuario },
        orderBy: { criadoEm: 'desc' },
        take: limite,
        select: selecao,
      }),
      this.prisma.negociacao.findMany({
        where: { respondidaEm: janela, ...doUsuario },
        orderBy: { respondidaEm: 'desc' },
        take: limite,
        select: selecao,
      }),
    ]);

    return [
      ...criadas.map(
        (n): EventoProcesso => ({
          chave: `negociacao:${n.id}:criada`,
          em: n.criadoEm.toISOString(),
          processo: 'negociacao',
          tipo: 'proposta_enviada',
          titulo: `Proposta de ${emReais(n.valorProposto)} na coleta #${n.coletaId}`,
          detalhe: `Rodada ${n.rodada}`,
          coletaId: n.coletaId,
          atorId: n.proponenteId,
          ator: null,
          severidade: 'normal',
        }),
      ),
      ...respondidas.map(
        (n): EventoProcesso => ({
          chave: `negociacao:${n.id}:resposta`,
          em: (n.respondidaEm as Date).toISOString(),
          processo: 'negociacao',
          tipo: `proposta_${n.status}`,
          titulo: `Proposta de ${emReais(n.valorProposto)} ${n.status === 'aceita' ? 'aceita' : n.status === 'recusada' ? 'recusada' : n.status.replace('_', ' ')}`,
          detalhe: null,
          coletaId: n.coletaId,
          atorId: null,
          ator: null,
          severidade: n.status === 'aceita' ? 'normal' : 'alerta',
        }),
      ),
    ];
  }

  private async agendamentos(
    janela: Prisma.DateTimeFilter,
    limite: number,
    porColeta: object,
    usuarioId?: number,
  ): Promise<EventoProcesso[]> {
    const doUsuario = usuarioId
      ? { OR: [porColeta, { reservadoPor: usuarioId }] }
      : porColeta;
    const linhas = await this.prisma.disponibilidade.findMany({
      where: { reservado: true, reservadoEm: janela, ...doUsuario },
      orderBy: { reservadoEm: 'desc' },
      take: limite,
      select: {
        id: true,
        coletaId: true,
        dia: true,
        horaInicio: true,
        horaFim: true,
        reservadoPor: true,
        reservadoEm: true,
      },
    });
    const hora = (d: Date) => d.toISOString().slice(11, 16);
    return linhas.map((d) => ({
      chave: `disponibilidade:${d.id}`,
      em: (d.reservadoEm as Date).toISOString(),
      processo: 'agendamento',
      tipo: 'horario_reservado',
      titulo: `Horário reservado na coleta #${d.coletaId}`,
      detalhe: `${d.dia.toISOString().slice(0, 10)} · ${hora(d.horaInicio)}–${hora(d.horaFim)}`,
      coletaId: d.coletaId,
      atorId: d.reservadoPor,
      ator: null,
      severidade: 'normal',
    }));
  }

  private async marcosDoChat(
    janela: Prisma.DateTimeFilter,
    limite: number,
    porColeta: object,
    quer: (p: Processo) => boolean,
  ): Promise<EventoProcesso[]> {
    const eventos = Object.keys(ROTULO_EVENTO_MENSAGEM).filter((e) =>
      quer(ROTULO_EVENTO_MENSAGEM[e].processo),
    );
    if (eventos.length === 0) return [];

    const linhas = await this.prisma.mensagem.findMany({
      where: {
        tipo: 'sistema',
        evento: { in: eventos as MensagemEvento[] },
        criadoEm: janela,
        ...porColeta,
      },
      orderBy: { criadoEm: 'desc' },
      take: limite,
      select: { id: true, coletaId: true, evento: true, criadoEm: true },
    });
    return linhas.map((m) => {
      const rotulo = ROTULO_EVENTO_MENSAGEM[m.evento as string];
      return {
        chave: `mensagem:${m.id}`,
        em: m.criadoEm.toISOString(),
        processo: rotulo.processo,
        tipo: m.evento as string,
        titulo: `${rotulo.titulo} · coleta #${m.coletaId}`,
        detalhe: null,
        coletaId: m.coletaId,
        atorId: null,
        ator: null,
        severidade: m.evento === 'compra_cancelada' ? 'alerta' : 'normal',
      };
    });
  }

  private async pagamentos(
    janela: Prisma.DateTimeFilter,
    limite: number,
    coletaIds: number[] | null,
  ): Promise<EventoProcesso[]> {
    const linhas = await this.prisma.pagamentoEvento.findMany({
      where: {
        criadoEm: janela,
        ...(coletaIds ? { pagamento: { coletaId: { in: coletaIds } } } : {}),
      },
      orderBy: { criadoEm: 'desc' },
      take: limite,
      include: {
        pagamento: {
          select: { coletaId: true, valorTotal: true, meio: true },
        },
      },
    });
    return linhas.map((e) => ({
      chave: `pagamento_evento:${e.id}`,
      em: e.criadoEm.toISOString(),
      processo: 'pagamento',
      tipo: `pagamento_${e.para}`,
      titulo: `Pagamento ${e.de ?? 'criado'} → ${e.para} · coleta #${e.pagamento?.coletaId ?? '?'}`,
      detalhe:
        [
          e.pagamento ? `${emReais(e.pagamento.valorTotal)} via ${e.pagamento.meio}` : null,
          e.detalhe,
          e.simulado ? 'simulado' : null,
        ]
          .filter(Boolean)
          .join(' · ') || null,
      coletaId: e.pagamento?.coletaId ?? null,
      atorId: e.atorId,
      ator: null,
      severidade: SITUACOES_DE_ALERTA.has(e.para) ? 'alerta' : 'normal',
    }));
  }

  private async transportes(
    janela: Prisma.DateTimeFilter,
    limite: number,
    porColeta: object,
    usuarioId?: number,
  ): Promise<EventoProcesso[]> {
    const doUsuario = usuarioId
      ? {
          OR: [
            porColeta,
            { transportadoraId: usuarioId },
            { solicitanteId: usuarioId },
          ],
        }
      : porColeta;
    const selecao = {
      id: true,
      coletaId: true,
      transportadoraId: true,
      solicitanteId: true,
      modeloPrecoTransporte: true,
      valorFrete: true,
      valorFretePropostos: true,
      status: true,
      criadoEm: true,
      respondidaEm: true,
    } as const;
    const [criadas, respondidas] = await Promise.all([
      this.prisma.propostaTransporte.findMany({
        where: { criadoEm: janela, ...doUsuario },
        orderBy: { criadoEm: 'desc' },
        take: limite,
        select: selecao,
      }),
      this.prisma.propostaTransporte.findMany({
        where: { respondidaEm: janela, ...doUsuario },
        orderBy: { respondidaEm: 'desc' },
        take: limite,
        select: selecao,
      }),
    ]);

    return [
      ...criadas.map(
        (p): EventoProcesso => ({
          chave: `proposta_transporte:${p.id}:criada`,
          em: p.criadoEm.toISOString(),
          processo: 'transporte',
          tipo: 'frete_aberto',
          titulo: `Frete aberto para a coleta #${p.coletaId}`,
          detalhe: `${p.modeloPrecoTransporte === 'negociavel' ? 'Leilão de frete' : 'Preço fixo'}${p.valorFrete ? ' · ' + emReais(p.valorFrete) : ''}`,
          coletaId: p.coletaId,
          atorId: p.solicitanteId,
          ator: null,
          severidade: 'normal',
        }),
      ),
      ...respondidas.map(
        (p): EventoProcesso => ({
          chave: `proposta_transporte:${p.id}:resposta`,
          em: (p.respondidaEm as Date).toISOString(),
          processo: 'transporte',
          tipo: `frete_${p.status}`,
          titulo: `Frete ${p.status} · coleta #${p.coletaId}`,
          detalhe: p.valorFretePropostos
            ? `Valor proposto ${emReais(p.valorFretePropostos)}`
            : p.valorFrete
              ? emReais(p.valorFrete)
              : null,
          coletaId: p.coletaId,
          atorId: p.transportadoraId,
          ator: null,
          severidade: p.status === 'aceita' ? 'normal' : 'alerta',
        }),
      ),
    ];
  }

  private async entregas(
    janela: Prisma.DateTimeFilter,
    limite: number,
    coletaIds: number[] | null,
  ): Promise<EventoProcesso[]> {
    const linhas = await this.prisma.coleta.findMany({
      where: {
        finalizadaEm: janela,
        ...(coletaIds ? { id: { in: coletaIds } } : {}),
      },
      orderBy: { finalizadaEm: 'desc' },
      take: limite,
      select: { id: true, finalizadaEm: true, compradorId: true },
    });
    return linhas.map((c) => ({
      chave: `coleta:${c.id}:finalizada`,
      em: (c.finalizadaEm as Date).toISOString(),
      processo: 'entrega',
      tipo: 'recebimento_confirmado',
      titulo: `Recebimento confirmado · coleta #${c.id}`,
      detalhe: null,
      coletaId: c.id,
      atorId: c.compradorId,
      ator: null,
      severidade: 'normal',
    }));
  }

  private async documentos(
    janela: Prisma.DateTimeFilter,
    limite: number,
    coletaIds: number[] | null,
  ): Promise<EventoProcesso[]> {
    const linhas = await this.prisma.documentoEvento.findMany({
      where: {
        criadoEm: janela,
        ...(coletaIds ? { documento: { coletaId: { in: coletaIds } } } : {}),
      },
      orderBy: { criadoEm: 'desc' },
      take: limite,
      include: { documento: { select: { coletaId: true, tipo: true } } },
    });
    return linhas.map((e) => ({
      chave: `documento_evento:${e.id}`,
      em: e.criadoEm.toISOString(),
      processo: 'documentos',
      tipo: `documento_${e.para}`,
      titulo: `${String(e.documento?.tipo ?? '').toUpperCase()} ${e.de ?? 'criado'} → ${e.para} · coleta #${e.documento?.coletaId ?? '?'}`,
      detalhe: [e.detalhe, e.simulado ? 'simulado' : null].filter(Boolean).join(' · ') || null,
      coletaId: e.documento?.coletaId ?? null,
      atorId: e.atorId,
      ator: null,
      severidade: SITUACOES_DE_ALERTA.has(e.para) ? 'alerta' : 'normal',
    }));
  }

  private async avaliacoes(
    janela: Prisma.DateTimeFilter,
    limite: number,
    porColeta: object,
    usuarioId?: number,
  ): Promise<EventoProcesso[]> {
    const doUsuario = usuarioId
      ? { OR: [porColeta, { avaliadorId: usuarioId }, { avaliadoId: usuarioId }] }
      : porColeta;
    const linhas = await this.prisma.avaliacao.findMany({
      where: { criadoEm: janela, ...doUsuario },
      orderBy: { criadoEm: 'desc' },
      take: limite,
      select: {
        id: true,
        coletaId: true,
        avaliadorId: true,
        nota: true,
        criadoEm: true,
      },
    });
    return linhas.map((a) => ({
      chave: `avaliacao:${a.id}`,
      em: a.criadoEm.toISOString(),
      processo: 'avaliacao',
      tipo: 'avaliacao',
      titulo: `Avaliação nota ${a.nota} · coleta #${a.coletaId}`,
      detalhe: null,
      coletaId: a.coletaId,
      atorId: a.avaliadorId,
      ator: null,
      severidade: a.nota <= 2 ? 'alerta' : 'normal',
    }));
  }

  /**
   * A trilha de auditoria, MENOS os logins (eles têm a tela Auditoria e,
   * misturados aqui, afogariam os processos). Entram as ações do painel
   * (conta suspensa, papéis alterados, exportações) e as do script.
   */
  private async administracao(
    janela: Prisma.DateTimeFilter,
    limite: number,
    f: FiltroEventos,
  ): Promise<EventoProcesso[]> {
    const where: Prisma.LogAuditoriaWhereInput = {
      acao: { not: 'login' },
      criadoEm: janela,
    };
    if (f.coletaId) {
      where.entidade = 'coleta';
      where.entidadeId = f.coletaId;
    } else if (f.usuarioId) {
      where.OR = [
        { usuarioId: f.usuarioId },
        { entidade: 'usuario', entidadeId: f.usuarioId },
      ];
    }
    const linhas = await this.prisma.logAuditoria.findMany({
      where,
      orderBy: { criadoEm: 'desc' },
      take: limite,
      select: {
        id: true,
        usuarioId: true,
        acao: true,
        entidade: true,
        entidadeId: true,
        dadosDepois: true,
        criadoEm: true,
      },
    });
    return linhas.map((l) => ({
      chave: `log_auditoria:${l.id}`,
      em: l.criadoEm.toISOString(),
      processo: 'administracao',
      tipo: `auditoria_${l.acao}`,
      titulo: `${l.acao} ${l.entidade}${l.entidadeId ? ' #' + l.entidadeId : ''}`,
      detalhe: resumirDados(l.dadosDepois),
      coletaId: l.entidade === 'coleta' ? l.entidadeId : null,
      atorId: l.usuarioId,
      ator: null,
      severidade: l.acao === 'deletar' ? 'alerta' : 'normal',
    }));
  }

  /** Um único SELECT de nomes para todos os atores da página. */
  private async preencherAtores(itens: EventoProcesso[]) {
    const ids = [...new Set(itens.map((i) => i.atorId).filter((x): x is number => !!x))];
    if (ids.length === 0) return;
    const pessoas = await this.prisma.usuario.findMany({
      where: { id: { in: ids } },
      select: { id: true, nomeCompleto: true },
    });
    const nomes = new Map(pessoas.map((p) => [p.id, p.nomeCompleto]));
    for (const item of itens) {
      if (item.atorId) {
        item.ator = {
          id: item.atorId,
          nome: nomes.get(item.atorId) ?? `conta #${item.atorId} (removida)`,
        };
      }
    }
  }
}

/** Uma linha legível de um JSON de auditoria: `ativo: false · motivo: …`. */
export function resumirDados(dados: unknown): string | null {
  if (!dados || typeof dados !== 'object' || Array.isArray(dados)) return null;
  const partes = Object.entries(dados as Record<string, unknown>)
    .slice(0, 4)
    .map(([k, v]) => `${k}: ${typeof v === 'object' ? JSON.stringify(v) : String(v)}`);
  const texto = partes.join(' · ');
  return texto ? texto.slice(0, 300) : null;
}
