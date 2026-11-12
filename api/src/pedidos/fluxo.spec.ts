import {
  EstadoDaCompra,
  derivarStatus,
  descreverRota,
  idDoNumero,
  montarFluxo,
  numeroDoPedido,
} from './fluxo';

const base: EstadoDaCompra = {
  coletaStatus: 'negociando',
  compradorAtualId: 9,
  pedidoCompradorId: 9,
  temReserva: false,
  pago: false,
  tipoLogistica: null,
  transportadoraDefinida: false,
};

describe('derivarStatus — o status segue o fluxo do diagrama', () => {
  it.each<[string, Partial<EstadoDaCompra>, string]>([
    ['preço fechado, sem horário', {}, 'aguardando_agendamento'],
    ['horário reservado, esperando o vendedor', { temReserva: true }, 'aguardando_aceite'],
    ['vendedor aceitou, sem pagamento', { coletaStatus: 'agendada' }, 'aguardando_pagamento'],
    [
      'pago, frete terceirizado sem transportadora',
      { coletaStatus: 'agendada', pago: true, tipoLogistica: 'terceirizada' },
      'aguardando_transportadora',
    ],
    [
      'pago, transportadora aceitou',
      { coletaStatus: 'agendada', pago: true, tipoLogistica: 'terceirizada', transportadoraDefinida: true },
      'pronto_para_coleta',
    ],
    [
      'pago, retirada pelo comprador (não espera transportadora)',
      { coletaStatus: 'agendada', pago: true, tipoLogistica: 'retirada' },
      'pronto_para_coleta',
    ],
    ['material a caminho', { coletaStatus: 'em_transito', pago: true }, 'em_transporte'],
    ['recebimento confirmado', { coletaStatus: 'finalizada', pago: true }, 'concluido'],
    ['coleta cancelada', { coletaStatus: 'cancelada' }, 'cancelado'],
  ])('%s', (_nome, estado, esperado) => {
    expect(derivarStatus({ ...base, ...estado })).toBe(esperado);
  });

  it('a compra passou a outro comprador (ou foi desfeita): o pedido deste é cancelado', () => {
    expect(derivarStatus({ ...base, compradorAtualId: null })).toBe('cancelado');
    expect(derivarStatus({ ...base, coletaStatus: 'agendada', compradorAtualId: 10 })).toBe('cancelado');
  });

  it('coleta de volta ao mercado não tem compra em andamento', () => {
    expect(derivarStatus({ ...base, coletaStatus: 'disponivel' })).toBe('cancelado');
  });
});

describe('número do pedido', () => {
  it('sequencial com seis dígitos', () => {
    expect(numeroDoPedido(1)).toBe('PED-000001');
    expect(numeroDoPedido(1234)).toBe('PED-001234');
  });
  it('a busca aceita o número em qualquer forma', () => {
    expect(idDoNumero('PED-000012')).toBe(12);
    expect(idDoNumero('ped-12')).toBe(12);
    expect(idDoNumero('#12')).toBe(12);
    expect(idDoNumero(' 12 ')).toBe(12);
    expect(idDoNumero('papelão')).toBeNull();
    expect(idDoNumero('')).toBeNull();
  });
});

describe('montarFluxo — o andamento etapa por etapa', () => {
  const ev = (para: string, iso: string) => ({ para, criadoEm: iso });

  it('marca o que foi feito, a etapa atual e o que falta', () => {
    const f = montarFluxo('aguardando_pagamento', 'retirada', [
      ev('aguardando_agendamento', '2026-10-24T10:00:00.000Z'),
      ev('aguardando_aceite', '2026-10-24T10:05:00.000Z'),
      ev('aguardando_pagamento', '2026-10-24T11:00:00.000Z'),
    ]);
    expect(f.map((e) => [e.status, e.situacao])).toEqual([
      ['aguardando_agendamento', 'feita'],
      ['aguardando_aceite', 'feita'],
      ['aguardando_pagamento', 'atual'],
      ['aguardando_transportadora', 'nao_se_aplica'],
      ['pronto_para_coleta', 'pendente'],
      ['em_transporte', 'pendente'],
      ['concluido', 'pendente'],
    ]);
    expect(f[1].em).toBe('2026-10-24T10:05:00.000Z');
  });

  it('com frete terceirizado, a espera pela transportadora é etapa', () => {
    const f = montarFluxo('aguardando_transportadora', 'terceirizada', [
      ev('aguardando_agendamento', '2026-10-24T10:00:00Z'),
      ev('aguardando_aceite', '2026-10-24T10:01:00Z'),
      ev('aguardando_pagamento', '2026-10-24T10:02:00Z'),
      ev('aguardando_transportadora', '2026-10-24T10:03:00Z'),
    ]);
    expect(f.find((e) => e.status === 'aguardando_transportadora')?.situacao).toBe('atual');
  });

  it('etapa atravessada sem registro aparece como pulada', () => {
    const f = montarFluxo('concluido', 'retirada', [
      ev('aguardando_agendamento', '2026-10-24T10:00:00Z'),
      ev('aguardando_aceite', '2026-10-24T10:01:00Z'),
      ev('aguardando_pagamento', '2026-10-24T10:02:00Z'),
      ev('pronto_para_coleta', '2026-10-24T10:03:00Z'),
      ev('concluido', '2026-10-24T12:00:00Z'),
    ]);
    expect(f.find((e) => e.status === 'em_transporte')?.situacao).toBe('pulada');
    expect(f.find((e) => e.status === 'concluido')?.situacao).toBe('atual');
  });

  it('pedido reconstituído conta as etapas anteriores como feitas, mesmo sem data', () => {
    const f = montarFluxo('pronto_para_coleta', 'retirada', [ev('aguardando_agendamento', '2026-10-01T10:00:00Z')], true);
    expect(f.find((e) => e.status === 'aguardando_pagamento')?.situacao).toBe('feita');
  });

  it('cancelado: o que foi alcançado fica feito e a lista termina no cancelamento', () => {
    const f = montarFluxo('cancelado', 'retirada', [
      ev('aguardando_agendamento', '2026-10-24T10:00:00Z'),
      ev('aguardando_aceite', '2026-10-24T10:01:00Z'),
      ev('cancelado', '2026-10-26T10:01:00Z'),
    ]);
    expect(f.find((e) => e.status === 'aguardando_aceite')?.situacao).toBe('feita');
    expect(f.find((e) => e.status === 'aguardando_pagamento')?.situacao).toBe('pendente');
    expect(f[f.length - 1]).toMatchObject({ status: 'cancelado', situacao: 'atual', em: '2026-10-26T10:01:00.000Z' });
  });
});

describe('descreverRota', () => {
  it('traduz as rotas do fluxo e devolve a rota crua quando não conhece', () => {
    expect(descreverRota('patch', '/api/compras/:id/desistir')).toBe('Comprador desistiu da compra');
    expect(descreverRota('POST', '/api/coisa/:id')).toBe('POST /api/coisa/:id');
  });
});
