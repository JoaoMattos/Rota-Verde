import { EventEmitter } from 'events';
import {
  CacheDaListaDeAnuncios,
  criarMiddlewareDaLista,
  escritaMexeNaLista,
} from './cache-da-lista';

/**
 * O cache da lista de anúncios: rápido para quem só lê, e NUNCA com dado
 * velho para quem acabou de escrever.
 */
describe('CacheDaListaDeAnuncios', () => {
  let cache: CacheDaListaDeAnuncios;
  let agora: number;

  beforeEach(() => {
    cache = new CacheDaListaDeAnuncios();
    agora = 1_000_000;
    cache.agora = () => agora;
  });

  /** Uma consulta de mentira que conta quantas vezes foi ao "banco". */
  const consulta = (resposta = 'lista') => {
    const fn = jest.fn(async () => resposta);
    return fn;
  };

  it('a segunda leitura igual não vai ao banco', async () => {
    const banco = consulta('A');
    expect(await cache.obter('p1', banco)).toBe('A');
    expect(await cache.obter('p1', banco)).toBe('A');
    expect(banco).toHaveBeenCalledTimes(1);
    expect(cache.estado()).toMatchObject({ respostas: 1, acertos: 1, faltas: 1 });
  });

  it('consultas diferentes são guardadas à parte', async () => {
    const banco = jest.fn(async () => 'x');
    await cache.obter('p1', banco);
    await cache.obter('p2', banco);
    expect(banco).toHaveBeenCalledTimes(2);
  });

  it('passados 20 s, vai ao banco de novo', async () => {
    const banco = consulta();
    await cache.obter('p1', banco);
    agora += CacheDaListaDeAnuncios.VALIDADE_MS - 1;
    await cache.obter('p1', banco);
    expect(banco).toHaveBeenCalledTimes(1);
    agora += 1;
    await cache.obter('p1', banco);
    expect(banco).toHaveBeenCalledTimes(2);
  });

  it('pedidos iguais ao mesmo tempo esperam uma consulta só', async () => {
    let soltar!: (v: string) => void;
    const banco = jest.fn(() => new Promise<string>((r) => (soltar = r)));

    const pedidos = Array.from({ length: 50 }, () => cache.obter('p1', banco));
    soltar('A');

    expect(await Promise.all(pedidos)).toEqual(Array(50).fill('A'));
    expect(banco).toHaveBeenCalledTimes(1);
  });

  it('erro não é guardado: o próximo pedido tenta de novo', async () => {
    const banco = jest
      .fn<Promise<string>, []>()
      .mockRejectedValueOnce(new Error('banco fora'))
      .mockResolvedValueOnce('A');

    await expect(cache.obter('p1', banco)).rejects.toThrow('banco fora');
    expect(await cache.obter('p1', banco)).toBe('A');
    expect(banco).toHaveBeenCalledTimes(2);
  });

  describe('quem acabou de escrever nunca lê a lista velha', () => {
    it('a escrita apaga o que estava guardado', async () => {
      await cache.obter('p1', consulta('antes'));
      const fim = cache.inicioDeEscrita();
      fim();
      expect(await cache.obter('p1', consulta('depois'))).toBe('depois');
    });

    it('durante a escrita, a lista vai direto ao banco e nada é guardado', async () => {
      const fim = cache.inicioDeEscrita();
      const banco = consulta('no meio');
      await cache.obter('p1', banco);
      await cache.obter('p1', banco);
      expect(banco).toHaveBeenCalledTimes(2);
      expect(cache.estado().respostas).toBe(0);

      fim();
      await cache.obter('p1', banco);
      await cache.obter('p1', banco);
      expect(banco).toHaveBeenCalledTimes(3);
    });

    it('a resposta calculada antes da escrita não é guardada depois dela', async () => {
      let soltar!: (v: string) => void;
      const lenta = jest.fn(() => new Promise<string>((r) => (soltar = r)));
      const pedido = cache.obter('p1', lenta);

      // A escrita começa e termina enquanto a consulta de antes ainda corre.
      cache.inicioDeEscrita()();
      soltar('velha');
      expect(await pedido).toBe('velha');

      // Quem pedir agora não recebe a velha.
      expect(await cache.obter('p1', consulta('nova'))).toBe('nova');
    });

    it('pedido que chega depois da escrita não pega carona na consulta de antes', async () => {
      let soltar!: (v: string) => void;
      const lenta = jest.fn(() => new Promise<string>((r) => (soltar = r)));
      const antes = cache.obter('p1', lenta);

      cache.inicioDeEscrita()();
      const depois = cache.obter('p1', consulta('nova'));
      soltar('velha');

      expect(await antes).toBe('velha');
      expect(await depois).toBe('nova');
    });

    it('o fim da escrita chamado duas vezes (finish e close) conta uma vez só', async () => {
      const fim1 = cache.inicioDeEscrita();
      const fim2 = cache.inicioDeEscrita();
      fim1();
      fim1();
      expect(cache.estado().escritasEmAndamento).toBe(1);
      fim2();
      expect(cache.estado().escritasEmAndamento).toBe(0);
    });

    it('invalidar() apaga tudo, para o que muda sem escrita HTTP', async () => {
      await cache.obter('p1', consulta('antes'));
      cache.invalidar();
      expect(await cache.obter('p1', consulta('depois'))).toBe('depois');
    });
  });

  describe('os tetos de memória', () => {
    it('guarda no máximo o número de respostas do teto, saindo a mais antiga', async () => {
      const maximo = CacheDaListaDeAnuncios.MAXIMO_DE_RESPOSTAS;
      for (let i = 0; i <= maximo; i++) await cache.obter(`p${i}`, consulta(`r${i}`));
      expect(cache.estado().respostas).toBe(maximo);

      const banco = consulta('de novo');
      await cache.obter('p0', banco);
      expect(banco).toHaveBeenCalledTimes(1);
      await cache.obter(`p${maximo}`, banco);
      expect(banco).toHaveBeenCalledTimes(1);
    });

    it('respeita o teto de caracteres, e a resposta maior que o teto nem entra', async () => {
      const teto = CacheDaListaDeAnuncios.MAXIMO_DE_CARACTERES;
      const metade = 'x'.repeat(Math.floor(teto / 2) + 1);
      await cache.obter('a', consulta(metade));
      await cache.obter('b', consulta(metade));
      // As duas juntas passam do teto: a primeira saiu.
      expect(cache.estado().respostas).toBe(1);
      expect(cache.estado().caracteres).toBeLessThanOrEqual(teto);

      await cache.obter('c', consulta('x'.repeat(teto + 1)));
      expect(cache.estado().respostas).toBe(1);
    });

    it('a resposta vencida sai quando outra entra', async () => {
      await cache.obter('a', consulta('1'));
      agora += CacheDaListaDeAnuncios.VALIDADE_MS + 1;
      await cache.obter('b', consulta('2'));
      expect(cache.estado().respostas).toBe(1);
    });

    it('guardar de novo a mesma chave troca a resposta sem somar duas vezes', async () => {
      await cache.obter('a', consulta('12345'));
      agora += CacheDaListaDeAnuncios.VALIDADE_MS + 1;
      await cache.obter('a', consulta('123'));
      expect(cache.estado()).toMatchObject({ respostas: 1, caracteres: 3 });
    });
  });
});

