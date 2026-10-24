import { Prisma } from '@prisma/client';
import { PedidosService } from './pedidos.service';

/**
 * Banco de mentira, em memória, com só o que o serviço usa. O suficiente para
 * percorrer a vida inteira de uma compra e ver o pedido acompanhar.
 */
const clonar = (o: any) => (o ? { ...o } : null);

function montar() {
  const coletas = new Map<number, any>();
  const pedidos: any[] = [];
  const eventos: any[] = [];
  const pagamentos: any[] = [];
  const reservas: any[] = [];
  const negociacoes: any[] = [];
  let proximo = 1;

  const prisma: any = {
    coleta: {
      findUnique: jest.fn(async ({ where }: any) => {
        const c = coletas.get(where.id);
        return c ? { ...c } : null;
      }),
      findMany: jest.fn(async () =>
        [...coletas.values()].map((c) => ({ id: c.id, atualizadoEm: c.atualizadoEm, pagamentos: [] })),
      ),
    },
    pedido: {
      findFirst: jest.fn(async ({ where }: any) =>
        // Cópia, como o Prisma devolve: o serviço não pode depender de mexer
        // no objeto do banco.
        clonar(pedidos.find((p) => p.coletaId === where.coletaId && (where.aberto === undefined || p.aberto === where.aberto))),
      ),
      count: jest.fn(async ({ where }: any) =>
        pedidos.filter((p) => p.coletaId === where.coletaId && p.compradorId === where.compradorId).length,
      ),
      create: jest.fn(async ({ data }: any) => {
        if (data.aberto && pedidos.some((p) => p.coletaId === data.coletaId && p.aberto === true)) {
          throw new Prisma.PrismaClientKnownRequestError('duplicado', { code: 'P2002', clientVersion: 'teste' });
        }
        const p = { ...data, id: proximo++, encerradoEm: null, motivoEncerramento: null };
        pedidos.push(p);
        return { ...p };
      }),
      updateMany: jest.fn(async ({ where, data }: any) => {
        const p = pedidos.find((x) => x.id === where.id && x.status === where.status);
        if (!p) return { count: 0 };
        Object.assign(p, data);
        return { count: 1 };
      }),
    },
    pedidoEvento: {
      create: jest.fn(async ({ data }: any) => {
        eventos.push(data);
        return data;
      }),
    },
    pagamento: {
      count: jest.fn(async ({ where }: any) =>
        pagamentos.filter(
          (p) => p.coletaId === where.coletaId && p.compradorId === where.compradorId && where.situacao.in.includes(p.situacao),
        ).length,
      ),
      findFirst: jest.fn(async ({ where }: any) =>
        pagamentos.find((p) => p.coletaId === where.coletaId && p.compradorId === where.compradorId) ?? null,
      ),
      findUnique: jest.fn(async ({ where }: any) => pagamentos.find((p) => p.id === where.id) ?? null),
    },
    disponibilidade: {
      count: jest.fn(async ({ where }: any) =>
        reservas.filter((r) => r.coletaId === where.coletaId && r.reservadoPor === where.reservadoPor).length,
      ),
      findFirst: jest.fn(async ({ where }: any) =>
        reservas.find((r) => r.coletaId === where.coletaId && r.reservadoPor === where.reservadoPor) ?? null,
      ),
    },
    negociacao: {
      findFirst: jest.fn(async ({ where }: any) =>
        negociacoes.find((n) => n.coletaId === where.coletaId && n.status === where.status) ?? null,
      ),
      findUnique: jest.fn(async ({ where }: any) => negociacoes.find((n) => n.id === where.id) ?? null),
    },
    propostaTransporte: { findUnique: jest.fn(async () => null) },
  };

  const coleta = (dados: any) => {
    coletas.set(dados.id, {
      status: 'disponivel',
      compradorId: null,
      geradorId: 2,
      tipoLogistica: null,
      transportadoraId: null,
      agendadaPara: null,
      motivoCancelamento: null,
      atualizadoEm: new Date('2026-10-01T10:00:00Z'),
      ...coletas.get(dados.id),
      ...dados,
    });
  };

  return {
    servico: new PedidosService(prisma),
    prisma,
    coleta,
    pedidos,
    eventos,
    pagamentos,
    reservas,
    negociacoes,
  };
}

