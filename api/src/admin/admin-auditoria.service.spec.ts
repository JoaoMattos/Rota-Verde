import { ValidationPipe } from '@nestjs/common';
import { AdminAuditoriaService, lerAcoes } from './admin-auditoria.service';
import {
  ConsultarAuditoriaDto,
  ConsultarPeriodoDto,
} from './dto/consultar-admin.dto';

const AGORA = new Date('2026-10-15T12:00:00.000Z');

describe('lerAcoes', () => {
  it('aceita lista separada por vírgula e descarta o que não é ação', () => {
    expect(lerAcoes('login, criar ,inexistente,')).toEqual(['login', 'criar']);
    expect(lerAcoes(undefined)).toEqual([]);
    expect(lerAcoes('')).toEqual([]);
  });
});

describe('AdminAuditoriaService.listar', () => {
  function montar(usuarios: any[] = [], itens: any[] = []) {
    const prisma: any = {
      usuario: { findMany: jest.fn(async () => usuarios) },
      logAuditoria: {
        count: jest.fn(async () => 123),
        findMany: jest.fn(async () => itens),
        groupBy: jest.fn(async () => []),
      },
    };
    return { prisma, servico: new AdminAuditoriaService(prisma) };
  }

  const filtroEnviado = (prisma: any) =>
    prisma.logAuditoria.count.mock.calls[0][0].where.AND;

  it('sem filtros, olha as últimas 24 horas', async () => {
    const { prisma, servico } = montar();
    await servico.listar({}, AGORA);

    const [periodo] = filtroEnviado(prisma);
    expect(periodo.criadoEm.gte.toISOString()).toBe('2026-10-14T12:00:00.000Z');
    expect(periodo.criadoEm.lte).toEqual(AGORA);
  });

  it('traduz cada filtro para a consulta', async () => {
    const { prisma, servico } = montar();
    await servico.listar(
      {
        acoes: 'login,exportar',
        entidade: 'usuario',
        ip: '177.',
        ator: 'tiago',
        apenasFalhas: true,
      },
      AGORA,
    );

    const e = filtroEnviado(prisma);
    expect(e).toContainEqual({ acao: { in: ['login', 'exportar'] } });
    expect(e).toContainEqual({ entidade: 'usuario' });
    expect(e).toContainEqual({ ipAddress: { contains: '177.' } });
    expect(e).toContainEqual({
      usuario: {
        OR: [
          { nomeCompleto: { contains: 'tiago' } },
          { email: { contains: 'tiago' } },
        ],
      },
    });
    expect(e).toContainEqual({
      dadosDepois: { path: '$.resultado', equals: 'falha' },
    });
  });

  it('"só administrador" usa os ids de quem tem o papel, nos dois formatos de roles', async () => {
    const { prisma, servico } = montar([
      { id: 1, roles: '["admin"]' },
      { id: 2, roles: ['gerador', 'admin'] },
      { id: 3, roles: '["gerador"]' },
      { id: 4, roles: '["administrador"]' },
    ]);
    await servico.listar({ apenasAdmin: true }, AGORA);

    expect(filtroEnviado(prisma)).toContainEqual({ usuarioId: { in: [1, 2] } });
  });

  it('pagina a partir de 1 e devolve o total', async () => {
    const { prisma, servico } = montar();
    const r = await servico.listar({ pagina: 3, tamanho: 20 }, AGORA);

    const consulta = prisma.logAuditoria.findMany.mock.calls[0][0];
    expect(consulta.skip).toBe(40);
    expect(consulta.take).toBe(20);
    expect(r).toMatchObject({ pagina: 3, tamanho: 20, total: 123 });
  });

  it('marca como falha o evento de login que falhou e entrega o autor sem a senha', async () => {
    const { servico } = montar(
      [],
      [
        {
          id: 1,
          criadoEm: new Date('2026-10-15T11:00:00.000Z'),
          acao: 'login',
          entidade: 'usuario',
          entidadeId: 318,
          usuarioId: null,
          usuario: null,
          ipAddress: '177.1.2.3',
          userAgent: 'Chrome',
          dadosAntes: null,
          dadosDepois: { resultado: 'falha', motivo: 'senha' },
        },
        {
          id: 2,
          criadoEm: new Date('2026-10-15T10:00:00.000Z'),
          acao: 'atualizar',
          entidade: 'usuario',
          entidadeId: 299,
          usuarioId: 1,
          usuario: { id: 1, nomeCompleto: 'João Vitor', email: 'a@b.c' },
          ipAddress: null,
          userAgent: null,
          dadosAntes: { ativo: true },
          dadosDepois: { ativo: false },
        },
      ],
    );
    const r = await servico.listar({}, AGORA);

    expect(r.itens[0].falha).toBe(true);
    expect(r.itens[0].usuario).toBeNull();
    expect(r.itens[1].falha).toBe(false);
    expect(r.itens[1].usuario).toEqual({
      id: 1,
      nome: 'João Vitor',
      email: 'a@b.c',
    });
    expect(JSON.stringify(r)).not.toMatch(/senhaHash/i);
  });
});

