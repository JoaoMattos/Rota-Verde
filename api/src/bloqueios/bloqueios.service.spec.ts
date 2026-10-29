import { Test } from '@nestjs/testing';
import {
  BadRequestException,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { BloqueiosService } from './bloqueios.service';
import { BloqueiosController } from './bloqueios.controller';
import { PrismaService } from '../prisma/prisma.service';
import { AuditoriaService } from '../auditoria/auditoria.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';

/**
 * Bloqueio de pessoas: as rotas e, sobretudo, a garantia de que a falta da
 * tabela (migração ainda não rodada) nunca derruba o chat.
 */
describe('BloqueiosService', () => {
  const EU = 10;
  const ELE = 20;

  const prisma = {
    bloqueioUsuario: {
      findFirst: jest.fn(),
      findMany: jest.fn(),
      findUnique: jest.fn(),
      create: jest.fn(),
      deleteMany: jest.fn(),
    },
    usuario: { findUnique: jest.fn() },
    coleta: { findUnique: jest.fn() },
  };
  const auditoria = { registrar: jest.fn() };

  let service: BloqueiosService;

  const tabelaExiste = (existe: boolean) => {
    if (existe) {
      prisma.bloqueioUsuario.findFirst.mockResolvedValue({ id: 1 });
    } else {
      prisma.bloqueioUsuario.findFirst.mockRejectedValue(
        new Error("Table 'bloqueio_usuario' doesn't exist"),
      );
    }
  };

  beforeEach(async () => {
    jest.resetAllMocks();
    tabelaExiste(true);
    prisma.bloqueioUsuario.findMany.mockResolvedValue([]);
    prisma.bloqueioUsuario.findUnique.mockResolvedValue(null);
    prisma.bloqueioUsuario.create.mockResolvedValue({ id: 5 });
    prisma.bloqueioUsuario.deleteMany.mockResolvedValue({ count: 1 });
    prisma.usuario.findUnique.mockResolvedValue({ id: ELE, ativo: true });
    auditoria.registrar.mockResolvedValue(undefined);

    const mod = await Test.createTestingModule({
      providers: [
        BloqueiosService,
        { provide: PrismaService, useValue: prisma },
        { provide: AuditoriaService, useValue: auditoria },
      ],
    }).compile();
    service = mod.get(BloqueiosService);
  });

  describe('disponivel', () => {
    it('é verdadeiro quando a tabela responde', async () => {
      await expect(service.disponivel()).resolves.toBe(true);
    });

    it('é falso, sem lançar, quando a tabela não existe', async () => {
      tabelaExiste(false);
      await expect(service.disponivel()).resolves.toBe(false);
    });

    it('guarda a resposta por um minuto e depois refaz a consulta', async () => {
      await service.disponivel(1_000);
      await service.disponivel(1_000 + 30_000);
      expect(prisma.bloqueioUsuario.findFirst).toHaveBeenCalledTimes(1);

      await service.disponivel(1_000 + 61_000);
      expect(prisma.bloqueioUsuario.findFirst).toHaveBeenCalledTimes(2);
    });

    it('passa a verdadeiro quando a migração roda, sem reiniciar', async () => {
      tabelaExiste(false);
      await expect(service.disponivel(1_000)).resolves.toBe(false);
      tabelaExiste(true);
      await expect(service.disponivel(1_000 + 61_000)).resolves.toBe(true);
    });
  });

  describe('idsBloqueadosPor (o que o chat chama em toda leitura)', () => {
    it('devolve os ids de quem a pessoa bloqueou', async () => {
      prisma.bloqueioUsuario.findMany.mockResolvedValue([
        { bloqueadoId: 20 },
        { bloqueadoId: 30 },
      ]);
      await expect(service.idsBloqueadosPor(EU)).resolves.toEqual([20, 30]);
      expect(prisma.bloqueioUsuario.findMany).toHaveBeenCalledWith(
        expect.objectContaining({ where: { bloqueadorId: EU } }),
      );
    });

    it('devolve lista vazia, sem consultar, quando a tabela não existe', async () => {
      tabelaExiste(false);
      await expect(service.idsBloqueadosPor(EU)).resolves.toEqual([]);
      expect(prisma.bloqueioUsuario.findMany).not.toHaveBeenCalled();
    });

    it('devolve lista vazia, sem lançar, se a consulta falhar', async () => {
      prisma.bloqueioUsuario.findMany.mockRejectedValue(new Error('caiu'));
      await expect(service.idsBloqueadosPor(EU)).resolves.toEqual([]);
    });
  });

  describe('listar', () => {
    it('devolve só os bloqueios de quem chama, no formato do contrato', async () => {
      const quando = new Date('2026-10-20T15:00:00.000Z');
      prisma.bloqueioUsuario.findMany.mockResolvedValue([
        {
          bloqueadoId: ELE,
          criadoEm: quando,
          bloqueado: { nomeCompleto: 'Fulano' },
        },
      ]);

      await expect(service.listar(EU)).resolves.toEqual({
        data: [{ usuarioId: ELE, nome: 'Fulano', bloqueadoEm: quando }],
      });
      expect(prisma.bloqueioUsuario.findMany).toHaveBeenCalledWith(
        expect.objectContaining({ where: { bloqueadorId: EU } }),
      );
    });

    it('responde 503 enquanto a tabela não existe', async () => {
      tabelaExiste(false);
      await expect(service.listar(EU)).rejects.toBeInstanceOf(
        ServiceUnavailableException,
      );
    });
  });

  describe('bloquear', () => {
    it('grava o bloqueio e deixa na trilha, sem avisar a pessoa', async () => {
      const r = await service.bloquear(EU, { usuarioId: ELE });

      expect(r).toEqual({ usuarioId: ELE, bloqueado: true });
      expect(prisma.bloqueioUsuario.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: { bloqueadorId: EU, bloqueadoId: ELE, coletaId: null },
        }),
      );
      expect(auditoria.registrar).toHaveBeenCalledWith(
        expect.objectContaining({
          usuarioId: EU,
          acao: 'criar',
          entidade: 'bloqueio_usuario',
          entidadeId: 5,
          dadosDepois: { bloqueadoId: ELE, coletaId: null },
        }),
      );
    });

    it('não deixa bloquear a si mesmo (400)', async () => {
      await expect(
        service.bloquear(EU, { usuarioId: EU }),
      ).rejects.toBeInstanceOf(BadRequestException);
      expect(prisma.bloqueioUsuario.create).not.toHaveBeenCalled();
    });

    it.each([
      ['não existe', null],
      ['está inativa', { id: ELE, ativo: false }],
    ])('responde 404 quando a pessoa %s', async (_caso, usuario) => {
      prisma.usuario.findUnique.mockResolvedValue(usuario);
      await expect(
        service.bloquear(EU, { usuarioId: ELE }),
      ).rejects.toBeInstanceOf(NotFoundException);
    });

    it('bloquear quem já está bloqueado responde sucesso, sem repetir nem gravar na trilha', async () => {
      prisma.bloqueioUsuario.findUnique.mockResolvedValue({ id: 9 });

      await expect(service.bloquear(EU, { usuarioId: ELE })).resolves.toEqual({
        usuarioId: ELE,
        bloqueado: true,
      });
      expect(prisma.bloqueioUsuario.create).not.toHaveBeenCalled();
      expect(auditoria.registrar).not.toHaveBeenCalled();
    });

    it('perder a corrida (P2002) também é sucesso', async () => {
      prisma.bloqueioUsuario.create.mockRejectedValue({ code: 'P2002' });

      await expect(service.bloquear(EU, { usuarioId: ELE })).resolves.toEqual({
        usuarioId: ELE,
        bloqueado: true,
      });
      expect(auditoria.registrar).not.toHaveBeenCalled();
    });

    it('outro erro do banco não é engolido', async () => {
      prisma.bloqueioUsuario.create.mockRejectedValue(new Error('caiu'));
      await expect(
        service.bloquear(EU, { usuarioId: ELE }),
      ).rejects.toThrow('caiu');
    });

    it('guarda a conversa de contexto quando a pessoa participa dela', async () => {
      prisma.coleta.findUnique.mockResolvedValue({
        geradorId: EU,
        compradorId: ELE,
        transportadoraId: null,
      });

      await service.bloquear(EU, { usuarioId: ELE, coletaId: 11 });

      expect(prisma.bloqueioUsuario.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: { bloqueadorId: EU, bloqueadoId: ELE, coletaId: 11 },
        }),
      );
    });

    it.each([
      ['a coleta não existe', null],
      [
        'quem bloqueia não é parte da coleta',
        { geradorId: 1, compradorId: 2, transportadoraId: 3 },
      ],
    ])('recusa o contexto quando %s (400)', async (_caso, coleta) => {
      prisma.coleta.findUnique.mockResolvedValue(coleta);
      await expect(
        service.bloquear(EU, { usuarioId: ELE, coletaId: 11 }),
      ).rejects.toBeInstanceOf(BadRequestException);
      expect(prisma.bloqueioUsuario.create).not.toHaveBeenCalled();
    });

    it('responde 503 enquanto a tabela não existe', async () => {
      tabelaExiste(false);
      await expect(
        service.bloquear(EU, { usuarioId: ELE }),
      ).rejects.toBeInstanceOf(ServiceUnavailableException);
    });
  });

  describe('desbloquear', () => {
    it('apaga o par e deixa na trilha', async () => {
      await service.desbloquear(EU, ELE);

      expect(prisma.bloqueioUsuario.deleteMany).toHaveBeenCalledWith({
        where: { bloqueadorId: EU, bloqueadoId: ELE },
      });
      expect(auditoria.registrar).toHaveBeenCalledWith(
        expect.objectContaining({
          usuarioId: EU,
          acao: 'deletar',
          entidade: 'bloqueio_usuario',
        }),
      );
    });

    it('desbloquear quem não estava bloqueado é sucesso e não vai para a trilha', async () => {
      prisma.bloqueioUsuario.deleteMany.mockResolvedValue({ count: 0 });
      await expect(service.desbloquear(EU, ELE)).resolves.toBeUndefined();
      expect(auditoria.registrar).not.toHaveBeenCalled();
    });

    it('responde 503 enquanto a tabela não existe', async () => {
      tabelaExiste(false);
      await expect(service.desbloquear(EU, ELE)).rejects.toBeInstanceOf(
        ServiceUnavailableException,
      );
    });
  });

  describe('BloqueiosController', () => {
    it('exige login na classe inteira', () => {
      const guards: unknown[] = Reflect.getMetadata(
        '__guards__',
        BloqueiosController,
      );
      expect(guards).toEqual(expect.arrayContaining([JwtAuthGuard]));
    });

    it('DELETE responde 204', () => {
      expect(
        Reflect.getMetadata(
          '__httpCode__',
          BloqueiosController.prototype.desbloquear,
        ),
      ).toBe(204);
    });
  });
});
