import { AdminLogsService, filtroDeStatus } from './admin-logs.service';
import { AdminAjustesService } from './admin-ajustes.service';
import { TAXA_COMPRA } from '../comum/calculo-financeiro';

const AGORA = new Date('2026-10-22T12:00:00.000Z');
const registro: any = { estado: () => ({ ativo: true, ultimoErro: null }) };

describe('filtroDeStatus', () => {
  it('classes viram intervalo; código exato vira número', () => {
    expect(filtroDeStatus('4xx')).toEqual({ gte: 400, lt: 500 });
    expect(filtroDeStatus('5XX')).toEqual({ gte: 500, lt: 600 });
    expect(filtroDeStatus('404')).toBe(404);
    expect(filtroDeStatus('erro')).toEqual({ gte: 400 });
    expect(filtroDeStatus('abc')).toBeUndefined();
    expect(filtroDeStatus(undefined)).toBeUndefined();
  });
});

describe('AdminLogsService', () => {
  it('sem filtros, olha as últimas 24 h; método desconhecido é ignorado', () => {
    const s = new AdminLogsService({} as any, registro, registro);
    const where: any = s.montarFiltro({ metodo: 'hack', status: '5xx', rota: '/compras' }, AGORA);
    expect(where.criadoEm.gte.toISOString()).toBe('2026-10-21T12:00:00.000Z');
    expect(where.metodo).toBeUndefined();
    expect(where.status).toEqual({ gte: 500, lt: 600 });
    expect(where.caminho).toEqual({ contains: '/compras' });
  });

  it('lista com o nome de quem chamou (e "removida" quando a conta sumiu)', async () => {
    const prisma: any = {
      logRequisicao: {
        count: jest.fn(async () => 2),
        findMany: jest.fn(async () => [
          { id: 1, criadoEm: AGORA, metodo: 'POST', rota: '/api/coletas', caminho: '/api/coletas', status: 201, duracaoMs: 30, entidade: null, entidadeId: null, erro: null, ipAddress: null, userAgent: null, usuarioId: 3 },
          { id: 2, criadoEm: AGORA, metodo: 'PATCH', rota: '/api/x', caminho: '/api/x', status: 500, duracaoMs: 30, entidade: null, entidadeId: null, erro: 'falhou', ipAddress: null, userAgent: null, usuarioId: 99 },
        ]),
      },
      usuario: { findMany: jest.fn(async () => [{ id: 3, nomeCompleto: 'Ana' }]) },
    };
    const r = await new AdminLogsService(prisma, registro, registro).listar({}, AGORA);
    expect(r.disponivel).toBe(true);
    expect(r.itens[0].usuario).toEqual({ id: 3, nome: 'Ana' });
    expect(r.itens[1].usuario?.nome).toContain('removida');
  });

  it('sem a tabela, responde "indisponível" com o passo que falta, sem 500', async () => {
    const prisma: any = {
      logRequisicao: {
        count: jest.fn(async () => {
          throw new Error('does not exist');
        }),
        findMany: jest.fn(async () => []),
        groupBy: jest.fn(async () => []),
      },
    };
    const s = new AdminLogsService(prisma, registro, registro);
    const lista = await s.listar({}, AGORA);
    expect(lista.disponivel).toBe(false);
    expect(lista.motivo).toContain('migration-log-requisicao.sql');

    prisma.logRequisicao.findMany = jest.fn(async () => {
      throw new Error('does not exist');
    });
    const resumo = await s.resumo(AGORA);
    expect(resumo.disponivel).toBe(false);
    expect(resumo.porHora).toHaveLength(24);
  });
});

