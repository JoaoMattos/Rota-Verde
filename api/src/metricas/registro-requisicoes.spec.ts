import { EventEmitter } from 'events';
import { entidadeDaRota, mensagemDeErro } from './rota-entidade';
import {
  EntradaRequisicao,
  RegistroRequisicoesService,
} from './registro-requisicoes.service';
import { criarMiddlewareMetricas } from './metricas.middleware';

describe('entidadeDaRota', () => {
  it.each([
    ['/api/coletas/42/status', 'coleta', 42],
    ['/api/compras/42/responder-compra', 'coleta', 42],
    ['/api/compras/negociacao/9/aceitar', 'negociacao', 9],
    ['/api/pagamentos/42', 'coleta', 42],
    ['/api/pagamentos/7/confirmar-simulado', 'pagamento', 7],
    ['/api/pagamentos/7/cancelar', 'pagamento', 7],
    ['/api/documentos/42/reemitir', 'coleta', 42],
    ['/api/documentos/item/5/pdf', 'documento', 5],
    ['/api/mensagens/42/lida', 'coleta', 42],
    ['/api/mensagens/anexo/11', 'mensagem', 11],
    ['/api/transporte/3/aceitar-fixo', 'proposta_transporte', 3],
    ['/api/users/8/profile', 'usuario', 8],
    ['/api/admin/contas/8/situacao', 'usuario', 8],
    ['/api/admin/pedidos/42', 'coleta', 42],
  ])('%s → %s #%s', (caminho, entidade, id) => {
    expect(entidadeDaRota(caminho)).toEqual({ entidade, entidadeId: id });
  });

  it.each([
    '/api/auth/login',
    '/api/coletas',
    '/api/compras/minhas-propostas',
    '/api/mensagens/conversas',
    '/api/transporte/disponiveis',
    '/api/users/me',
    '/api/admin/torre',
  ])('%s não aponta entidade', (caminho) => {
    expect(entidadeDaRota(caminho)).toEqual({ entidade: null, entidadeId: null });
  });

  it('ignora a query string', () => {
    expect(entidadeDaRota('/api/coletas/5?x=1')).toEqual({
      entidade: 'coleta',
      entidadeId: 5,
    });
  });
});

describe('mensagemDeErro', () => {
  it('lê a mensagem do corpo de erro do Nest, em texto ou objeto', () => {
    expect(mensagemDeErro('{"statusCode":401,"message":"Credenciais inválidas"}')).toBe(
      'Credenciais inválidas',
    );
    expect(mensagemDeErro({ message: ['a deve ser texto', 'b é obrigatório'] })).toBe(
      'a deve ser texto; b é obrigatório',
    );
    expect(mensagemDeErro(Buffer.from('{"message":"x"}'))).toBe('x');
  });

  it('corpo que não é JSON vira texto, cortado em 500', () => {
    expect(mensagemDeErro('Bad Gateway')).toBe('Bad Gateway');
    expect(mensagemDeErro('a'.repeat(900))).toHaveLength(500);
  });

  it('sem corpo, sem mensagem', () => {
    expect(mensagemDeErro(undefined)).toBeNull();
    expect(mensagemDeErro(null)).toBeNull();
  });
});

const ENTRADA: EntradaRequisicao = {
  metodo: 'PATCH',
  rota: '/api/compras/:id/responder-compra',
  caminho: '/api/compras/42/responder-compra',
  status: 200,
  duracaoMs: 35.7,
  usuarioId: 3,
  entidade: 'coleta',
  entidadeId: 42,
  erro: null,
  ip: '177.1.2.3',
  userAgent: 'Chrome',
};