describe('escritaMexeNaLista', () => {
  it.each([
    ['POST', '/api/coletas'],
    ['PATCH', '/api/coletas/1/status'],
    ['POST', '/api/compras/1/aceitar'],
    ['PATCH', '/api/compras/negociacao/3/aceitar'],
    ['PATCH', '/api/compras/1/finalizar-entrega'],
    ['POST', '/api/pagamentos/1'],
    ['PATCH', '/api/transporte/2/aceitar-fixo'],
    ['PATCH', '/api/users/me'],
    ['PATCH', '/api/admin/anuncios/4'],
    // Rota que ninguém previu também apaga: é o lado seguro do erro.
    ['DELETE', '/api/alguma-rota-nova/1?x=1'],
  ])('%s %s apaga o cache', (metodo, caminho) => {
    expect(escritaMexeNaLista(metodo, caminho)).toBe(true);
  });

  it.each([
    ['GET', '/api/coletas'],
    ['HEAD', '/api/coletas'],
    ['OPTIONS', '/api/coletas'],
    ['POST', '/api/logs/navegador'],
    ['PATCH', '/api/notificacoes/mark-read'],
    ['POST', '/api/mensagens/1'],
    ['POST', '/api/mensagens/1/lida'],
    ['PATCH', '/api/preferencias'],
    ['POST', '/api/frete/sugestao'],
    ['POST', '/api/auth/login'],
  ])('%s %s não mexe na lista', (metodo, caminho) => {
    expect(escritaMexeNaLista(metodo, caminho)).toBe(false);
  });
});

describe('criarMiddlewareDaLista', () => {
  const resposta = () => new EventEmitter() as any;

  it('marca a escrita do começo ao fim da resposta', () => {
    const cache = new CacheDaListaDeAnuncios();
    const res = resposta();
    const next = jest.fn();

    criarMiddlewareDaLista(cache)(
      { method: 'POST', originalUrl: '/api/compras/1/aceitar' } as any,
      res,
      next,
    );

    expect(next).toHaveBeenCalled();
    expect(cache.estado().escritasEmAndamento).toBe(1);
    res.emit('finish');
    res.emit('close');
    expect(cache.estado().escritasEmAndamento).toBe(0);
  });

  it('conexão derrubada no meio também encerra a escrita', () => {
    const cache = new CacheDaListaDeAnuncios();
    const res = resposta();
    criarMiddlewareDaLista(cache)(
      { method: 'PATCH', url: '/api/coletas/1/status' } as any,
      res,
      jest.fn(),
    );
    res.emit('close');
    expect(cache.estado().escritasEmAndamento).toBe(0);
  });

  it('leitura e escrita que não mexe em anúncio passam direto', () => {
    const cache = new CacheDaListaDeAnuncios();
    for (const req of [
      { method: 'GET', originalUrl: '/api/coletas' },
      { method: 'POST', originalUrl: '/api/mensagens/1' },
    ]) {
      const next = jest.fn();
      criarMiddlewareDaLista(cache)(req as any, resposta(), next);
      expect(next).toHaveBeenCalled();
    }
    expect(cache.estado().escritasEmAndamento).toBe(0);
  });
});