describe('AdminAuditoriaService.exportar', () => {
  it('gera o CSV com as linhas e neutraliza fórmula vinda do navegador', async () => {
    const prisma: any = {
      usuario: { findMany: jest.fn(async () => []) },
      logAuditoria: {
        findMany: jest.fn(async () => [
          {
            id: 7,
            criadoEm: new Date('2026-10-15T11:00:00.000Z'),
            acao: 'login',
            entidade: 'usuario',
            entidadeId: 1,
            usuarioId: 1,
            usuario: { id: 1, email: 'a@b.c' },
            ipAddress: '1.2.3.4',
            userAgent: '=HYPERLINK("http://x")',
            dadosDepois: { resultado: 'sucesso' },
          },
        ]),
      },
    };
    const { csv, linhas, truncado } = await new AdminAuditoriaService(
      prisma,
    ).exportar({}, AGORA);

    expect(linhas).toBe(1);
    expect(truncado).toBe(false);
    expect(csv).toContain('id;quando;acao');
    expect(csv).toContain(
      '7;2026-10-15T11:00:00.000Z;login;usuario;1;1;a@b.c;1.2.3.4',
    );
    // a fórmula do user-agent virou texto
    expect(csv).toContain(`"'=HYPERLINK(""http://x"")"`);
    expect(csv).toContain(';sucesso');
  });
});

/**
 * O DTO passando pelo ValidationPipe montado com as MESMAS opções do main.ts.
 * `validate()` direto não provaria nada sobre `whitelist` nem sobre a
 * conversão implícita, que é onde o "false" vira `true`.
 */
describe('DTOs de consulta do painel', () => {
  const pipe = new ValidationPipe({
    whitelist: true,
    transform: true,
    transformOptions: { enableImplicitConversion: true },
  });
  const rodar = (tipo: any, valor: any) =>
    pipe.transform(valor, { type: 'query', metatype: tipo } as any);

  it('apenasAdmin=false chega como false (e não como true)', async () => {
    const r: any = await rodar(ConsultarAuditoriaDto, {
      apenasAdmin: 'false',
      apenasFalhas: 'true',
    });
    expect(r.apenasAdmin).toBe(false);
    expect(r.apenasFalhas).toBe(true);
  });

  it('pagina e tamanho viram número; tamanho acima de 200 é recusado', async () => {
    const r: any = await rodar(ConsultarAuditoriaDto, {
      pagina: '2',
      tamanho: '50',
    });
    expect(r.pagina).toBe(2);
    expect(r.tamanho).toBe(50);

    await expect(
      rodar(ConsultarAuditoriaDto, { tamanho: '500' }),
    ).rejects.toThrow();
  });

  it('data inválida é recusada, e campo desconhecido é descartado', async () => {
    await expect(
      rodar(ConsultarAuditoriaDto, { desde: 'ontem' }),
    ).rejects.toThrow();
    const r: any = await rodar(ConsultarAuditoriaDto, {
      intruso: 'x',
      entidade: 'usuario',
    });
    expect(r.intruso).toBeUndefined();
    expect(r.entidade).toBe('usuario');
  });

  it('período só aceita os quatro valores', async () => {
    await expect(
      rodar(ConsultarPeriodoDto, { periodo: '90d' }),
    ).rejects.toThrow();
    const r: any = await rodar(ConsultarPeriodoDto, { periodo: '7d' });
    expect(r.periodo).toBe('7d');
  });
});
