import {
  ABANDONO_EM_ANDAMENTO_MS,
  IdempotenciaService,
  LIMITE_DA_RESPOSTA,
  VALIDADE_DA_CHAVE_MS,
} from './idempotencia.service';

const AGORA = new Date('2026-10-26T13:00:00.000Z');
const CHAVE = 'a1b2c3d4-e5f6-4789-abcd-0123456789ab';

interface Linha {
  id: number;
  usuarioId: number;
  chave: string;
  metodo: string;
  caminho: string;
  corpoHash: string;
  estado: string;
  status: number | null;
  resposta: string | null;
  criadoEm: Date;
  expiraEm: Date;
}

/**
 * Um banco de mentira com a única regra que importa aqui: a combinação
 * (usuário, chave) é única, e a criação duplicada lança o `P2002` do Prisma.
 */
function banco(opcoes: { semTabela?: boolean } = {}) {
  const linhas: Linha[] = [];
  let proximo = 1;
  const semTabela = () => {
    const e: any = new Error('The table `chave_idempotencia` does not exist');
    e.code = 'P2021';
    return e;
  };
  const prisma = {
    chaveIdempotencia: {
      create: jest.fn(async ({ data }: any) => {
        if (opcoes.semTabela) throw semTabela();
        if (
          linhas.some(
            (l) => l.usuarioId === data.usuarioId && l.chave === data.chave,
          )
        ) {
          const e: any = new Error('Unique constraint failed');
          e.code = 'P2002';
          throw e;
        }
        const l: Linha = {
          id: proximo++,
          status: null,
          resposta: null,
          ...data,
        };
        linhas.push(l);
        return { id: l.id };
      }),
      findUnique: jest.fn(async ({ where }: any) => {
        if (opcoes.semTabela) throw semTabela();
        const { usuarioId, chave } = where.usuarioId_chave;
        return (
          linhas.find((l) => l.usuarioId === usuarioId && l.chave === chave) ??
          null
        );
      }),
      findFirst: jest.fn(async () => {
        if (opcoes.semTabela) throw semTabela();
        return linhas[0] ?? null;
      }),
      update: jest.fn(async ({ where, data }: any) => {
        const l = linhas.find((x) => x.id === where.id);
        if (!l) throw new Error('não existe');
        Object.assign(l, data);
        return l;
      }),
      deleteMany: jest.fn(async ({ where }: any) => {
        const antes = linhas.length;
        for (let i = linhas.length - 1; i >= 0; i--) {
          const l = linhas[i];
          const apaga =
            (where.id !== undefined && l.id === where.id) ||
            (where.expiraEm?.lte !== undefined &&
              l.expiraEm.getTime() <= where.expiraEm.lte.getTime());
          if (apaga) linhas.splice(i, 1);
        }
        return { count: antes - linhas.length };
      }),
    },
  };
  return { prisma, linhas };
}

const montar = (opcoes: { semTabela?: boolean } = {}) => {
  const b = banco(opcoes);
  return { ...b, servico: new IdempotenciaService(b.prisma as any) };
};

const reservar = (
  s: IdempotenciaService,
  sobre: Partial<{
    usuario: number;
    chave: string;
    metodo: string;
    caminho: string;
    corpo: unknown;
    agora: Date;
  }> = {},
) =>
  s.reservar(
    sobre.usuario ?? 7,
    sobre.chave ?? CHAVE,
    sobre.metodo ?? 'POST',
    sobre.caminho ?? '/api/mensagens/12',
    sobre.corpo ?? { texto: 'oi' },
    sobre.agora ?? AGORA,
  );

describe('IdempotenciaService.chaveValida', () => {
  const { servico } = montar();

  it('aceita de 16 a 64 letras, números, hífen e sublinhado', () => {
    expect(servico.chaveValida(CHAVE)).toBe(true);
    expect(servico.chaveValida('a'.repeat(16))).toBe(true);
    expect(servico.chaveValida('A_b-9'.repeat(12) + 'abcd')).toBe(true);
  });

  it('recusa curta, longa, com símbolo e o que não é texto', () => {
    expect(servico.chaveValida('a'.repeat(15))).toBe(false);
    expect(servico.chaveValida('a'.repeat(65))).toBe(false);
    expect(servico.chaveValida('abcdefgh abcdefgh')).toBe(false);
    expect(servico.chaveValida("abcdefgh'; DROP TABLE x;--")).toBe(false);
    expect(servico.chaveValida(undefined)).toBe(false);
    expect(servico.chaveValida(['a'.repeat(20)])).toBe(false);
  });
});

