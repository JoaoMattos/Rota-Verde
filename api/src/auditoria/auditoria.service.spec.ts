import {
  AuditoriaService,
  mascararEmail,
  origemDaRequisicao,
  sanitizarParaAuditoria,
} from './auditoria.service';

describe('sanitizarParaAuditoria', () => {
  it('oculta senha, token e segredos em qualquer profundidade', () => {
    const limpo: any = sanitizarParaAuditoria({
      nome: 'Ana',
      senhaHash: '$2b$10$abc',
      aninhado: { accessToken: 'xyz', cartaoNumero: '4111', ok: 1 },
      lista: [{ password: 'x' }],
    });

    expect(limpo.nome).toBe('Ana');
    expect(limpo.senhaHash).toBe('[oculto]');
    expect(limpo.aninhado.accessToken).toBe('[oculto]');
    expect(limpo.aninhado.cartaoNumero).toBe('[oculto]');
    expect(limpo.aninhado.ok).toBe(1);
    expect(limpo.lista[0].password).toBe('[oculto]');
  });

  it('converte Date, Decimal e bigint para algo que o JSON guarda', () => {
    const decimal = { toJSON: () => '11.80' };
    const limpo: any = sanitizarParaAuditoria({
      quando: new Date('2026-10-15T12:00:00.000Z'),
      valor: decimal,
      grande: BigInt(7),
    });

    expect(limpo.quando).toBe('2026-10-15T12:00:00.000Z');
    expect(limpo.valor).toBe('11.80');
    expect(limpo.grande).toBe(7);
  });

  it('não entra em laço com estrutura muito funda', () => {
    let fundo: any = { fim: true };
    for (let i = 0; i < 20; i++) fundo = { dentro: fundo };
    expect(() => sanitizarParaAuditoria(fundo)).not.toThrow();
  });

  it('preserva nulo e indefinido', () => {
    expect(sanitizarParaAuditoria(null)).toBeNull();
    expect(sanitizarParaAuditoria(undefined)).toBeUndefined();
  });
});

describe('mascararEmail', () => {
  it('guarda a primeira letra e o domínio', () => {
    expect(mascararEmail('tiago.barros@gmail.com')).toBe('t***@gmail.com');
  });

  it('entrada sem forma de e-mail não vaza nada', () => {
    expect(mascararEmail('')).toBe('***');
    expect(mascararEmail(undefined)).toBe('***');
    expect(mascararEmail('semarroba')).toBe('***');
    expect(mascararEmail('@dominio.com')).toBe('***');
  });
});

describe('origemDaRequisicao', () => {
  it('usa o req.ip que o Express resolveu, e não o X-Forwarded-For que o cliente escreve', () => {
    // Atrás da Render, com `trust proxy` = 1, o `req.ip` já é o endereço que
    // o proxy viu. O começo do cabeçalho é do cliente: lido, deixava um
    // script inventar um IP por tentativa e fugir do limite de login.
    const o = origemDaRequisicao({
      headers: {
        'x-forwarded-for': '6.6.6.6, 177.1.2.3',
        'user-agent': 'Chrome',
      },
      ip: '177.1.2.3',
    });
    expect(o).toEqual({ ip: '177.1.2.3', userAgent: 'Chrome' });
  });

  it('só o cabeçalho, sem req.ip, não vira IP', () => {
    expect(
      origemDaRequisicao({ headers: { 'x-forwarded-for': '6.6.6.6' } }).ip,
    ).toBeNull();
  });

  it('cai no ip da conexão quando não há proxy', () => {
    expect(origemDaRequisicao({ headers: {}, ip: '::1' }).ip).toBe('::1');
    expect(
      origemDaRequisicao({
        headers: {},
        socket: { remoteAddress: '127.0.0.1' },
      }).ip,
    ).toBe('127.0.0.1');
  });

  it('corta valores acima do tamanho das colunas', () => {
    const o = origemDaRequisicao({
      headers: { 'user-agent': 'u'.repeat(900) },
      ip: 'x'.repeat(100),
    });
    expect(o.ip).toHaveLength(45);
    expect(o.userAgent).toHaveLength(500);
  });

  it('sem nada, devolve nulos', () => {
    expect(origemDaRequisicao({})).toEqual({ ip: null, userAgent: null });
  });
});

describe('AuditoriaService.registrar', () => {
  it('grava os campos da trilha e sanitiza o conteúdo', async () => {
    const create = jest.fn(async () => ({}));
    const servico = new AuditoriaService({ logAuditoria: { create } } as any);

    await servico.registrar({
      usuarioId: 5,
      acao: 'atualizar',
      entidade: 'usuario',
      entidadeId: 9,
      dadosAntes: { ativo: true },
      dadosDepois: { ativo: false, senhaHash: 'x' },
      ip: '1.2.3.4',
      userAgent: 'UA',
    });

    expect(create).toHaveBeenCalledWith({
      data: {
        usuarioId: 5,
        acao: 'atualizar',
        entidade: 'usuario',
        entidadeId: 9,
        dadosAntes: { ativo: true },
        dadosDepois: { ativo: false, senhaHash: '[oculto]' },
        ipAddress: '1.2.3.4',
        userAgent: 'UA',
      },
    });
  });

  it('NUNCA lança: banco fora do ar não pode impedir o login', async () => {
    const servico = new AuditoriaService({
      logAuditoria: {
        create: jest.fn(async () => {
          throw new Error('banco caiu');
        }),
      },
    } as any);

    await expect(
      servico.registrar({ acao: 'login', entidade: 'usuario' }),
    ).resolves.toBeUndefined();
  });

  it('campos opcionais ausentes viram nulo, e dados ausentes não são enviados', async () => {
    const create = jest.fn(async () => ({}));
    await new AuditoriaService({ logAuditoria: { create } } as any).registrar({
      acao: 'login',
      entidade: 'usuario',
    });

    const [{ data }] = create.mock.calls[0] as any;
    expect(data.usuarioId).toBeNull();
    expect(data.entidadeId).toBeNull();
    expect(data.ipAddress).toBeNull();
    expect(data.dadosAntes).toBeUndefined();
    expect(data.dadosDepois).toBeUndefined();
  });
});
