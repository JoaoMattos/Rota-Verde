import { Injectable, NotFoundException } from '@nestjs/common';
import { ColetaStatus, Prisma, TipoLogistica } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { AdminEventosService } from './admin-eventos.service';
import { montarCsv } from './csv';
import { reais } from './periodo';
import { ROTULO_STATUS, StatusPedido, numeroDoPedido } from '../pedidos/fluxo';

export const STATUS_PEDIDO: readonly ColetaStatus[] = [
  'disponivel',
  'negociando',
  'agendada',
  'em_transito',
  'finalizada',
  'cancelada',
];

const LOGISTICAS: readonly TipoLogistica[] = [
  'retirada',
  'entrega_gerador',
  'terceirizada',
];

export interface FiltroPedidos {
  busca?: string;
  status?: string;
  logistica?: string;
  usuarioId?: number;
  desde?: string;
  ate?: string;
  pagina?: number;
  tamanho?: number;
}

export const LIMITE_EXPORTACAO_PEDIDOS = 10_000;

const pessoa = { select: { id: true, nomeCompleto: true, email: true } } as const;

/** Campos de uma linha da lista. `fotos` fica de fora: é base64 de até 2 MB. */
const SELECAO_LISTA = {
  id: true,
  status: true,
  modeloPreco: true,
  precoSugerido: true,
  precoFinal: true,
  precoFrete: true,
  tipoLogistica: true,
  enderecoOrigem: true,
  quantidadeEstimada: true,
  criadoEm: true,
  atualizadoEm: true,
  agendadaPara: true,
  finalizadaEm: true,
  canceladaEm: true,
  deletadoEm: true,
  gerador: pessoa,
  comprador: pessoa,
  transportadora: pessoa,
  materiais: {
    select: {
      categoria: true,
      descricao: true,
      quantidadeEstimadaKg: true,
      quantidadeRealKg: true,
    },
  },
  pagamentos: {
    orderBy: { id: 'desc' },
    take: 1,
    select: { situacao: true, meio: true, valorTotal: true, simulado: true },
  },
  documentos: { select: { tipo: true, situacao: true } },
  _count: { select: { negociacoes: true, mensagens: true } },
} satisfies Prisma.ColetaSelect;

type LinhaPedido = Prisma.ColetaGetPayload<{ select: typeof SELECAO_LISTA }>;

const nomeDe = (p: { id: number; nomeCompleto: string } | null) =>
  p ? { id: p.id, nome: p.nomeCompleto } : null;

function pesoKg(materiais: LinhaPedido['materiais']): number | null {
  let total = 0;
  let algum = false;
  for (const m of materiais) {
    const kg = m.quantidadeRealKg ?? m.quantidadeEstimadaKg;
    if (kg !== null && kg !== undefined) {
      total += Number(kg);
      algum = true;
    }
  }
  return algum ? Math.round(total * 100) / 100 : null;
}

export function resumoDoPedido(c: LinhaPedido) {
  const pagamento = c.pagamentos[0] ?? null;
  return {
    id: c.id,
    status: c.status,
    modeloPreco: c.modeloPreco,
    valor: reais(c.precoFinal ?? c.precoSugerido),
    frete: c.precoFrete === null ? null : reais(c.precoFrete),
    logistica: c.tipoLogistica,
    materiais: c.materiais.map((m) => m.descricao).join(', '),
    pesoKg: pesoKg(c.materiais),
    quantidade: c.quantidadeEstimada,
    endereco: c.enderecoOrigem,
    vendedor: nomeDe(c.gerador),
    comprador: nomeDe(c.comprador),
    transportadora: nomeDe(c.transportadora),
    pagamento: pagamento
      ? {
          situacao: pagamento.situacao,
          meio: pagamento.meio,
          valor: reais(pagamento.valorTotal),
          simulado: pagamento.simulado,
        }
      : null,
    documentos: c.documentos.map((d) => ({ tipo: d.tipo, situacao: d.situacao })),
    propostas: c._count.negociacoes,
    mensagens: c._count.mensagens,
    criadoEm: c.criadoEm.toISOString(),
    atualizadoEm: c.atualizadoEm.toISOString(),
    agendadaPara: c.agendadaPara?.toISOString() ?? null,
    finalizadaEm: c.finalizadaEm?.toISOString() ?? null,
    canceladaEm: c.canceladaEm?.toISOString() ?? null,
    excluida: c.deletadoEm !== null,
  };
}

