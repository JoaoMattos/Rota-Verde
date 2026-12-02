import {
  MAXIMO_POR_ENVIO,
  MAXIMO_POR_MINUTO,
  RegistroNavegadorService,
} from './registro-navegador.service';
import { LogsNavegadorController } from '../logs-navegador/logs-navegador.controller';

const AGORA = new Date('2026-10-24T20:40:00.000Z');
const ORIGEM = { usuarioId: 3, ip: '177.1.2.3', userAgent: 'Chrome' };

/** O erro da gravação de 24/10/2026: CEP inexistente no cadastro de resíduo. */
const TELA_QUEBRADA = {
  tipo: 'tela',
  mensagem: "Cannot read properties of null (reading 'toFixed')",
  detalhe: 'TypeError: …\n    at SeletorDeLocal',
  tela: 'cadastrar',
  pagina: '/',
  versao: '20261024b',
  ocorridoEm: '2026-10-24T20:39:58.000Z',
};

const montar = (createMany = jest.fn(async () => ({ count: 1 })), deleteMany = jest.fn(async () => ({}))) =>
  new RegistroNavegadorService({ logNavegador: { createMany, deleteMany } } as any);

describe('RegistroNavegadorService.normalizar', () => {
  const r = montar();

  it('aceita o evento e mantém a hora do aparelho quando plausível', () => {
    const e = r.normalizar(TELA_QUEBRADA, AGORA);
    expect(e).toMatchObject({
      tipo: 'tela',
      mensagem: "Cannot read properties of null (reading 'toFixed')",
      tela: 'cadastrar',
      versao: '20261024b',
      ocorrencias: 1,
    });
    expect(e?.ocorridoEm.toISOString()).toBe('2026-10-24T20:39:58.000Z');
  });

  it('descarta tipo desconhecido, mensagem vazia e o que não é objeto', () => {
    expect(r.normalizar({ ...TELA_QUEBRADA, tipo: 'qualquer' }, AGORA)).toBeNull();
    expect(r.normalizar({ ...TELA_QUEBRADA, tipo: '__proto__' }, AGORA)).toBeNull();
    expect(r.normalizar({ ...TELA_QUEBRADA, mensagem: '   ' }, AGORA)).toBeNull();
    expect(r.normalizar('texto', AGORA)).toBeNull();
    expect(r.normalizar(null, AGORA)).toBeNull();
  });

  it('corta textos, tira a query string do endereço e normaliza o método', () => {
    const e = r.normalizar(
      {
        tipo: 'servico_externo',
        mensagem: 'x'.repeat(900),
        detalhe: 'y'.repeat(9000),
        url: 'https://cep.awesomeapi.com.br/json/30642249?token=SEGREDO#a',
        metodo: 'get',
        status: 404,
      },
      AGORA,
    );
    expect(e?.mensagem).toHaveLength(500);
    expect(e?.detalhe).toHaveLength(4000);
    expect(e?.url).toBe('https://cep.awesomeapi.com.br/json/30642249');
    expect(e?.metodo).toBe('GET');
    expect(e?.status).toBe(404);
  });

  it('relógio absurdo do aparelho vira a hora do servidor; número torto vira nulo', () => {
    for (const ocorridoEm of ['2030-01-01T00:00:00Z', '2026-01-01T00:00:00Z', 'ontem', 42]) {
      expect(r.normalizar({ ...TELA_QUEBRADA, ocorridoEm }, AGORA)?.ocorridoEm).toEqual(AGORA);
    }
    const e = r.normalizar({ ...TELA_QUEBRADA, status: 'abc', ocorrencias: -5 }, AGORA);
    expect(e?.status).toBeNull();
    expect(e?.ocorrencias).toBe(1);
  });
});