describe('IdempotenciaService.reservar', () => {
  it('a primeira vez é nova e fica "em andamento" por 24 horas', async () => {
    const { servico, linhas } = montar();
    const r = await reservar(servico);

    expect(r).toEqual({ tipo: 'nova', id: 1 });
    expect(linhas[0]).toMatchObject({
      usuarioId: 7,
      chave: CHAVE,
      metodo: 'POST',
      caminho: '/api/mensagens/12',
      estado: 'em_andamento',
    });
    expect(linhas[0].expiraEm.getTime() - AGORA.getTime()).toBe(
      VALIDADE_DA_CHAVE_MS,
    );
  });

  it('repetir enquanto a primeira roda manda esperar', async () => {
    const { servico } = montar();
    await reservar(servico);
    expect(await reservar(servico)).toEqual({ tipo: 'em_andamento' });
  });

  it('repetir depois de concluída devolve a MESMA resposta, sem executar', async () => {
    const { servico } = montar();
    const nova = await reservar(servico);
    if (nova.tipo !== 'nova') throw new Error('esperava nova');
    await servico.concluir(nova.id, 201, { id: 99, texto: 'oi' });

    expect(await reservar(servico)).toEqual({
      tipo: 'repetida',
      status: 201,
      corpo: { id: 99, texto: 'oi' },
    });
  });

  it('a mesma chave de OUTRA pessoa não colide nem lê a resposta dela', async () => {
    const { servico } = montar();
    const a = await reservar(servico, { usuario: 7 });
    if (a.tipo !== 'nova') throw new Error('esperava nova');
    await servico.concluir(a.id, 201, { segredo: 'da pessoa 7' });

    const b = await reservar(servico, { usuario: 8 });
    expect(b.tipo).toBe('nova');
  });

  it('chave reaproveitada com outro corpo, caminho ou método é conflito', async () => {
    const { servico } = montar();
    const nova = await reservar(servico);
    if (nova.tipo !== 'nova') throw new Error('esperava nova');
    await servico.concluir(nova.id, 201, {});

    expect(await reservar(servico, { corpo: { texto: 'outro' } })).toEqual({
      tipo: 'conflito',
    });
    expect(await reservar(servico, { caminho: '/api/mensagens/13' })).toEqual({
      tipo: 'conflito',
    });
    expect(await reservar(servico, { metodo: 'PATCH' })).toEqual({
      tipo: 'conflito',
    });
  });

  it('o mesmo corpo, escrito de novo, é a mesma requisição', async () => {
    const { servico } = montar();
    const nova = await reservar(servico, { corpo: { a: 1, b: [1, 2] } });
    if (nova.tipo !== 'nova') throw new Error('esperava nova');
    await servico.concluir(nova.id, 200, { ok: true });

    const repetida = await reservar(servico, { corpo: { a: 1, b: [1, 2] } });
    expect(repetida.tipo).toBe('repetida');
  });

  it('chave vencida é esquecida e a requisição vale como nova', async () => {
    const { servico } = montar();
    const nova = await reservar(servico);
    if (nova.tipo !== 'nova') throw new Error('esperava nova');
    await servico.concluir(nova.id, 201, { ok: true });

    const depois = new Date(AGORA.getTime() + VALIDADE_DA_CHAVE_MS + 1_000);
    expect((await reservar(servico, { agora: depois })).tipo).toBe('nova');
  });

  it('"em andamento" abandonada (a requisição morreu) é refeita', async () => {
    const { servico } = montar();
    await reservar(servico);

    const cedo = new Date(AGORA.getTime() + ABANDONO_EM_ANDAMENTO_MS - 1_000);
    expect(await reservar(servico, { agora: cedo })).toEqual({
      tipo: 'em_andamento',
    });
    const tarde = new Date(AGORA.getTime() + ABANDONO_EM_ANDAMENTO_MS + 1_000);
    expect((await reservar(servico, { agora: tarde })).tipo).toBe('nova');
  });

  it('duas chamadas ao mesmo tempo: só uma executa', async () => {
    const { servico } = montar();
    const [a, b] = await Promise.all([reservar(servico), reservar(servico)]);
    const tipos = [a.tipo, b.tipo].sort();
    expect(tipos).toEqual(['em_andamento', 'nova']);
  });

  it('sem a tabela, se desliga em silêncio e a requisição segue', async () => {
    const { servico } = montar({ semTabela: true });
    expect(await reservar(servico)).toEqual({ tipo: 'desligada' });
  });
});