describe('RegistroRequisicoesService', () => {
  const montar = (create: jest.Mock, deleteMany = jest.fn(async () => ({}))) =>
    new RegistroRequisicoesService({
      logRequisicao: { create, deleteMany },
    } as any);

  describe('deveGravar', () => {
    const r = montar(jest.fn());

    it('grava toda chamada que muda algo', () => {
      for (const m of ['POST', 'PUT', 'PATCH', 'DELETE']) {
        expect(r.deveGravar(m, '/api/coletas', 201, 10)).toBe(true);
      }
    });

    it('não grava o envio de posição da transportadora, mas grava o resto de /posicao', () => {
      // Um PUT a cada ~15 s por viagem: uma linha por envio, por 90 dias.
      expect(r.deveGravar('PUT', '/api/posicao/:id', 200, 10)).toBe(false);
      // Parar de compartilhar é escrita como qualquer outra, e um erro (a
      // transportadora errada, a carga fora de trânsito) entra sempre.
      expect(r.deveGravar('DELETE', '/api/posicao/:id', 200, 10)).toBe(true);
      expect(r.deveGravar('GET', '/api/posicao/:id', 403, 10)).toBe(true);
      // Outro PUT qualquer continua entrando.
      expect(r.deveGravar('PUT', '/api/coletas/:id', 200, 10)).toBe(true);
    });

    it('grava GET bem-sucedido rápido, mas a mesma consulta só uma vez a cada 5 min', () => {
      const s = montar(jest.fn());
      const t0 = Date.parse('2026-10-24T20:00:00Z');
      const ana = '3|/api/notificacoes';
      expect(s.deveGravar('GET', '/api/notificacoes', 200, 40, ana, t0)).toBe(true);
      // O polling de 10 em 10 s não entra de novo…
      expect(s.deveGravar('GET', '/api/notificacoes', 200, 40, ana, t0 + 10_000)).toBe(false);
      expect(s.deveGravar('GET', '/api/notificacoes', 200, 40, ana, t0 + 290_000)).toBe(false);
      // …outra pessoa, ou outro endereço, é outra consulta…
      expect(s.deveGravar('GET', '/api/notificacoes', 200, 40, '4|/api/notificacoes', t0 + 10_000)).toBe(true);
      expect(s.deveGravar('GET', '/api/coletas', 200, 40, '3|/api/coletas', t0 + 10_000)).toBe(true);
      // …e passados 5 minutos a mesma entra de novo.
      expect(s.deveGravar('GET', '/api/notificacoes', 200, 40, ana, t0 + 300_000)).toBe(true);
      // Erro na mesma consulta entra sempre.
      expect(s.deveGravar('GET', '/api/notificacoes', 500, 40, ana, t0 + 301_000)).toBe(true);
    });

    it('LOG_REQUISICOES_TODAS=false volta à política enxuta', () => {
      const antes = process.env.LOG_REQUISICOES_TODAS;
      process.env.LOG_REQUISICOES_TODAS = 'false';
      try {
        const s = montar(jest.fn());
        expect(s.deveGravar('GET', '/api/notificacoes', 200, 40, '3|x')).toBe(false);
        expect(s.deveGravar('POST', '/api/coletas', 201, 40)).toBe(true);
        expect(s.estado().politica).toContain('LOG_REQUISICOES_TODAS=false');
      } finally {
        if (antes === undefined) delete process.env.LOG_REQUISICOES_TODAS;
        else process.env.LOG_REQUISICOES_TODAS = antes;
      }
    });

    it('não grava a rota que recebe os erros do navegador (tem tabela própria)', () => {
      expect(r.deveGravar('POST', '/api/logs/navegador', 204, 5)).toBe(false);
    });

    it('grava GET com erro e GET lento', () => {
      expect(r.deveGravar('GET', '/api/coletas/:id', 404, 10)).toBe(true);
      expect(r.deveGravar('GET', '/api/coletas', 500, 10)).toBe(true);
      expect(r.deveGravar('GET', '/api/coletas', 200, 2500)).toBe(true);
    });

    it('não grava as consultas do próprio painel nem o preflight', () => {
      expect(r.deveGravar('GET', '/api/admin/torre', 200, 3000)).toBe(false);
      expect(r.deveGravar('OPTIONS', '/api/coletas', 204, 1)).toBe(false);
    });

    it('grava as AÇÕES do painel (suspender conta) e o erro dele', () => {
      expect(r.deveGravar('PATCH', '/api/admin/contas/:id/situacao', 200, 10)).toBe(true);
      expect(r.deveGravar('GET', '/api/admin/pedidos', 500, 10)).toBe(true);
    });
  });

  it('grava os campos e arredonda a duração', async () => {
    const create = jest.fn(async () => ({}));
    await montar(create).registrar(ENTRADA);
    expect(create).toHaveBeenCalledWith({
      data: expect.objectContaining({
        metodo: 'PATCH',
        caminho: '/api/compras/42/responder-compra',
        status: 200,
        duracaoMs: 36,
        usuarioId: 3,
        entidade: 'coleta',
        entidadeId: 42,
        ipAddress: '177.1.2.3',
      }),
    });
  });

  it('sem a tabela: não lança, desliga por 10 minutos e explica o que falta', async () => {
    const create = jest.fn(async () => {
      throw Object.assign(new Error('The table `log_requisicao` does not exist'), {
        code: 'P2021',
      });
    });
    const r = montar(create);

    await expect(r.registrar(ENTRADA)).resolves.toBeUndefined();
    await r.registrar(ENTRADA);

    // A segunda chamada nem tenta: o registro está desligado.
    expect(create).toHaveBeenCalledTimes(1);
    expect(r.estado().ativo).toBe(false);
    expect(r.estado().ultimoErro).toContain('migration-log-requisicao.sql');
  });

  it('limpa o que passou da retenção, no máximo uma vez por hora', async () => {
    const deleteMany = jest.fn(async () => ({}));
    const r = montar(jest.fn(async () => ({})), deleteMany);
    await r.registrar(ENTRADA);
    await r.registrar(ENTRADA);
    expect(deleteMany).toHaveBeenCalledTimes(1);
    const corte = (deleteMany.mock.calls[0] as any)[0].where.criadoEm.lt as Date;
    const dias = (Date.now() - corte.getTime()) / 86_400_000;
    expect(Math.round(dias)).toBe(90);
  });
});

