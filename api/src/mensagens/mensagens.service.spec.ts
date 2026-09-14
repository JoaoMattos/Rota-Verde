import { Test } from '@nestjs/testing';
import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { MensagensService } from './mensagens.service';
import { PrismaService } from '../prisma/prisma.service';

/**
 * O chat trata de negociação entre partes identificadas. Estes testes fixam a
 * regra de que apenas gerador, comprador e transportadora daquela coleta têm
 * acesso à conversa.
 */
describe('MensagensService — acesso restrito aos participantes', () => {
  const GERADOR = 10;
  const COMPRADOR = 20;
  const TRANSPORTADORA = 30;
  const ESTRANHO = 99;

  let service: MensagensService;
  let coleta: any;

  const prisma = {
    coleta: {
      findUnique: jest.fn(async () => coleta),
      findMany: jest.fn(async () => []),
    },
    mensagem: {
      findMany: jest.fn(async () => []),
      create: jest.fn(async ({ data }: any) => ({ id: 1, ...data })),
      // Abrir a conversa passou a contar quantas mensagens do outro chegaram
      // depois da última leitura, para o selo de "Novo" e o contador.
      count: jest.fn(async () => 0),
      groupBy: jest.fn(async () => []),
    },
    // Tabela nova: é ela que registra o primeiro acesso e apaga o selo.
    conversaLeitura: {
      upsert: jest.fn(async () => ({ id: 1 })),
      findMany: jest.fn(async () => []),
    },
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    coleta = {
      id: 1,
      geradorId: GERADOR,
      compradorId: COMPRADOR,
      transportadoraId: TRANSPORTADORA,
    };

    const mod = await Test.createTestingModule({
      providers: [MensagensService, { provide: PrismaService, useValue: prisma }],
    }).compile();

    service = mod.get(MensagensService);
  });

  describe('leitura', () => {
    it.each([
      ['gerador', () => GERADOR],
      ['comprador', () => COMPRADOR],
      ['transportadora', () => TRANSPORTADORA],
    ])('permite ao %s ler a conversa', async (_nome, id) => {
      await expect(service.findByColeta(1, id())).resolves.toEqual({ data: [] });
    });

    it('barra quem não participa da coleta', async () => {
      await expect(service.findByColeta(1, ESTRANHO)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('informa coleta inexistente sem revelar mais nada', async () => {
      coleta = null;
      await expect(service.findByColeta(1, GERADOR)).rejects.toBeInstanceOf(
        NotFoundException,
      );
    });
  });

  describe('envio', () => {
    it('permite ao participante enviar mensagem', async () => {
      const m = await service.create(1, COMPRADOR, 'olá');
      expect(m).toMatchObject({ coletaId: 1, remetenteId: COMPRADOR, texto: 'olá' });
    });

    it('barra o envio por quem não participa', async () => {
      await expect(service.create(1, ESTRANHO, 'olá')).rejects.toBeInstanceOf(
        ForbiddenException,
      );
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('continua recusando texto vazio', async () => {
      await expect(service.create(1, GERADOR, '   ')).rejects.toThrow(
        'Texto da mensagem é obrigatório',
      );
    });

    it('trata coleta sem comprador nem transportadora definidos', async () => {
      coleta = { id: 1, geradorId: GERADOR, compradorId: null, transportadoraId: null };
      await expect(service.create(1, GERADOR, 'olá')).resolves.toBeDefined();
      await expect(service.create(1, COMPRADOR, 'olá')).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });
  });
});