describe('IdempotenciaService.liberar', () => {
  it('um erro não é lembrado: a mesma chave pode tentar de novo', async () => {
    const { servico, linhas } = montar();
    const nova = await reservar(servico);
    if (nova.tipo !== 'nova') throw new Error('esperava nova');

    await servico.liberar(nova.id);

    expect(linhas).toHaveLength(0);
    expect((await reservar(servico)).tipo).toBe('nova');
  });
});

describe('IdempotenciaService.concluir', () => {
  it('não lança se o banco falhar: a operação já foi feita', async () => {
    const { servico, prisma } = montar();
    prisma.chaveIdempotencia.update.mockRejectedValueOnce(new Error('caiu'));
    await expect(servico.concluir(1, 201, {})).resolves.toBeUndefined();
  });

  it('resposta grande demais vira um aviso, com o mesmo status', async () => {
    const { servico } = montar();
    const nova = await reservar(servico);
    if (nova.tipo !== 'nova') throw new Error('esperava nova');
    const grande = { foto: 'x'.repeat(LIMITE_DA_RESPOSTA + 1) };
    await servico.concluir(nova.id, 200, grande);

    const repetida = await reservar(servico);
    expect(repetida).toMatchObject({
      tipo: 'repetida',
      status: 200,
      corpo: { repetida: true },
    });
    expect(JSON.stringify((repetida as any).corpo).length).toBeLessThan(500);
  });
});

describe('IdempotenciaService.disponivel', () => {
  it('diz que sim com a tabela e que não sem ela', async () => {
    expect(await montar().servico.disponivel()).toBe(true);
    expect(await montar({ semTabela: true }).servico.disponivel()).toBe(false);
  });

  it('guarda a resposta por um minuto', async () => {
    const { servico, prisma } = montar();
    await servico.disponivel(1_000);
    await servico.disponivel(30_000);
    expect(prisma.chaveIdempotencia.findFirst).toHaveBeenCalledTimes(1);
    await servico.disponivel(62_000);
    expect(prisma.chaveIdempotencia.findFirst).toHaveBeenCalledTimes(2);
  });
});

describe('IdempotenciaService.limparVencidas', () => {
  it('apaga as vencidas, no máximo a cada dez minutos, e nunca lança', async () => {
    const { servico, linhas, prisma } = montar();
    const velha = await reservar(servico, { chave: 'v'.repeat(20) });
    const nova = await reservar(servico, { chave: 'n'.repeat(20) });
    if (velha.tipo !== 'nova' || nova.tipo !== 'nova') throw new Error('x');
    linhas[0].expiraEm = new Date(AGORA.getTime() - 1);
    prisma.chaveIdempotencia.deleteMany.mockClear();

    const dez = new Date(AGORA.getTime() + 11 * 60_000);
    await servico.limparVencidas(dez);
    expect(linhas.map((l) => l.id)).toEqual([2]);

    await servico.limparVencidas(new Date(dez.getTime() + 1_000));
    expect(prisma.chaveIdempotencia.deleteMany).toHaveBeenCalledTimes(1);

    prisma.chaveIdempotencia.deleteMany.mockRejectedValueOnce(new Error('x'));
    await expect(
      servico.limparVencidas(new Date(dez.getTime() + 20 * 60_000)),
    ).resolves.toBeUndefined();
  });
});
