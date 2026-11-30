import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { PagamentosService } from './pagamentos.service';
import { ProvedorSimulado } from './provedores/provedor-simulado';
import { NotificacoesService } from '../notificacoes/notificacoes.service';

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
  let documentos: any;
  // Dublê do registro de eventos na conversa. É reconstruído a cada teste,
  // como os de compras e documentos, para que a contagem de chamadas de um
  // teste não vaze para o seguinte.
  let mensagensSistema: any;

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
      count: jest.fn(async ({ where }: any) => {
        const situacoes =
          where.situacao?.in ?? (where.situacao ? [where.situacao] : null);
        return pagamentos.filter(
          (p) =>
            p.coletaId === where.coletaId &&
            (!situacoes || situacoes.includes(p.situacao)),
        ).length;
      }),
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
    // Lido por NotificacoesService.criarSeQuiser antes de gravar.
    // `preferencias: null` = conta que nunca abriu Configurações = tudo
    // ligado, que é o que estes testes assumem.
    usuario: {
      findUnique: jest.fn(async () => ({ preferencias: null })),
    },
    // O dublê roda o corpo da transação contra ele mesmo. Não simula
    // isolamento — quem garante a exclusividade de verdade é o índice
    // `uk_pagamento_vivo`, e o que se testa aqui é o tratamento do P2002 que
    // ele devolve.
    $transaction: jest.fn(async (fn: any) => fn(prisma)),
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
    // O dublê de documentos é reconstruído a cada teste, como o de compras:
    // os testes que o fazem estourar não podem vazar para os seguintes.
    documentos = {
      emitirPorPagamento: jest.fn(async () => undefined),
    };
    mensagensSistema = {
      registrar: jest.fn(async () => undefined),
    };
    // O serviço de notificação entra REAL, rodando contra o mesmo dublê de
    // Prisma, e não como mais um `jest.fn`. A partir da issue #31 é ele quem
    // decide se a notificação é gravada, consultando a preferência do
    // usuário; um dublê aqui provaria só que o pagamento pediu a criação, e
    // os testes deste arquivo afirmam que a notificação EXISTE.
    service = new PagamentosService(
      prisma,
      new ProvedorSimulado(),
      compras,
      documentos,
      mensagensSistema,
      new NotificacoesService(prisma as any),
    );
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

  // "Quem faz o transporte?" (30/11/2026). A regra do dinheiro é a de sempre;
  // o que este teste trava é a outra metade da decisão do autor: só a
  // transportadora abre solicitação para terceiros. No modo do vendedor o
  // frete entra no total, mas card de frete não nasce.
  it.each([
    ['retirada', 505, false], // comprador com transporte próprio
    ['entrega_gerador', 585, false], // o vendedor entrega
    ['terceirizada', 585, true], // transportadora (terceiro, ou comprador sem transporte)
  ])('modalidade %s: total %d, solicitação a transportadora = %s', async (tipo, total, abreCard) => {
    coleta = novaColeta({ tipoLogistica: tipo });

    const p = await service.criar(1, 20, { meio: 'credito', cartaoTeste: 'aprovado' });

    expect(p.situacao).toBe('em_custodia');
    expect(p.valorTotal).toBe(total);
    if (abreCard) expect(compras.criarCardTransporte).toHaveBeenCalledWith(1, 20);
    else expect(compras.criarCardTransporte).not.toHaveBeenCalled();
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
      cartaoTeste: 'sem_resposta',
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

  // ============================================================
  // FRETE DA TERCEIRIZADA
  // ============================================================

  it('recusa cobrar terceirizada sem frete: a transportadora não viaja de graça', async () => {
    coleta = novaColeta({ precoFrete: null });

    await expect(service.criar(1, 20, { meio: 'pix' })).rejects.toThrow(
      /frete/i,
    );
    expect(pagamentos).toHaveLength(0);
  });

  it('frete zero na terceirizada é tratado como frete nenhum', async () => {
    coleta = novaColeta({ precoFrete: 0 });

    await expect(service.criar(1, 20, { meio: 'pix' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('retirada sem frete continua podendo ser cobrada', async () => {
    coleta = novaColeta({ tipoLogistica: 'retirada', precoFrete: null });

    const p = await service.criar(1, 20, { meio: 'pix' });

    expect(p.valorTotal).toBe(505);
    expect(p.valorFrete).toBeNull();
  });

  // ============================================================
  // UMA COBRANÇA VIVA POR COLETA
  // ============================================================

  it('a colisão do índice do banco vira recusa, e não erro 500', async () => {
    // A consulta prévia pode perder a corrida das duas abas; o índice
    // `uk_pagamento_vivo` não perde. É assim que o Prisma entrega a violação.
    prisma.pagamento.create.mockImplementationOnce(async () => {
      const erro: any = new Error(
        'Unique constraint failed on the constraint: `uk_pagamento_vivo`',
      );
      erro.code = 'P2002';
      erro.meta = { target: ['coleta_viva'] };
      throw erro;
    });

    await expect(service.criar(1, 20, { meio: 'pix' })).rejects.toThrow(
      /cobrança em aberto/i,
    );
  });

  it('a gravação da cobrança passa por transação', async () => {
    await service.criar(1, 20, { meio: 'pix' });

    expect(prisma.$transaction).toHaveBeenCalled();
  });

  // ============================================================
  // A COMPRA QUE ATRAVESSOU O DEPLOY EM TRÂNSITO
  // ============================================================

  it('a compra que já estava em trânsito ainda consegue ser paga', async () => {
    coleta = novaColeta({ status: 'em_transito' });

    const p = await service.criar(1, 20, {
      meio: 'credito',
      cartaoTeste: 'aprovado',
    });

    expect(p.situacao).toBe('em_custodia');
    expect(p.valorTotal).toBe(585);
  });

  it('em trânsito e já paga não abre cobrança nova', async () => {
    coleta = novaColeta({ status: 'em_transito' });
    await service.criar(1, 20, { meio: 'credito', cartaoTeste: 'aprovado' });

    await expect(service.criar(1, 20, { meio: 'pix' })).rejects.toThrow(
      /a caminho/i,
    );
  });

  it('status fora da fase de pagamento continua recusado', async () => {
    coleta = novaColeta({ status: 'disponivel' });

    await expect(service.criar(1, 20, { meio: 'pix' })).rejects.toThrow(
      /fase de pagamento/i,
    );
  });

  // ============================================================
  // A ROTA DE CONFIRMAÇÃO SÓ EXISTE NA SIMULAÇÃO
  // ============================================================

  it('a confirmação do Pix deixa de existir quando o provedor não é simulado', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    const provedorReal = new ProvedorSimulado();
    // No dia do provedor real este campo vem false — e a rota que aprova
    // pagamento a pedido do cliente precisa sumir junto, senão ela forjaria
    // um pagamento de verdade.
    (provedorReal as any).simulado = false;

    const comProvedorReal = new PagamentosService(
      prisma,
      provedorReal,
      compras,
      documentos,
      mensagensSistema,
      new NotificacoesService(prisma as any),
    );

    await expect(
      comProvedorReal.confirmarSimulado(p.id, 20),
    ).rejects.toBeInstanceOf(NotFoundException);

    expect(pagamentos[0].situacao).toBe('aguardando');
    expect(compras.registrarTransacaoDoPagamento).not.toHaveBeenCalled();
  });

  // ============================================================
  // A CONFIRMAÇÃO RECONFERE A COMPRA
  // ============================================================

  it('não aprova Pix de compra que voltou ao mercado no meio do caminho', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    // É o que a expiração da compra faz: devolve a coleta e solta o comprador.
    coleta = novaColeta({
      status: 'disponivel',
      compradorId: null,
      tipoLogistica: null,
    });

    await expect(service.confirmarSimulado(p.id, 20)).rejects.toBeInstanceOf(
      BadRequestException,
    );

    expect(pagamentos[0].situacao).toBe('aguardando');
    expect(compras.registrarTransacaoDoPagamento).not.toHaveBeenCalled();
  });

  it('a contrapartida vem antes da aprovação: se ela falha, nada é aprovado', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    compras.registrarTransacaoDoPagamento.mockRejectedValueOnce(
      new Error('comissão não pôde ser registrada'),
    );

    await expect(service.confirmarSimulado(p.id, 20)).rejects.toThrow(
      /comissão/i,
    );

    // Segue aguardando: o comprador confirma de novo e ninguém ficou com valor
    // retido sem transação do outro lado.
    expect(pagamentos[0].situacao).toBe('aguardando');
    expect(notificacoes.map((n) => n.tipo)).not.toContain(
      'pagamento_confirmado',
    );
  });

  // ============================================================
  // O ENGATE DA EMISSÃO DOCUMENTAL
  // ============================================================
  //
  // A regra aqui é o AVESSO da de cima, e é por isso que estes testes existem
  // logo em seguida: a contrapartida financeira DEVE derrubar o pagamento
  // quando falha; a emissão dos documentos NÃO PODE, nunca.

  it('o Pix confirmado manda emitir os documentos, com o pagamento da vez', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    await service.confirmarSimulado(p.id, 20);

    expect(documentos.emitirPorPagamento).toHaveBeenCalledTimes(1);
    expect(documentos.emitirPorPagamento.mock.calls[0][0]).toMatchObject({
      id: p.id,
      coletaId: 1,
      compradorId: 20,
      vendedorId: 10,
      // A modalidade congelada na cobrança, que é a que decide se há frete no
      // documento e quem é o transportador do manifesto.
      tipoLogistica: 'terceirizada',
    });
  });

  it('o cartão aprovado na hora também manda emitir: são dois caminhos, um engate', async () => {
    // Este é o caminho que se perderia se a emissão estivesse pendurada em
    // `confirmarSimulado` em vez de na contrapartida. O sintoma seria "a
    // compra paga no cartão não tem nota", e demoraria a aparecer.
    await service.criar(1, 20, { meio: 'credito', cartaoTeste: 'aprovado' });

    expect(documentos.emitirPorPagamento).toHaveBeenCalledTimes(1);
  });

  it('cobrança que não entrou em custódia não emite documento nenhum', async () => {
    await service.criar(1, 20, { meio: 'pix' });

    // Pix aberto e não compensado: não há venda documentável ainda.
    expect(documentos.emitirPorPagamento).not.toHaveBeenCalled();
  });

  it('emissão que estoura NÃO derruba o pagamento do comprador', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    // O `DocumentosService` promete não lançar. Aqui a promessa é quebrada de
    // propósito, porque é exatamente disso que o try/catch da contrapartida
    // protege: órgão fora do ar não pode estornar quem pagou.
    documentos.emitirPorPagamento.mockRejectedValueOnce(
      new Error('SEFAZ fora do ar'),
    );

    const atualizado = await service.confirmarSimulado(p.id, 20);

    expect(atualizado.situacao).toBe('em_custodia');
    expect(pagamentos[0].situacao).toBe('em_custodia');
    expect(notificacoes.map((n) => n.tipo)).toContain('pagamento_confirmado');
  });

  it('a emissão é a última da contrapartida: comissão e transporte vêm antes', async () => {
    const ordem: string[] = [];

    compras.registrarTransacaoDoPagamento.mockImplementationOnce(async () => {
      ordem.push('comissao');
      return { id: 1 };
    });
    compras.criarCardTransporte.mockImplementationOnce(async () => {
      ordem.push('transporte');
      return { id: 1 };
    });
    documentos.emitirPorPagamento.mockImplementationOnce(async () => {
      ordem.push('documentos');
    });

    const p = await service.criar(1, 20, { meio: 'pix' });
    await service.confirmarSimulado(p.id, 20);

    // Se um dia a emissão passar a lançar, o que já foi gravado precisa ser o
    // que não pode faltar do lado do dinheiro.
    expect(ordem).toEqual(['comissao', 'transporte', 'documentos']);
  });

  // ============================================================
  // O MARCO DO PAGAMENTO NA CONVERSA
  // ============================================================

  it('a entrada em custódia escreve o marco na conversa da coleta', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    await service.confirmarSimulado(p.id, 20);

    expect(mensagensSistema.registrar).toHaveBeenCalledTimes(1);
    const [coletaId, evento, texto, atorId] =
      mensagensSistema.registrar.mock.calls[0];
    expect(coletaId).toBe(1);
    expect(evento).toBe('pagamento_confirmado');
    expect(atorId).toBe(20);
    // O texto é lido por gente dentro do chat: tem de dizer o que aconteceu
    // sem jargão e sem nome de método.
    expect(texto).toMatch(/pagamento/i);
    expect(texto).not.toMatch(/custodia|custódia|em_custodia/i);
  });

  it('cobrança que não entrou em custódia não escreve nada na conversa', async () => {
    await service.criar(1, 20, { meio: 'pix' });

    // Pix aberto e não compensado: ninguém pagou ainda, e anunciar pagamento
    // no chat seria mentir para as duas partes.
    expect(mensagensSistema.registrar).not.toHaveBeenCalled();
  });

  /**
   * A ORDEM IMPORTA, E ESTE É O TESTE QUE A PRENDE.
   *
   * O marco do pagamento é registrado ANTES da emissão documental, e não
   * depois, porque a emissão escreve o próprio evento na MESMA conversa e a
   * ordem das linhas do chat é a ordem dos ids. Invertido, o comprador leria
   * "documentos emitidos" acima de "pagamento confirmado" — a história ao
   * contrário.
   *
   * Sem este teste, mover a chamada duas linhas para baixo continuaria
   * compilando, continuaria passando em tudo, e só seria notado por alguém
   * olhando a tela.
   */
  it('o marco do pagamento é registrado antes da emissão dos documentos', async () => {
    const ordem: string[] = [];

    compras.registrarTransacaoDoPagamento.mockImplementationOnce(async () => {
      ordem.push('comissao');
      return { id: 1 };
    });
    compras.criarCardTransporte.mockImplementationOnce(async () => {
      ordem.push('transporte');
      return { id: 1 };
    });
    mensagensSistema.registrar.mockImplementationOnce(async () => {
      ordem.push('chat');
    });
    documentos.emitirPorPagamento.mockImplementationOnce(async () => {
      ordem.push('documentos');
    });

    const p = await service.criar(1, 20, { meio: 'pix' });
    await service.confirmarSimulado(p.id, 20);

    expect(ordem).toEqual(['comissao', 'transporte', 'chat', 'documentos']);
  });

  it('falha ao escrever na conversa NÃO derruba o pagamento do comprador', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    // `registrar` promete não lançar. A promessa é quebrada de propósito: é
    // disso que o try de `registrarNaConversa` protege. Um recado no chat não
    // pode estornar quem pagou.
    mensagensSistema.registrar.mockRejectedValueOnce(
      new Error('banco fora do ar'),
    );

    const atualizado = await service.confirmarSimulado(p.id, 20);

    expect(atualizado.situacao).toBe('em_custodia');
    expect(pagamentos[0].situacao).toBe('em_custodia');
    // E o que vem DEPOIS dela no fluxo continua acontecendo: uma falha do chat
    // não pode engolir a emissão dos documentos junto.
    expect(documentos.emitirPorPagamento).toHaveBeenCalledTimes(1);
  });

  it('o transporte segue a modalidade congelada na cobrança, não a da coleta', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    // A coleta muda de modalidade depois de a cobrança estar aberta. O que o
    // comprador pagou foi frete de transportadora, e é isso que manda.
    coleta.tipoLogistica = 'retirada';

    await service.confirmarSimulado(p.id, 20);

    expect(compras.registrarTransacaoDoPagamento).toHaveBeenCalledWith({
      coletaId: 1,
      pagamentoId: p.id,
      tipoLogistica: 'terceirizada',
    });
    expect(compras.criarCardTransporte).toHaveBeenCalledWith(1, 20);
  });

  // ============================================================
  // O QUE CADA PAPEL ENXERGA
  // ============================================================

  it('o copia-e-cola do Pix é só do comprador', async () => {
    const p = await service.criar(1, 20, { meio: 'pix' });

    const comprador = await service.consultarPorColeta(1, 20);
    expect(comprador?.codigoPix).toBe(p.codigoPix);

    const vendedor = await service.consultarPorColeta(1, 10);
    expect(vendedor?.situacao).toBe('aguardando');
    expect(vendedor?.valorTotal).toBe(585);
    expect(vendedor?.codigoPix).toBeNull();
    expect(vendedor?.pixCopiaECola).toBeNull();
  });

  it('o código de autorização é só do comprador', async () => {
    await service.criar(1, 20, { meio: 'credito', cartaoTeste: 'aprovado' });

    const comprador = await service.consultarPorColeta(1, 20);
    expect(comprador?.autorizacao).toMatch(/^SIM-AUT-/);

    const vendedor = await service.consultarPorColeta(1, 10);
    expect(vendedor?.situacao).toBe('em_custodia');
    expect(vendedor?.valorTotal).toBe(585);
    expect(vendedor?.autorizacao).toBeNull();
  });

  // ============================================================
  // ESTORNO — A CUSTÓDIA TEM VOLTA
  // ============================================================

  it('o estorno devolve o valor que estava em custódia, com trilha e aviso', async () => {
    const p = await service.criar(1, 20, {
      meio: 'credito',
      cartaoTeste: 'aprovado',
    });
    expect(p.situacao).toBe('em_custodia');

    const estornado = await service.estornar(
      1,
      'Vendedor cancelou a venda',
      10,
    );

    expect(estornado?.situacao).toBe('estornado');
    expect(estornado?.encerradoEm).toBeInstanceOf(Date);

    expect(eventos[eventos.length - 1]).toMatchObject({
      de: 'em_custodia',
      para: 'estornado',
      ator: 'sistema',
      atorId: 10,
      detalhe: 'Vendedor cancelou a venda',
    });

    expect(notificacoes[notificacoes.length - 1]).toMatchObject({
      usuarioId: 20,
      tipo: 'pagamento_estornado',
    });
  });

  it('estorno sem valor em custódia não é erro: devolve nulo', async () => {
    expect(await service.estornar(1, 'Compra cancelada')).toBeNull();
  });

  it('cobrança apenas aguardando não é estornada: o caminho dela é o cancelamento', async () => {
    await service.criar(1, 20, { meio: 'pix' });

    expect(await service.estornar(1, 'Compra cancelada')).toBeNull();
    expect(pagamentos[0].situacao).toBe('aguardando');
  });
});
