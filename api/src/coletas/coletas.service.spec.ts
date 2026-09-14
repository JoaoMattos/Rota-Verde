import { Test } from '@nestjs/testing';
import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { ColetasService } from './coletas.service';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { FreteService } from '../frete/frete.service';
import { ComprasService } from '../compras/compras.service';
import { PagamentosService } from '../pagamentos/pagamentos.service';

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

  // Dublê do portão de pagamento. O serviço real devolve a linha em custódia e
  // lança `BadRequest` quando não há nenhuma — é esse contrato, e só ele, que
  // `updateStatus` lê.
  const pagamentos = {
    exigirPagamentoEmCustodia: jest.fn(),
  };

  /** Coleta com o valor do comprador já retido. */
  const comCustodia = () =>
    pagamentos.exigirPagamentoEmCustodia.mockResolvedValue({
      id: 7,
      situacao: 'em_custodia',
    });

  /** Coleta que ninguém pagou. */
  const semCustodia = () =>
    pagamentos.exigirPagamentoEmCustodia.mockRejectedValue(
      new BadRequestException('Esta compra não tem pagamento em custódia.'),
    );

  beforeEach(async () => {
    jest.clearAllMocks();
    // `clearAllMocks` zera as chamadas, não as implementações: o padrão é
    // reposto a cada teste para um `mockResolvedValue` de um caso não vazar
    // para o seguinte.
    semCustodia();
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
        { provide: PagamentosService, useValue: pagamentos },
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

  /**
   * O pagamento é o portão do processo: o vendedor aceita, o comprador escolhe
   * o transporte, o comprador paga, e só então a entrega anda.
   *
   * 'start_transit' ficou de fora da guarda que fechou 'approve' e 'complete', e
   * por ele o vendedor levava a coleta de 'agendada' a 'em_transito' sem
   * cobrança nenhuma — o que também matava a coleta, porque de 'em_transito'
   * não se define logística, não se abre cobrança, não se finaliza e não se
   * cancela.
   */
  describe('o pagamento como portão', () => {
    beforeEach(() => {
      coleta.status = 'agendada';
    });

    it('recusa start_transit enquanto ninguém pagou', async () => {
      await expect(
        service.updateStatus(1, GERADOR, 'start_transit'),
      ).rejects.toBeInstanceOf(BadRequestException);
      expect(prisma.coleta.update).not.toHaveBeenCalled();
    });

    it('deixa a entrega começar com o valor em custódia', async () => {
      comCustodia();
      await expect(
        service.updateStatus(1, GERADOR, 'start_transit'),
      ).resolves.toMatchObject({ status: 'em_transito' });
    });

    it('recusa cancel com valor em custódia e aponta o caminho que estorna', async () => {
      comCustodia();
      // Cancelar por aqui só trocaria o status: o dinheiro do comprador ficaria
      // preso, sem tela nenhuma para reavê-lo.
      await expect(service.updateStatus(1, COMPRADOR, 'cancel')).rejects.toThrow(
        /desist/i,
      );
      expect(prisma.coleta.update).not.toHaveBeenCalled();
    });

    it('mantém o cancelamento possível quando não há dinheiro preso', async () => {
      await expect(
        service.updateStatus(1, COMPRADOR, 'cancel', { motivo: 'desisti' }),
      ).resolves.toMatchObject({ status: 'cancelada' });
    });

    it('não deixa uma mudança de status reescrever preço nem comprador', async () => {
      comCustodia();
      await service.updateStatus(1, GERADOR, 'start_transit', {
        precoFinal: 1,
        compradorId: ESTRANHO,
      });

      const { data } = prisma.coleta.update.mock.calls[0][0] as any;
      expect(data).not.toHaveProperty('precoFinal');
      expect(data).not.toHaveProperty('compradorId');
    });
  });
});