describe('criarMiddlewareMetricas com registro', () => {
  const executar = (opcoes: {
    url: string;
    metodo?: string;
    status?: number;
    user?: any;
    corpo?: unknown;
  }) => {
    const metricas = { registrarRequisicao: jest.fn() } as any;
    const registro = {
      deveGravar: jest.fn(() => true),
      registrar: jest.fn(async () => undefined),
    } as any;
    const middleware = criarMiddlewareMetricas(metricas, registro);
    const res: any = new EventEmitter();
    res.statusCode = opcoes.status ?? 200;
    res.send = jest.fn();
    const req: any = {
      originalUrl: opcoes.url,
      method: opcoes.metodo ?? 'POST',
      headers: { 'user-agent': 'Chrome', 'x-forwarded-for': '177.1.2.3' },
    };
    middleware(req, res, jest.fn());
    // O guard roda depois do middleware e carimba o usuário no mesmo objeto.
    req.user = opcoes.user;
    if (opcoes.corpo !== undefined) res.send(opcoes.corpo);
    res.emit('finish');
    return { registro, metricas };
  };

  it('grava quem fez, a entidade do caminho e de onde veio', () => {
    const { registro } = executar({
      url: '/api/compras/42/responder-compra?x=1',
      metodo: 'PATCH',
      user: { id: 3 },
    });
    expect(registro.registrar).toHaveBeenCalledWith(
      expect.objectContaining({
        metodo: 'PATCH',
        rota: '/api/compras/:id/responder-compra',
        caminho: '/api/compras/42/responder-compra',
        usuarioId: 3,
        entidade: 'coleta',
        entidadeId: 42,
        ip: '177.1.2.3',
        userAgent: 'Chrome',
        erro: null,
      }),
    );
  });

  it('em erro, guarda a mensagem que o cliente recebeu', () => {
    const { registro } = executar({
      url: '/api/auth/login',
      status: 401,
      corpo: '{"statusCode":401,"message":"Credenciais inválidas"}',
    });
    expect(registro.registrar.mock.calls[0][0]).toMatchObject({
      status: 401,
      usuarioId: null,
      erro: 'Credenciais inválidas',
    });
  });

  it('chamada do painel entra no registro, mas não nas medidas', () => {
    const { registro, metricas } = executar({
      url: '/api/admin/contas/8/situacao',
      metodo: 'PATCH',
      user: { id: 1 },
    });
    expect(metricas.registrarRequisicao).not.toHaveBeenCalled();
    expect(registro.registrar).toHaveBeenCalled();
  });
});