describe('RegistroNavegadorService.receber', () => {
  it('grava com quem estava logado, IP e navegador', async () => {
    const createMany = jest.fn(async () => ({ count: 1 }));
    const gravados = await montar(createMany).receber({ eventos: [TELA_QUEBRADA] }, ORIGEM);
    expect(gravados).toBe(1);
    expect(createMany).toHaveBeenCalledWith({
      data: [
        expect.objectContaining({
          tipo: 'tela',
          usuarioId: 3,
          ipAddress: '177.1.2.3',
          userAgent: 'Chrome',
        }),
      ],
    });
  });

  it('corpo sem lista não grava nada e não lança', async () => {
    const createMany = jest.fn();
    const r = montar(createMany);
    for (const corpo of [undefined, null, {}, { eventos: 'x' }, { eventos: [] }]) {
      await expect(r.receber(corpo, ORIGEM)).resolves.toBe(0);
    }
    expect(createMany).not.toHaveBeenCalled();
  });

  it(`aceita no máximo ${MAXIMO_POR_ENVIO} por envio e ${MAXIMO_POR_MINUTO} por IP por minuto`, async () => {
    const createMany = jest.fn(async () => ({ count: 1 }));
    const r = montar(createMany);
    const muitos = { eventos: Array.from({ length: 50 }, () => TELA_QUEBRADA) };

    expect(await r.receber(muitos, ORIGEM)).toBe(MAXIMO_POR_ENVIO);
    expect(await r.receber(muitos, ORIGEM)).toBe(MAXIMO_POR_ENVIO);
    expect(await r.receber(muitos, ORIGEM)).toBe(MAXIMO_POR_ENVIO);
    // Cota de 60 esgotada para este IP; outro IP segue livre.
    expect(await r.receber(muitos, ORIGEM)).toBe(0);
    expect(await r.receber(muitos, { ...ORIGEM, ip: '200.1.1.1' })).toBe(MAXIMO_POR_ENVIO);
    expect(r.estado().descartadosDesdeInicio).toBeGreaterThan(0);
  });

  it('a cota zera depois de um minuto', () => {
    const r = montar();
    const t0 = AGORA.getTime();
    expect(r.reservarCota('1.1.1.1', 60, t0)).toBe(60);
    expect(r.reservarCota('1.1.1.1', 1, t0 + 59_000)).toBe(0);
    expect(r.reservarCota('1.1.1.1', 5, t0 + 60_000)).toBe(5);
  });

  it('sem a tabela: não lança, desliga por 10 minutos e explica o que falta', async () => {
    const createMany = jest.fn(async () => {
      throw Object.assign(new Error('The table `log_navegador` does not exist'), { code: 'P2021' });
    });
    const r = montar(createMany);
    await expect(r.receber({ eventos: [TELA_QUEBRADA] }, ORIGEM)).resolves.toBe(0);
    await r.receber({ eventos: [TELA_QUEBRADA] }, ORIGEM);
    expect(createMany).toHaveBeenCalledTimes(1);
    expect(r.estado().ativo).toBe(false);
    expect(r.estado().ultimoErro).toContain('migration-log-navegador.sql');
  });

  it('limpa o que passou da retenção, no máximo uma vez por hora', async () => {
    const deleteMany = jest.fn(async () => ({}));
    const r = montar(jest.fn(async () => ({ count: 1 })), deleteMany);
    await r.receber({ eventos: [TELA_QUEBRADA] }, ORIGEM);
    await r.receber({ eventos: [TELA_QUEBRADA] }, ORIGEM);
    expect(deleteMany).toHaveBeenCalledTimes(1);
  });
});

describe('LogsNavegadorController', () => {
  const montarControlador = (verify: jest.Mock) => {
    const registro = { receber: jest.fn(async () => 1) };
    const c = new LogsNavegadorController(registro as any, { verify } as any);
    return { c, registro };
  };
  // `ip` é o que o Express resolveu atrás do proxy; o cabeçalho inventado
  // está aqui para provar que ninguém o lê.
  const req = (authorization?: string): any => ({
    ip: '177.1.2.3',
    headers: { 'user-agent': 'Chrome', 'x-forwarded-for': '6.6.6.6', ...(authorization ? { authorization } : {}) },
  });

  it('sem login, grava sem usuário', async () => {
    const { c, registro } = montarControlador(jest.fn());
    await c.receber({ eventos: [] }, req());
    expect(registro.receber).toHaveBeenCalledWith({ eventos: [] }, { usuarioId: null, ip: '177.1.2.3', userAgent: 'Chrome' });
  });

  it('token válido diz quem estava logado', async () => {
    const { c, registro } = montarControlador(jest.fn(() => ({ sub: 7 })));
    await c.receber({}, req('Bearer abc'));
    expect((registro.receber.mock.calls[0] as any)[1].usuarioId).toBe(7);
  });

  it('token vencido ou falso não recusa nada: só fica sem usuário', async () => {
    const { c, registro } = montarControlador(
      jest.fn(() => {
        throw new Error('jwt expired');
      }),
    );
    await expect(c.receber({}, req('Bearer vencido'))).resolves.toBeUndefined();
    expect((registro.receber.mock.calls[0] as any)[1].usuarioId).toBeNull();
  });
});