describe('AdminLogsService — erros do navegador', () => {
  const linha = (extra: Record<string, unknown>) => ({
    id: 1,
    tipo: 'tela',
    mensagem: "Cannot read properties of null (reading 'toFixed')",
    detalhe: 'TypeError…',
    url: null,
    metodo: null,
    status: null,
    tela: 'cadastrar',
    pagina: '/',
    versao: '20261024b',
    ocorrencias: 1,
    usuarioId: null,
    ipAddress: '177.1.2.3',
    userAgent: 'Chrome',
    ocorridoEm: AGORA,
    criadoEm: AGORA,
    ...extra,
  });

  it('filtra por tipo conhecido, texto na mensagem ou no endereço, tela e conta', () => {
    const s = new AdminLogsService({} as any, registro, registro);
    const where: any = s.montarFiltroNavegador(
      { tipo: 'servico_externo', texto: 'awesomeapi', tela: 'cadastrar', usuarioId: 3 },
      AGORA,
    );
    expect(where.criadoEm.gte.toISOString()).toBe('2026-10-21T12:00:00.000Z');
    expect(where.tipo).toBe('servico_externo');
    expect(where.OR).toEqual([
      { mensagem: { contains: 'awesomeapi' } },
      { url: { contains: 'awesomeapi' } },
    ]);
    expect(where.tela).toEqual({ contains: 'cadastrar' });
    expect(where.usuarioId).toBe(3);
    // Tipo inventado não vira filtro (nem erro).
    expect((s.montarFiltroNavegador({ tipo: 'hack' }, AGORA) as any).tipo).toBeUndefined();
  });

  it('lista com quem estava logado e conta por tipo sem o filtro de tipo', async () => {
    const prisma: any = {
      logNavegador: {
        count: jest.fn(async () => 2),
        findMany: jest.fn(async () => [linha({ usuarioId: 3 }), linha({ id: 2, tipo: 'rede', usuarioId: null })]),
        groupBy: jest.fn(async () => [
          { tipo: 'tela', _count: { _all: 1 }, _sum: { ocorrencias: 4 } },
          { tipo: 'rede', _count: { _all: 1 }, _sum: { ocorrencias: 1 } },
        ]),
      },
      usuario: { findMany: jest.fn(async () => [{ id: 3, nomeCompleto: 'Ana' }]) },
    };
    const r = await new AdminLogsService(prisma, registro, registro).listarNavegador(
      { tipo: 'tela' },
      AGORA,
    );
    expect(r.disponivel).toBe(true);
    expect(r.itens[0].usuario).toEqual({ id: 3, nome: 'Ana' });
    expect(r.itens[1].usuario).toBeNull();
    expect(r.porTipo).toEqual({
      tela: { registros: 1, ocorrencias: 4 },
      rede: { registros: 1, ocorrencias: 1 },
    });
    expect(prisma.logNavegador.findMany.mock.calls[0][0].where.tipo).toBe('tela');
    expect(prisma.logNavegador.groupBy.mock.calls[0][0].where.tipo).toBeUndefined();
  });

  it('sem a tabela, responde "indisponível" com o passo que falta, sem 500', async () => {
    const prisma: any = {
      logNavegador: {
        count: jest.fn(async () => {
          throw new Error('does not exist');
        }),
        findMany: jest.fn(async () => []),
        groupBy: jest.fn(async () => []),
      },
    };
    const r = await new AdminLogsService(prisma, registro, registro).listarNavegador({}, AGORA);
    expect(r.disponivel).toBe(false);
    expect(r.motivo).toContain('migration-log-navegador.sql');
  });
});

describe('AdminAjustesService', () => {
  it('mostra as regras lidas das constantes do sistema e quem é administrador', async () => {
    const prisma: any = {
      usuario: {
        findMany: jest.fn(async () => [
          { id: 1, nomeCompleto: 'João', email: 'j@x', roles: '["admin"]', ativo: true },
          { id: 2, nomeCompleto: 'Ana', email: 'a@x', roles: ['gerador'], ativo: true },
        ]),
      },
    };
    const r = await new AdminAjustesService(prisma, registro).ler();

    expect(r.regrasFinanceiras[0].valor).toBe(`${TAXA_COMPRA * 100}%`);
    expect(r.prazos.map((p) => p.valor)).toEqual(expect.arrayContaining(['48 h', '30 min']));
    expect(r.limites[0].valor).toBe('2 MB');
    expect(r.administradores).toEqual([{ id: 1, nome: 'João', email: 'j@x', ativo: true }]);
    // Desde 24/10/2026 o painel também concede admin (com motivo e travas).
    expect(r.papeisEditaveis).toContain('admin');
  });

  it('diz se o JWT_SECRET existe, sem nunca mostrar o valor', async () => {
    const antes = process.env.JWT_SECRET;
    process.env.JWT_SECRET = 'SEGREDO-NAO-PODE-VAZAR';
    try {
      const prisma: any = { usuario: { findMany: jest.fn(async () => []) } };
      const r = await new AdminAjustesService(prisma, registro).ler();
      expect(r.seguranca[0].ok).toBe(true);
      expect(JSON.stringify(r)).not.toContain('SEGREDO-NAO-PODE-VAZAR');
    } finally {
      if (antes === undefined) delete process.env.JWT_SECRET;
      else process.env.JWT_SECRET = antes;
    }
  });
});
