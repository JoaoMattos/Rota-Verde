import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { PagamentosService } from './pagamentos.service';
import { ProvedorSimulado } from './provedores/provedor-simulado';

/**
 * Cobre o que o pagamento promete: o portão do processo (não se cobra antes de
 * ter modalidade), a conta do dinheiro vinda de `calculo-financeiro`, a custódia
 * como estado próprio e a garantia de uma cobrança viva por coleta.
 *
 * Os números conferidos aqui são os mesmos aprovados no fechamento do processo:
 * P = 500,00 e F = 80,00.
 */
describe('PagamentosService', () => {
  let service: PagamentosService;
  let coleta: any;
  let pagamentos: any[];
  let eventos: any[];
  let notificacoes: any[];
  let compras: any;

  const novaColeta = (extra: any = {}) => ({
    id: 1,
    geradorId: 10,
    compradorId: 20,
    transportadoraId: null,
    status: 'agendada',
    ativo: true,
    precoFinal: 500,
    precoFrete: 80,
    tipoLogistica: 'terceirizada',
    ...extra,
  });

  const prisma: any = {
    coleta: {
      findUnique: jest.fn(async () => coleta),
    },
    pagamento: {
      findFirst: jest.fn(async ({ where }: any) => {
        const situacoes = where.situacao?.in ?? (where.situacao ? [where.situacao] : null);
        const achados = pagamentos.filter(
          (p) =>
            p.coletaId === where.coletaId &&
            (!situacoes || situacoes.includes(p.situacao)),
        );
        return achados.length ? achados[achados.length - 1] : null;
      }),
      findMany: jest.fn(async () => []),
      findUnique: jest.fn(async ({ where }: any) =>
        pagamentos.find((p) => p.id === where.id)
          ? { ...pagamentos.find((p) => p.id === where.id), coleta }
          : null,
      ),
      count: jest.fn(async ({ where }: any) =>
        pagamentos.filter((p) => p.coletaId === where.coletaId).length,
      ),
      create: jest.fn(async ({ data }: any) => {
        const linha = { id: pagamentos.length + 1, criadoEm: new Date(), ...data };
        pagamentos.push(linha);
        return linha;
      }),
      update: jest.fn(async ({ where, data }: any) => {
        const linha = pagamentos.find((p) => p.id === where.id);
        Object.assign(linha, data);
        return linha;
      }),
    },
    pagamentoEvento: {
      create: jest.fn(async ({ data }: any) => {
        eventos.push(data);
        return data;
      }),
    },
    notificacao: {
      create: jest.fn(async ({ data }: any) => {
        notificacoes.push(data);
        return data;
      }),
    },
  };

  beforeEach(() => {
    coleta = novaColeta();
    pagamentos = [];
    eventos = [];
    notificacoes = [];
    compras = {
      registrarTransacaoDoPagamento: jest.fn(async () => ({ id: 1 })),
      criarCardTransporte: jest.fn(async () => ({ id: 1 })),
    };
    service = new PagamentosService(prisma, new ProvedorSimulado(), compras);
  });

  it('publica o provedor ativo com a advertência de simulação', () => {
    const d = service.descreverProvedor();

    expect(d.simulado).toBe(true);
    expect(d.aviso).toContain('SIMULAÇÃO');
    expect(d.meios).toEqual(['pix', 'credito', 'debito']);
    expect(d.cartoesTeste.map((c) => c.id)).toEqual([
      'aprovado',
      'recusado_saldo',
      'recusado_fraude',
      'sem_resposta',
    ]);
  });

  it('recusa cobrar antes de o comprador escolher o transporte', async () => {
    coleta = novaColeta({ tipoLogistica: null });

    await expect(service.criar(1, 20, { meio: 'pix' })).rejects.toThrow(
      /transportado/i,
    );
  });

  it('recusa cobrar de quem não é o comprador da coleta', async () => {
    await expect(service.criar(1, 99, { meio: 'pix' })).rejects.toBeInstanceOf(
      ForbiddenException,
    );
  });

  it('não aceita cartão sem um cenário do catálogo', async () => {
    await expect(service.criar(1, 20, { meio: 'credito' })).rejects.toThrow(
      /cartões de teste/i,
    );
  });

  it('gera Pix aguardando, com código inválido de propósito e sem dado de cartão', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    expect(p.situacao).toBe('aguardando');
    expect(p.status).toBe('aguardando');
    expect(p.codigoPix.startsWith('SIMULACAO-')).toBe(true);
    expect(p.cartaoBandeira).toBeNull();
    expect(p.cartaoFinal).toBeNull();
    expect(p.simulado).toBe(true);
    expect(p.aviso).toContain('SIMULAÇÃO');
  });

  it('cobra o total do fechamento — 500,00 + 1% + frete 80,00 = 585,00', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    expect(p.valorMaterial).toBe(500);
    expect(p.valorFrete).toBe(80);
    expect(p.comissaoComprador).toBe(5);
    expect(p.valorTotal).toBe(585);
    expect(p.tipoLogistica).toBe('terceirizada');
  });

  it('na retirada não cobra frete: 500,00 + 1% = 505,00', async () => {
    coleta = novaColeta({ tipoLogistica: 'retirada' });

    const p = await service.criar(1, 20, { meio: 'pix' });

    expect(p.valorFrete).toBeNull();
    expect(p.valorTotal).toBe(505);
  });

  it('cartão aprovado entra em custódia, registra a comissão e abre o transporte', async () => {
    const p = await service.criar(1, 20, {
      meio: 'credito',
      cartaoTeste: 'aprovado',
      parcelas: 3,
    });

    expect(p.situacao).toBe('em_custodia');
    expect(p.cartaoFinal).toBe('4242');
    expect(p.cartaoParcelas).toBe(3);
    expect(compras.registrarTransacaoDoPagamento).toHaveBeenCalledWith({
      coletaId: 1,
      pagamentoId: p.id,
      tipoLogistica: 'terceirizada',
    });
    expect(compras.criarCardTransporte).toHaveBeenCalledWith(1, 20);
    expect(notificacoes.map((n) => n.tipo)).toContain('pagamento_confirmado');
  });

  it('cartão recusado grava o motivo e não entra em custódia', async () => {
    const p = await service.criar(1, 20, {
      meio: 'credito',
      cartaoTeste: 'recusado_saldo',
    });

    expect(p.situacao).toBe('recusado');
    expect(p.motivoRecusa).toMatch(/saldo/i);
    expect(compras.registrarTransacaoDoPagamento).not.toHaveBeenCalled();
    expect(notificacoes.map((n) => n.tipo)).toContain('pagamento_recusado');
  });

  it('cartão sem resposta fica aguardando, sem recusa e sem custódia', async () => {
    const p = await service.criar(1, 20, {
      meio: 'debito',
      cartaoTesteId: 'sem_resposta',
    });

    expect(p.situacao).toBe('aguardando');
    expect(p.motivoRecusa).toBeNull();
  });

  it('recusa uma segunda cobrança enquanto a primeira está viva', async () => {
    await service.criar(1, 20, { meio: 'pix' });

    await expect(service.criar(1, 20, { meio: 'credito', cartaoTeste: 'aprovado' }))
      .rejects.toBeInstanceOf(BadRequestException);
  });

  it('depois de cancelar, o comprador pode abrir outra cobrança e a tentativa avança', async () => {
    const primeiro = await service.criar(1, 20, { meio: 'pix' });
    await service.cancelar(primeiro.id, 20);

    const segundo = await service.criar(1, 20, {
      meio: 'credito',
      cartaoTeste: 'aprovado',
    });

    expect(segundo.tentativa).toBe(2);
    expect(segundo.situacao).toBe('em_custodia');
  });

  it('confirmação do Pix é do comprador, e só vale para Pix', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    await expect(service.confirmarSimulado(p.id, 99)).rejects.toBeInstanceOf(
      ForbiddenException,
    );

    const confirmado = await service.confirmarSimulado(p.id, 20);
    expect(confirmado.situacao).toBe('em_custodia');
    expect(confirmado.pagoEm).toBeInstanceOf(Date);
  });

  it('entrega confirmada solta a custódia, e só o comprador solta', async () => {
    const p = await service.criar(1, 20, {
      meio: 'credito',
      cartaoTeste: 'aprovado',
    });

    await expect(
      service.liberarPorEntregaConfirmada(1, 10),
    ).rejects.toBeInstanceOf(ForbiddenException);

    const liberado = await service.liberarPorEntregaConfirmada(1, 20);
    expect(liberado.situacao).toBe('liberado');
    expect(notificacoes.map((n) => n.tipo)).toContain('pagamento_liberado');
    expect(p.id).toBe(liberado.id);
  });

  it('sem valor em custódia, a entrega não pode ser confirmada', async () => {
    await expect(service.exigirPagamentoEmCustodia(1)).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('registra cada transição na trilha de eventos', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });
    await service.confirmarSimulado(p.id, 20);

    expect(eventos.map((e) => `${e.de ?? ''}>${e.para}`)).toEqual([
      '>aguardando',
      'aguardando>em_custodia',
    ]);
    expect(eventos.every((e) => e.simulado === true)).toBe(true);
  });
});
