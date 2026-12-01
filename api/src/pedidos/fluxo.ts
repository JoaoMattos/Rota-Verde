/**
 * O FLUXO DO PEDIDO — regras puras, sem banco, para serem testadas sozinhas.
 *
 * Os status seguem o diagrama do processo de compra
 * (docs/13-Processo-de-Compra-Vigente.md), na ordem em que a compra anda:
 *
 *   preço fecha → comprador escolhe data, hora e transporte → vendedor aceita
 *   → comprador paga (custódia) → transportadora aceita o frete (só no
 *   terceirizado) → coleta/entrega → comprador confirma o recebimento e o
 *   pagamento é liberado ao vendedor.
 *
 * O status NÃO é escrito à mão em lugar nenhum. Ele é DERIVADO do estado real
 * da coleta, do pagamento e do frete por `derivarStatus`, e o serviço grava o
 * resultado quando ele muda. Assim o pedido não tem como contradizer o que de
 * fato aconteceu: se a coleta foi finalizada, o pedido está concluído.
 */

export const STATUS_PEDIDO = [
  'aguardando_agendamento',
  'aguardando_aceite',
  'aguardando_pagamento',
  'aguardando_transportadora',
  'pronto_para_coleta',
  'em_transporte',
  'concluido',
  'cancelado',
] as const;

export type StatusPedido = (typeof STATUS_PEDIDO)[number];

export const ROTULO_STATUS: Record<StatusPedido, string> = {
  aguardando_agendamento: 'Aguardando agendamento',
  aguardando_aceite: 'Aguardando aceite do vendedor',
  aguardando_pagamento: 'Aguardando pagamento',
  aguardando_transportadora: 'Aguardando transportadora',
  pronto_para_coleta: 'Pronto para coleta',
  em_transporte: 'Em transporte',
  concluido: 'Concluído',
  cancelado: 'Cancelado',
};

/** O que cada etapa significa, para quem acompanha o pedido no painel. */
export const DESCRICAO_STATUS: Record<StatusPedido, string> = {
  aguardando_agendamento: 'O preço fechou; o comprador escolhe data, hora e como o material sai.',
  aguardando_aceite: 'Data e transporte escolhidos; o vendedor tem 48 h para aceitar a compra.',
  aguardando_pagamento: 'O vendedor aceitou; o comprador paga em Minhas Compras.',
  aguardando_transportadora: 'Pago e em custódia; o frete terceirizado espera uma transportadora aceitar.',
  pronto_para_coleta: 'Pago e com transporte definido; aguardando a data da coleta.',
  em_transporte: 'O material saiu e está a caminho do comprador.',
  concluido: 'O comprador confirmou o recebimento e o pagamento foi liberado ao vendedor.',
  cancelado: 'A compra foi desfeita: desistência, recusa do vendedor, prazo vencido ou cancelamento.',
};

export const STATUS_ENCERRADOS: readonly StatusPedido[] = ['concluido', 'cancelado'];

export const ehEncerrado = (s: string) => (STATUS_ENCERRADOS as readonly string[]).includes(s);

/** PED-000012. O número do pedido é o próprio id, sequencial. */
export function numeroDoPedido(id: number): string {
  return `PED-${String(id).padStart(6, '0')}`;
}

