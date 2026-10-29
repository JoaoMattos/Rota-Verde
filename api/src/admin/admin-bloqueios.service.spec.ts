import { Test } from '@nestjs/testing';
import { AdminBloqueiosService } from './admin-bloqueios.service';
import { PrismaService } from '../prisma/prisma.service';

describe('AdminBloqueiosService', () => {
  const prisma = {
    bloqueioUsuario: { groupBy: jest.fn() },
    usuario: { findMany: jest.fn() },
  };
  let service: AdminBloqueiosService;

  beforeEach(async () => {
    jest.resetAllMocks();
    const mod = await Test.createTestingModule({
      providers: [
        AdminBloqueiosService,
        { provide: PrismaService, useValue: prisma },
      ],
    }).compile();
    service = mod.get(AdminBloqueiosService);
  });

  it('lista quem foi bloqueado por muita gente, do mais bloqueado para o menos', async () => {
    const quando = new Date('2026-10-28T10:00:00Z');
    prisma.bloqueioUsuario.groupBy.mockResolvedValue([
      { bloqueadoId: 5, _count: { _all: 7 }, _max: { criadoEm: quando } },
      { bloqueadoId: 8, _count: { _all: 3 }, _max: { criadoEm: quando } },
    ]);
    prisma.usuario.findMany.mockResolvedValue([
      { id: 5, nomeCompleto: 'Fulano', email: 'f@x.com', ativo: true },
      { id: 8, nomeCompleto: 'Beltrano', email: 'b@x.com', ativo: false },
    ]);

    const r = await service.maisBloqueados();

    expect(r).toEqual({
      disponivel: true,
      minimo: 3,
      data: [
        {
          usuarioId: 5,
          nome: 'Fulano',
          email: 'f@x.com',
          ativo: true,
          bloqueadoPor: 7,
          ultimoBloqueioEm: quando,
        },
        {
          usuarioId: 8,
          nome: 'Beltrano',
          email: 'b@x.com',
          ativo: false,
          bloqueadoPor: 3,
          ultimoBloqueioEm: quando,
        },
      ],
    });
    expect(prisma.bloqueioUsuario.groupBy).toHaveBeenCalledWith(
      expect.objectContaining({
        by: ['bloqueadoId'],
        having: { bloqueadoId: { _count: { gte: 3 } } },
        orderBy: { _count: { bloqueadoId: 'desc' } },
        take: 50,
      }),
    );
  });

  it('respeita o mínimo e o limite pedidos', async () => {
    prisma.bloqueioUsuario.groupBy.mockResolvedValue([]);

    const r = await service.maisBloqueados(10, 5);

    expect(r).toEqual({ disponivel: true, minimo: 10, data: [] });
    expect(prisma.bloqueioUsuario.groupBy).toHaveBeenCalledWith(
      expect.objectContaining({
        having: { bloqueadoId: { _count: { gte: 10 } } },
        take: 5,
      }),
    );
    // Sem ninguém na lista não faz sentido consultar os usuários.
    expect(prisma.usuario.findMany).not.toHaveBeenCalled();
  });

  it('conta removida aparece como "Usuário removido", sem e-mail', async () => {
    prisma.bloqueioUsuario.groupBy.mockResolvedValue([
      { bloqueadoId: 9, _count: { _all: 4 }, _max: { criadoEm: null } },
    ]);
    prisma.usuario.findMany.mockResolvedValue([]);

    const r = await service.maisBloqueados();

    expect(r.data[0]).toMatchObject({
      usuarioId: 9,
      nome: 'Usuário removido',
      email: null,
      ativo: false,
    });
  });

  it('se a migração ainda não rodou, diz que não está disponível em vez de falhar', async () => {
    prisma.bloqueioUsuario.groupBy.mockRejectedValue(
      new Error("Table 'bloqueio_usuario' doesn't exist"),
    );

    await expect(service.maisBloqueados()).resolves.toEqual({
      disponivel: false,
      minimo: 3,
      data: [],
    });
  });
});