/**
 * PEDIDOS — rastreabilidade de toda operação de todos os usuários.
 *
 * "Pedido" aqui é a COLETA: é ela que nasce como oferta, recebe propostas,
 * vira compra, é paga, transportada, entregue e documentada. Todo o resto
 * (negociação, pagamento, frete, documento, mensagem) pendura nela pelo
 * `coleta_id`.
 *
 * A lista mostra TODAS as coletas, inclusive as excluídas (`deletado_em`):
 * rastreabilidade que esconde o que foi apagado não é rastreabilidade.
 *
 * Só leitura. O que o administrador vê da conversa são os CONTADORES e os
 * marcos de sistema — não o texto que as partes trocaram. Ler a conversa
 * privada de alguém é outra decisão (LGPD), que esta tela não toma.
 */
@Injectable()
export class AdminAnunciosService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly eventos: AdminEventosService,
  ) {}

  montarFiltro(f: FiltroPedidos): Prisma.ColetaWhereInput {
    const e: Prisma.ColetaWhereInput[] = [];

    if (f.status && (STATUS_PEDIDO as readonly string[]).includes(f.status)) {
      e.push({ status: f.status as ColetaStatus });
    }
    if (f.logistica && (LOGISTICAS as readonly string[]).includes(f.logistica)) {
      e.push({ tipoLogistica: f.logistica as TipoLogistica });
    }
    if (f.usuarioId) {
      e.push({
        OR: [
          { geradorId: f.usuarioId },
          { compradorId: f.usuarioId },
          { transportadoraId: f.usuarioId },
        ],
      });
    }
    if (f.desde || f.ate) {
      e.push({
        criadoEm: {
          ...(f.desde ? { gte: new Date(f.desde) } : {}),
          ...(f.ate ? { lte: new Date(f.ate) } : {}),
        },
      });
    }

    const busca = f.busca?.trim();
    if (busca) {
      const numero = busca.replace(/^#/, '');
      if (/^\d+$/.test(numero)) {
        e.push({ id: Number(numero) });
      } else {
        const pessoaCom = { OR: [{ nomeCompleto: { contains: busca } }, { email: { contains: busca } }] };
        e.push({
          OR: [
            { gerador: pessoaCom },
            { comprador: pessoaCom },
            { transportadora: pessoaCom },
            { materiais: { some: { descricao: { contains: busca } } } },
            { enderecoOrigem: { contains: busca } },
          ],
        });
      }
    }

    return e.length > 0 ? { AND: e } : {};
  }

  async listar(f: FiltroPedidos) {
    const pagina = f.pagina ?? 1;
    const tamanho = f.tamanho ?? 25;
    const where = this.montarFiltro(f);

    const [total, linhas, porStatus] = await Promise.all([
      this.prisma.coleta.count({ where }),
      this.prisma.coleta.findMany({
        where,
        orderBy: { criadoEm: 'desc' },
        skip: (pagina - 1) * tamanho,
        take: tamanho,
        select: SELECAO_LISTA,
      }),
      // As fichas de situação contam SEM o filtro de situação: são elas que
      // a pessoa clica para trocar de situação, e com o filtro aplicado todas
      // as outras mostrariam zero.
      this.prisma.coleta.groupBy({
        by: ['status'],
        where: this.montarFiltro({ ...f, status: undefined }),
        _count: { _all: true },
      }),
    ]);

    const contagem: Record<string, number> = {};
    for (const s of STATUS_PEDIDO) contagem[s] = 0;
    for (const l of porStatus) contagem[l.status] = l._count._all;

    return {
      pagina,
      tamanho,
      total,
      porStatus: contagem,
      itens: linhas.map(resumoDoPedido),
    };
  }

  /**
   * Tudo sobre UM pedido: as partes, o dinheiro, o frete, os documentos, a
   * linha do tempo dos processos e as chamadas à API que o tocaram.
   */
  async detalhar(id: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id },
      select: {
        ...SELECAO_LISTA,
        observacoes: true,
        motivoCancelamento: true,
        formasPagamento: true,
        expiraEm: true,
        enderecoDestino: true,
        freteSugerido: true,
        latOrigem: true,
        lngOrigem: true,
        disponibilidades: {
          orderBy: { dia: 'asc' },
          select: {
            id: true,
            dia: true,
            horaInicio: true,
            horaFim: true,
            tiposLogistica: true,
            reservado: true,
            reservadoPor: true,
            reservadoEm: true,
            confirmado: true,
          },
        },
        negociacoes: {
          orderBy: { criadoEm: 'asc' },
          select: {
            id: true,
            valorProposto: true,
            status: true,
            rodada: true,
            criadoEm: true,
            respondidaEm: true,
            proponente: { select: { id: true, nomeCompleto: true } },
          },
        },
        propostasTransporte: {
          orderBy: { criadoEm: 'asc' },
          select: {
            id: true,
            status: true,
            modeloPrecoTransporte: true,
            valorFrete: true,
            valorFretePropostos: true,
            prazoEstimado: true,
            criadoEm: true,
            respondidaEm: true,
            transportadora: { select: { id: true, nomeCompleto: true } },
          },
        },
        transacao: true,
      },
    });
    if (!coleta) throw new NotFoundException(`Pedido #${id} não encontrado`);

    // A seleção acima é grande demais para o tipo inferido valer a leitura;
    // daqui em diante os campos são acessados pelo nome que a seleção pediu.
    const c = coleta as any;

    const [pagamentos, documentos, mensagens, avaliacoes, linhaDoTempo] =
      await Promise.all([
        this.prisma.pagamento.findMany({
          where: { coletaId: id },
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
            tentativa: true,
            motivoRecusa: true,
            criadoEm: true,
            pagoEm: true,
            liberadoEm: true,
            encerradoEm: true,
            eventos: {
              orderBy: { criadoEm: 'asc' },
              select: { id: true, de: true, para: true, ator: true, atorId: true, detalhe: true, criadoEm: true },
            },
          },
        }),
        this.prisma.documento.findMany({
          where: { coletaId: id },
          orderBy: { id: 'asc' },
          select: {
            id: true,
            tipo: true,
            situacao: true,
            ambiente: true,
            simulado: true,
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
        }),
        this.prisma.mensagem.groupBy({
          by: ['tipo'],
          where: { coletaId: id },
          _count: { _all: true },
          _min: { criadoEm: true },
          _max: { criadoEm: true },
        }),
        this.prisma.avaliacao.findMany({
          where: { coletaId: id },
          select: {
            nota: true,
            comentario: true,
            criadoEm: true,
            avaliador: { select: { id: true, nomeCompleto: true } },
            avaliado: { select: { id: true, nomeCompleto: true } },
          },
        }),
        this.eventos.listar({
          coletaId: id,
          desde: new Date(0),
          limite: 500,
        }),
      ]);

    const requisicoes = await this.requisicoesDaColeta(id, {
      pagamentos: pagamentos.map((p) => p.id),
      negociacoes: (c.negociacoes ?? []).map((n: { id: number }) => n.id),
      propostas: (c.propostasTransporte ?? []).map((p: { id: number }) => p.id),
      documentos: documentos.map((d) => d.id),
    });

    const humanas = mensagens.find((m) => m.tipo === 'usuario');
    const sistema = mensagens.find((m) => m.tipo === 'sistema');

    // As compras deste anúncio, numeradas. Sem a tabela (migração pendente),
    // a lista vem vazia e o resto do detalhe segue.
    const pedidosDaColeta = await Promise.resolve()
      .then(() => this.prisma.pedido.findMany({
        where: { coletaId: id },
        orderBy: { id: 'desc' },
        select: {
          id: true,
          status: true,
          iniciadoEm: true,
          encerradoEm: true,
          comprador: { select: { id: true, nomeCompleto: true } },
        },
      }))
      .catch(() => []);

    return {
      pedidos: pedidosDaColeta.map((p) => ({
        id: p.id,
        numero: numeroDoPedido(p.id),
        status: p.status,
        statusRotulo: ROTULO_STATUS[p.status as StatusPedido] ?? p.status,
        comprador: nomeDe(p.comprador),
        iniciadoEm: p.iniciadoEm.toISOString(),
        encerradoEm: p.encerradoEm?.toISOString() ?? null,
      })),
      resumo: resumoDoPedido(c as LinhaPedido),
      detalhes: {
        observacoes: c.observacoes ?? null,
        motivoCancelamento: c.motivoCancelamento ?? null,
        formasPagamentoAnunciadas: c.formasPagamento ?? null,
        expiraEm: c.expiraEm?.toISOString() ?? null,
        enderecoDestino: c.enderecoDestino ?? null,
        freteSugerido: c.freteSugerido === null || c.freteSugerido === undefined ? null : reais(c.freteSugerido),
        coordenadas:
          typeof c.latOrigem === 'number' ? { lat: c.latOrigem, lng: c.lngOrigem } : null,
      },
      horarios: (c.disponibilidades ?? []).map((d: any) => ({
        id: d.id,
        dia: d.dia.toISOString().slice(0, 10),
        inicio: d.horaInicio.toISOString().slice(11, 16),
        fim: d.horaFim.toISOString().slice(11, 16),
        modalidades: d.tiposLogistica,
        reservado: d.reservado,
        reservadoPor: d.reservadoPor,
        reservadoEm: d.reservadoEm?.toISOString() ?? null,
        confirmado: d.confirmado,
      })),
      negociacoes: (c.negociacoes ?? []).map((n: any) => ({
        id: n.id,
        valor: reais(n.valorProposto),
        status: n.status,
        rodada: n.rodada,
        proponente: nomeDe(n.proponente),
        criadoEm: n.criadoEm.toISOString(),
        respondidaEm: n.respondidaEm?.toISOString() ?? null,
      })),
      fretes: (c.propostasTransporte ?? []).map((p: any) => ({
        id: p.id,
        status: p.status,
        modelo: p.modeloPrecoTransporte,
        valor: p.valorFrete === null ? null : reais(p.valorFrete),
        valorProposto: p.valorFretePropostos === null ? null : reais(p.valorFretePropostos),
        prazo: p.prazoEstimado,
        transportadora: nomeDe(p.transportadora),
        criadoEm: p.criadoEm.toISOString(),
        respondidaEm: p.respondidaEm?.toISOString() ?? null,
      })),
      transacao: c.transacao
        ? {
            valorCompra: reais(c.transacao.valorCompra),
            comissaoComprador: reais(c.transacao.comissaoComprador),
            comissaoVendedor: reais(c.transacao.comissaoVendedor),
            valorFrete: c.transacao.valorFrete === null ? null : reais(c.transacao.valorFrete),
            comissaoTransporte:
              c.transacao.comissaoTransporte === null ? null : reais(c.transacao.comissaoTransporte),
            totalPlataforma: reais(c.transacao.totalPlataforma),
            criadoEm: c.transacao.criadoEm.toISOString(),
          }
        : null,
      pagamentos: pagamentos.map((p) => ({
        id: p.id,
        meio: p.meio,
        situacao: p.situacao,
        simulado: p.simulado,
        provedor: p.provedor,
        valorMaterial: reais(p.valorMaterial),
        valorFrete: p.valorFrete === null ? null : reais(p.valorFrete),
        comissaoComprador: reais(p.comissaoComprador),
        valorTotal: reais(p.valorTotal),
        tentativa: p.tentativa,
        motivoRecusa: p.motivoRecusa,
        criadoEm: p.criadoEm.toISOString(),
        pagoEm: p.pagoEm?.toISOString() ?? null,
        liberadoEm: p.liberadoEm?.toISOString() ?? null,
        encerradoEm: p.encerradoEm?.toISOString() ?? null,
        eventos: p.eventos.map((e) => ({ ...e, criadoEm: e.criadoEm.toISOString() })),
      })),
      documentos: documentos.map((d) => ({
        ...d,
        emitidoEm: d.emitidoEm?.toISOString() ?? null,
        criadoEm: d.criadoEm.toISOString(),
        eventos: d.eventos.map((e) => ({ ...e, criadoEm: e.criadoEm.toISOString() })),
      })),
      conversa: {
        mensagensDasPartes: humanas?._count._all ?? 0,
        mensagensDoSistema: sistema?._count._all ?? 0,
        primeira: humanas?._min.criadoEm?.toISOString() ?? null,
        ultima: humanas?._max.criadoEm?.toISOString() ?? null,
      },
      avaliacoes: avaliacoes.map((a) => ({
        nota: a.nota,
        comentario: a.comentario,
        criadoEm: a.criadoEm.toISOString(),
        avaliador: nomeDe(a.avaliador),
        avaliado: nomeDe(a.avaliado),
      })),
      linhaDoTempo: linhaDoTempo.itens,
      requisicoes,
    };
  }

  /**
   * As chamadas à API que tocaram este pedido — diretamente (`/coletas/42`,
   * `/compras/42/...`) ou por um registro dele (o pagamento 7, a proposta
   * de frete 3). Sem a tabela `log_requisicao`, devolve o motivo em vez de
   * derrubar o detalhe inteiro.
   */
  async requisicoesDaColeta(
    coletaId: number,
    ids: { pagamentos: number[]; negociacoes: number[]; propostas: number[]; documentos: number[] },
    desde?: Date,
  ) {
    const condicoes: Prisma.LogRequisicaoWhereInput[] = [
      { entidade: 'coleta', entidadeId: coletaId },
    ];
    const ligar = (entidade: string, lista: number[]) => {
      if (lista.length > 0) condicoes.push({ entidade, entidadeId: { in: lista } });
    };
    ligar('pagamento', ids.pagamentos);
    ligar('negociacao', ids.negociacoes);
    ligar('proposta_transporte', ids.propostas);
    ligar('documento', ids.documentos);

    try {
      const linhas = await this.prisma.logRequisicao.findMany({
        where: { OR: condicoes, ...(desde ? { criadoEm: { gte: desde } } : {}) },
        orderBy: { criadoEm: 'desc' },
        take: 500,
      });
      const nomes = await this.nomes(linhas.map((l) => l.usuarioId));
      return {
        disponivel: true,
        motivo: null,
        itens: linhas.map((l) => ({
          id: l.id,
          em: l.criadoEm.toISOString(),
          metodo: l.metodo,
          caminho: l.caminho,
          status: l.status,
          duracaoMs: l.duracaoMs,
          erro: l.erro,
          usuario: l.usuarioId
            ? { id: l.usuarioId, nome: nomes.get(l.usuarioId) ?? `conta #${l.usuarioId} (removida)` }
            : null,
        })),
      };
    } catch {
      return {
        disponivel: false,
        motivo:
          'O registro de chamadas ainda não existe no banco (migração log_requisicao não aplicada).',
        itens: [],
      };
    }
  }

  async exportar(f: FiltroPedidos) {
    const linhas = await this.prisma.coleta.findMany({
      where: this.montarFiltro(f),
      orderBy: { criadoEm: 'desc' },
      take: LIMITE_EXPORTACAO_PEDIDOS,
      select: SELECAO_LISTA,
    });
    const itens = linhas.map(resumoDoPedido);
    const csv = montarCsv(
      [
        'pedido',
        'criado_em',
        'status',
        'materiais',
        'peso_kg',
        'valor',
        'frete',
        'logistica',
        'vendedor',
        'comprador',
        'transportadora',
        'pagamento',
        'meio',
        'documentos',
        'agendada_para',
        'finalizada_em',
        'cancelada_em',
        'excluida',
      ],
      itens.map((p) => [
        p.id,
        p.criadoEm,
        p.status,
        p.materiais,
        p.pesoKg,
        p.valor,
        p.frete,
        p.logistica ?? '',
        p.vendedor?.nome ?? '',
        p.comprador?.nome ?? '',
        p.transportadora?.nome ?? '',
        p.pagamento?.situacao ?? '',
        p.pagamento?.meio ?? '',
        p.documentos.map((d) => `${d.tipo}:${d.situacao}`).join(' '),
        p.agendadaPara ?? '',
        p.finalizadaEm ?? '',
        p.canceladaEm ?? '',
        p.excluida ? 'sim' : 'nao',
      ]),
    );
    return { csv, linhas: itens.length, truncado: itens.length >= LIMITE_EXPORTACAO_PEDIDOS };
  }

  private async nomes(ids: (number | null)[]) {
    const unicos = [...new Set(ids.filter((x): x is number => !!x))];
    if (unicos.length === 0) return new Map<number, string>();
    const pessoas = await this.prisma.usuario.findMany({
      where: { id: { in: unicos } },
      select: { id: true, nomeCompleto: true },
    });
    return new Map(pessoas.map((p) => [p.id, p.nomeCompleto]));
  }
}