/** Aceita "PED-000012", "ped-12", "#12" ou "12". */
export function idDoNumero(texto: string | null | undefined): number | null {
  const m = /^\s*(?:ped-?|#)?0*(\d{1,9})\s*$/i.exec(texto ?? '');
  return m ? Number(m[1]) : null;
}

export interface EstadoDaCompra {
  /** Situação da coleta (o anúncio). */
  coletaStatus: string;
  /** Comprador ligado à coleta AGORA. */
  compradorAtualId: number | null;
  /** Comprador do pedido. Se não for o atual, a compra foi desfeita. */
  pedidoCompradorId: number;
  /** O comprador já reservou uma janela de data e hora. */
  temReserva: boolean;
  /** Há pagamento deste comprador em custódia ou já liberado. */
  pago: boolean;
  tipoLogistica: string | null;
  /** Uma transportadora aceitou o frete. */
  transportadoraDefinida: boolean;
}

export function derivarStatus(e: EstadoDaCompra): StatusPedido {
  if (e.compradorAtualId !== e.pedidoCompradorId) return 'cancelado';

  switch (e.coletaStatus) {
    case 'finalizada':
      return 'concluido';
    case 'cancelada':
      return 'cancelado';
    case 'em_transito':
      return 'em_transporte';
    case 'agendada':
      if (!e.pago) return 'aguardando_pagamento';
      if (e.tipoLogistica === 'terceirizada' && !e.transportadoraDefinida) {
        return 'aguardando_transportadora';
      }
      return 'pronto_para_coleta';
    case 'negociando':
      return e.temReserva ? 'aguardando_aceite' : 'aguardando_agendamento';
    default:
      // 'disponivel' com este comprador não acontece: desfazer a compra
      // devolve a coleta ao mercado SEM comprador. Se acontecer, não há
      // compra em andamento.
      return 'cancelado';
  }
}

// ---------------------------------------------------------------------------
// As etapas, para desenhar o andamento no painel
// ---------------------------------------------------------------------------

/** As etapas na ordem do fluxo; `cancelado` não é etapa, é saída. */
export const ETAPAS: readonly StatusPedido[] = STATUS_PEDIDO.filter((s) => s !== 'cancelado');

export type SituacaoEtapa = 'feita' | 'atual' | 'pendente' | 'nao_se_aplica' | 'pulada';

export interface EtapaDoFluxo {
  status: StatusPedido;
  rotulo: string;
  descricao: string;
  situacao: SituacaoEtapa;
  /** Quando o pedido ENTROU nesta etapa, se entrou. */
  em: string | null;
}

/**
 * O andamento do pedido etapa por etapa.
 *
 * - `nao_se_aplica`: "Aguardando transportadora" quando o frete não é
 *   terceirizado.
 * - `pulada`: etapa anterior à atual pela qual o pedido não passou (por
 *   exemplo, "Em transporte" quando o comprador confirma o recebimento sem
 *   que ninguém tenha marcado a saída do material).
 * - Num pedido cancelado, as etapas alcançadas ficam `feita`, as seguintes,
 *   `pendente`, e a lista termina com a etapa `cancelado` como `atual`.
 * - Num pedido RECONSTITUÍDO (compra anterior à tabela), as etapas anteriores
 *   à atual contam como `feita` mesmo sem data: aconteceram, só não foram
 *   registradas na hora.
 */
export function montarFluxo(
  statusAtual: string,
  tipoLogistica: string | null,
  eventos: { para: string; criadoEm: Date | string }[],
  reconstituido = false,
): EtapaDoFluxo[] {
  const entrouEm = new Map<string, string>();
  for (const ev of eventos) {
    if (!entrouEm.has(ev.para)) entrouEm.set(ev.para, new Date(ev.criadoEm).toISOString());
  }
  const terceirizado = tipoLogistica === 'terceirizada';
  const cancelado = statusAtual === 'cancelado';

  // Até onde o pedido chegou: a etapa atual, ou — se cancelado — a última
  // etapa em que ele de fato esteve.
  let alcance = ETAPAS.indexOf(statusAtual as StatusPedido);
  if (cancelado) {
    alcance = -1;
    ETAPAS.forEach((s, i) => {
      if (entrouEm.has(s)) alcance = i;
    });
  }

  const etapas: EtapaDoFluxo[] = ETAPAS.map((s, i) => {
    let situacao: SituacaoEtapa;
    if (s === 'aguardando_transportadora' && !terceirizado && tipoLogistica !== null) {
      situacao = 'nao_se_aplica';
    } else if (!cancelado && i === alcance) {
      situacao = 'atual';
    } else if (i < alcance || (cancelado && i === alcance)) {
      situacao = entrouEm.has(s) || i === 0 || reconstituido ? 'feita' : 'pulada';
    } else {
      situacao = 'pendente';
    }
    return {
      status: s,
      rotulo: ROTULO_STATUS[s],
      descricao: DESCRICAO_STATUS[s],
      situacao,
      em: entrouEm.get(s) ?? null,
    };
  });

  if (cancelado) {
    etapas.push({
      status: 'cancelado',
      rotulo: ROTULO_STATUS.cancelado,
      descricao: DESCRICAO_STATUS.cancelado,
      situacao: 'atual',
      em: entrouEm.get('cancelado') ?? null,
    });
  }
  return etapas;
}

// ---------------------------------------------------------------------------
// De onde veio a mudança
// ---------------------------------------------------------------------------

const DESCRICAO_DA_ROTA: Record<string, string> = {
  'POST /api/compras/:id/aceitar': 'Comprador aceitou o preço fixo',
  // Desde o RF23 a mesma rota leva também a contraproposta do vendedor.
  'POST /api/compras/:id/proposta': 'Proposta ou contraproposta de preço enviada',
  'PATCH /api/compras/negociacao/:id/aceitar': 'Proposta de preço aceita',
  'PATCH /api/compras/negociacao/:id/recusar': 'Proposta de preço recusada',
  'POST /api/compras/:id/agendar': 'Comprador escolheu data, hora e transporte',
  'PATCH /api/compras/:id/desistir': 'Comprador desistiu da compra',
  'PATCH /api/compras/:id/responder-compra': 'Vendedor respondeu à compra',
  'PATCH /api/compras/:id/logistica': 'Comprador definiu o transporte',
  'PATCH /api/compras/:id/finalizar-entrega': 'Comprador confirmou o recebimento',
  'POST /api/pagamentos/:id': 'Comprador abriu a cobrança',
  'POST /api/pagamentos/:id/confirmar-simulado': 'Pagamento processado',
  'PATCH /api/pagamentos/:id/cancelar': 'Cobrança cancelada',
  'PATCH /api/transporte/:id/aceitar-fixo': 'Transportadora aceitou o frete',
  'POST /api/transporte/:id/proposta-preco': 'Transportadora propôs preço de frete',
  'PATCH /api/transporte/:id/aceitar-proposta': 'Proposta de frete aceita',
  'PATCH /api/transporte/:id/recusar-proposta': 'Proposta de frete recusada',
  'PATCH /api/coletas/:id/status': 'Situação da coleta alterada',
};

/** "PATCH /api/compras/:id/desistir" vira "Comprador desistiu da compra". */
export function descreverRota(metodo: string, rota: string): string {
  const chave = `${metodo.toUpperCase()} ${rota}`;
  return DESCRICAO_DA_ROTA[chave] ?? chave;
}
