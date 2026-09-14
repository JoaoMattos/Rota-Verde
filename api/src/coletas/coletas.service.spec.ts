import { Test } from '@nestjs/testing';
import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { ColetasService } from './coletas.service';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { FreteService } from '../frete/frete.service';
import { ComprasService } from '../compras/compras.service';

/**
 * `updateStatus` recebia `userId` e nunca o utilizava, de modo que qualquer
 * autenticado movia o status de coleta alheia — inclusive contornando o fluxo
 * de compra, que é onde a comissão é apurada.
 */
describe('ColetasService — updateStatus restrito aos participantes', () => {
  const GERADOR = 10;
  const COMPRADOR = 20;
  const TRANSPORTADORA = 30;
  const ESTRANHO = 99;

  let service: ColetasService;
  let coleta: any;

  const prisma = {
    coleta: {
      findUnique: jest.fn(async () => coleta),
      update: jest.fn(async ({ data }: any) => ({ ...coleta, ...data })),
    },
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    coleta = {
      id: 1,
      ativo: true,
      status: 'disponivel',
      geradorId: GERADOR,
      compradorId: COMPRADOR,
      transportadoraId: TRANSPORTADORA,
    };

    const mod = await Test.createTestingModule({
      providers: [
        ColetasService,
        { provide: PrismaService, useValue: prisma },
        // updateStatus não geocodifica; o dublê existe só para satisfazer a injeção
        { provide: GeocodingService, useValue: { geocodificar: jest.fn() } },
        { provide: FreteService, useValue: { sugerir: jest.fn(() => ({ valorSugerido: 0 })) } },
        { provide: ComprasService, useValue: { verificarExpiracao: jest.fn() } },
      ],
    }).compile();

    service = mod.get(ColetasService);
  });

  it.each([
    ['gerador', () => GERADOR],
    ['comprador', () => COMPRADOR],
    ['transportadora', () => TRANSPORTADORA],
  ])('permite ao %s alterar o status', async (_n, id) => {
    await expect(service.updateStatus(1, id(), 'negotiate')).resolves.toBeDefined();
  });

  it('barra quem não participa da coleta', async () => {
    await expect(service.updateStatus(1, ESTRANHO, 'cancel')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(prisma.coleta.update).not.toHaveBeenCalled();
  });

  it('barra o estranho antes mesmo de avaliar a transição', async () => {
    // 'complete' seria inválido a partir de 'disponivel'. A checagem de
    // participação precisa vir antes, para não revelar o estado da coleta.
    await expect(service.updateStatus(1, ESTRANHO, 'complete')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
  });

  it('mantém a validação de transição para quem participa', async () => {
    await expect(service.updateStatus(1, GERADOR, 'complete')).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('mantém a recusa de ação desconhecida', async () => {
    await expect(service.updateStatus(1, GERADOR, 'explodir')).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('trata coleta ainda sem comprador nem transportadora', async () => {
    coleta = {
      id: 1,
      ativo: true,
      status: 'disponivel',
      geradorId: GERADOR,
      compradorId: null,
      transportadoraId: null,
    };

    await expect(service.updateStatus(1, GERADOR, 'negotiate')).resolves.toBeDefined();
    await expect(service.updateStatus(1, COMPRADOR, 'negotiate')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
  });
});