describe('PedidosService — o pedido acompanha a compra', () => {
  it('percorre o fluxo inteiro, um evento por etapa, e encerra concluído', async () => {
    const t = montar();
    const passo = async (dados: any, detalhe: string) => {
      t.coleta({ id: 42, ...dados });
      return t.servico.sincronizar(42, detalhe);
    };

    expect(await passo({ status: 'negociando', compradorId: 9 }, 'Comprador aceitou o preço fixo')).toMatchObject({
      criado: true,
    });
    expect(t.pedidos[0]).toMatchObject({
      id: 1,
      coletaId: 42,
      compradorId: 9,
      vendedorId: 2,
      status: 'aguardando_agendamento',
      origem: 'preco_fixo',
      aberto: true,
    });

    t.reservas.push({ coletaId: 42, reservadoPor: 9, reservadoEm: new Date() });
    await passo({ agendadaPara: new Date() }, 'Comprador escolheu data, hora e transporte');
    expect(t.pedidos[0].status).toBe('aguardando_aceite');

    await passo({ status: 'agendada', tipoLogistica: 'terceirizada' }, 'Vendedor respondeu à compra');
    expect(t.pedidos[0].status).toBe('aguardando_pagamento');

    t.pagamentos.push({ id: 7, coletaId: 42, compradorId: 9, situacao: 'em_custodia', criadoEm: new Date() });
    await passo({}, 'Pagamento processado');
    expect(t.pedidos[0].status).toBe('aguardando_transportadora');

    await passo({ transportadoraId: 30 }, 'Transportadora aceitou o frete');
    expect(t.pedidos[0].status).toBe('pronto_para_coleta');

    await passo({ status: 'em_transito' }, 'Situação da coleta alterada');
    expect(t.pedidos[0].status).toBe('em_transporte');

    t.pagamentos[0].situacao = 'liberado';
    const fim = await passo({ status: 'finalizada' }, 'Comprador confirmou o recebimento');
    expect(fim).toMatchObject({ mudou: true, encerrado: true });
    expect(t.pedidos[0]).toMatchObject({ status: 'concluido', aberto: null });
    expect(t.pedidos[0].encerradoEm).toBeInstanceOf(Date);

    expect(t.eventos.map((e) => e.para)).toEqual([
      'aguardando_agendamento',
      'aguardando_aceite',
      'aguardando_pagamento',
      'aguardando_transportadora',
      'pronto_para_coleta',
      'em_transporte',
      'concluido',
    ]);
    expect(t.eventos[6]).toMatchObject({ de: 'em_transporte', detalhe: 'Comprador confirmou o recebimento' });
  });

  it('sincronizar de novo sem mudança não gera evento', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'negociando', compradorId: 9 });
    await t.servico.sincronizar(42);
    const r = await t.servico.sincronizar(42);
    expect(r).toEqual({ criado: false, mudou: false, encerrado: false });
    expect(t.eventos).toHaveLength(1);
  });

  it('compra desfeita: cancela o pedido de quem saiu e abre outro, com número novo, para o próximo comprador', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'negociando', compradorId: 9 });
    await t.servico.sincronizar(42);

    t.coleta({ id: 42, status: 'disponivel', compradorId: null });
    const r = await t.servico.sincronizar(42, 'Comprador desistiu da compra');
    expect(r).toMatchObject({ mudou: true, encerrado: true });
    expect(t.pedidos[0]).toMatchObject({ status: 'cancelado', aberto: null });
    expect(t.pedidos[0].motivoEncerramento).toMatch(/desfeita/);

    t.negociacoes.push({ id: 3, coletaId: 42, status: 'aceita', respondidaEm: new Date() });
    t.coleta({ id: 42, status: 'negociando', compradorId: 11 });
    await t.servico.sincronizar(42, 'Proposta de preço aceita');
    expect(t.pedidos[1]).toMatchObject({ id: 2, compradorId: 11, origem: 'proposta', aberto: true });
  });

  it('o motivo do cancelamento da coleta vai para o pedido', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'agendada', compradorId: 9 });
    await t.servico.sincronizar(42);
    t.coleta({ id: 42, status: 'cancelada', motivoCancelamento: 'Material vendido fora da plataforma' });
    await t.servico.sincronizar(42);
    expect(t.pedidos[0]).toMatchObject({
      status: 'cancelado',
      motivoEncerramento: 'Material vendido fora da plataforma',
    });
  });

  it('compra encontrada já adiantada vira pedido RECONSTITUÍDO, com início pelo primeiro rastro', async () => {
    const t = montar();
    const pagoEm = new Date('2026-10-05T14:00:00Z');
    t.pagamentos.push({ id: 7, coletaId: 42, compradorId: 9, situacao: 'em_custodia', criadoEm: pagoEm });
    t.coleta({ id: 42, status: 'agendada', compradorId: 9, tipoLogistica: 'retirada' });

    await t.servico.sincronizar(42);
    expect(t.pedidos[0]).toMatchObject({ origem: 'reconstituido', status: 'pronto_para_coleta' });
    expect(t.pedidos[0].iniciadoEm).toEqual(pagoEm);
    expect(t.eventos[0].detalhe).toMatch(/reconstituído/);
  });

  it('coleta finalizada sem pedido ganha UM pedido concluído, e só um', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'finalizada', compradorId: 9 });
    await t.servico.sincronizar(42);
    await t.servico.sincronizar(42);
    expect(t.pedidos).toHaveLength(1);
    expect(t.pedidos[0]).toMatchObject({ status: 'concluido', origem: 'reconstituido', aberto: null });
  });

  it('duas requisições ao mesmo tempo não abrem dois pedidos (índice único)', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'negociando', compradorId: 9 });
    await Promise.all([t.servico.sincronizar(42), t.servico.sincronizar(42)]);
    expect(t.pedidos).toHaveLength(1);
  });

  it('chega à coleta pelo pagamento, pela negociação ou pela proposta de frete', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'negociando', compradorId: 9 });
    t.pagamentos.push({ id: 7, coletaId: 42, compradorId: 9, situacao: 'aguardando', criadoEm: new Date() });
    await t.servico.aposRequisicao('pagamento', 7, 'Comprador abriu a cobrança');
    expect(t.pedidos).toHaveLength(1);
    expect(t.eventos[0].detalhe).toBe('Comprador abriu a cobrança');

    await t.servico.aposRequisicao('documento', 5, 'x');
    await t.servico.aposRequisicao(null, null, 'x');
    expect(t.pedidos).toHaveLength(1);
  });

  it('sem a tabela no banco: não lança, desliga e diz o que falta', async () => {
    const t = montar();
    t.coleta({ id: 42, status: 'negociando', compradorId: 9 });
    t.prisma.pedido.findFirst.mockRejectedValueOnce(
      new Prisma.PrismaClientKnownRequestError('tabela', { code: 'P2021', clientVersion: 'teste' }),
    );
    await expect(t.servico.sincronizar(42)).resolves.toEqual({ criado: false, mudou: false, encerrado: false });
    expect(t.servico.estado()).toMatchObject({ ativo: false });
    expect(t.servico.estado().ultimoErro).toMatch(/migration-pedido\.sql/);
    // Desligado, nem tenta.
    t.prisma.pedido.findFirst.mockClear();
    await t.servico.sincronizar(42);
    expect(t.prisma.pedido.findFirst).not.toHaveBeenCalled();
  });

  it('a varredura geral percorre as coletas e conta o que fez', async () => {
    const t = montar();
    t.coleta({ id: 1, status: 'negociando', compradorId: 9 });
    t.coleta({ id: 2, status: 'finalizada', compradorId: 10 });
    const r = await t.servico.sincronizarPendentes();
    expect(r).toMatchObject({ verificadas: 2, criados: 2, encerrados: 1, ativo: true });
  });

  it('a varredura do painel roda no máximo uma vez por intervalo', async () => {
    const t = montar();
    expect(await t.servico.sincronizarPendentesSeVencido(60_000)).not.toBeNull();
    expect(await t.servico.sincronizarPendentesSeVencido(60_000)).toBeNull();
  });
});
