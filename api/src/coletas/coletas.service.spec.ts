import { Test } from '@nestjs/testing';
import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { ColetasService } from './coletas.service';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { FreteService } from '../frete/frete.service';
import { ComprasService } from '../compras/compras.service';
import { PagamentosService } from '../pagamentos/pagamentos.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';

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

  // Dublê do registro de eventos na conversa. O contrato que `updateStatus`
  // usa é o mínimo possível: `registrar` não devolve nada e não lança.
  const mensagensSistema = {
    registrar: jest.fn(async () => undefined),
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
        // Este dublê NÃO é só para satisfazer a injeção: `updateStatus`
        // escreve evento na conversa em 'start_transit' e em 'cancel', e há
        // teste abaixo conferindo os dois.
        { provide: MensagensSistemaService, useValue: mensagensSistema },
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

  /**
   * A transição desta rota sai da tabela `statusTransitions`, e não de um
   * `status: 'em_transito'` escrito em algum lugar. Estes testes existem
   * porque essa indireção já enganou quem leu o arquivo procurando a string:
   * eles prendem o evento à AÇÃO, que é o que o usuário pede, e não ao jeito
   * como o status é aplicado hoje.
   */
  describe('os eventos que a rota de status escreve na conversa', () => {
    // 'start_transit' e 'cancel' só são transições válidas a partir de
    // 'agendada'; sem isto o teste morre na guarda de transição antes de
    // chegar ao evento.
    beforeEach(() => {
      coleta.status = 'agendada';
    });

    it("registra 'transporte_a_caminho' quando a carga sai", async () => {
      comCustodia();
      await service.updateStatus(1, GERADOR, 'start_transit');

      expect(mensagensSistema.registrar).toHaveBeenCalledTimes(1);
      const [coletaId, evento, texto, atorId] = mensagensSistema.registrar.mock
        .calls[0] as any;
      expect(coletaId).toBe(1);
      expect(evento).toBe('transporte_a_caminho');
      expect(typeof texto).toBe('string');
      expect(texto.length).toBeGreaterThan(0);
      expect(atorId).toBe(GERADOR);
    });

    it("registra 'compra_cancelada' com o motivo que o usuário deu", async () => {
      await service.updateStatus(1, COMPRADOR, 'cancel', { motivo: 'desisti' });

      const [, evento, texto] = mensagensSistema.registrar.mock.calls[0] as any;
      expect(evento).toBe('compra_cancelada');
      expect(texto).toContain('desisti');
    });

    it('cancela sem motivo sem deixar a frase pela metade', async () => {
      await service.updateStatus(1, COMPRADOR, 'cancel');

      const [, , texto] = mensagensSistema.registrar.mock.calls[0] as any;
      expect(evitarSobra(texto)).toBe(true);
    });

    /**
     * As ações que NÃO têm evento não podem ganhar um por acidente. Sem isto,
     * quem acrescentar um `else` distraído faria a conversa anunciar
     * "cancelada" numa negociação que só começou.
     */
    it('fica calada nas ações que não são marco da transação', async () => {
      coleta.status = 'disponivel';
      coleta.compradorId = null;
      coleta.transportadoraId = null;
      await service.updateStatus(1, GERADOR, 'negotiate');

      expect(mensagensSistema.registrar).not.toHaveBeenCalled();
    });

    /**
     * A promessa do serviço é não lançar, mas quem CHAMA não pode depender
     * disso para estar correto: se a escrita da mensagem estourar, a mudança
     * de status já aconteceu e a resposta tem de sair mesmo assim.
     */
    it('não deixa uma falha do chat derrubar a mudança de status', async () => {
      comCustodia();
      mensagensSistema.registrar.mockRejectedValueOnce(
        new Error('banco fora do ar'),
      );

      await expect(
        service.updateStatus(1, GERADOR, 'start_transit'),
      ).resolves.toMatchObject({ status: 'em_transito' });
      expect(prisma.coleta.update).toHaveBeenCalled();
    });
  });
});

/** Uma frase inteira: sem ficar terminando em dois-pontos ou em espaco. */
function evitarSobra(texto: string) {
  return (
    typeof texto === 'string' &&
    texto.trim() === texto &&
    texto.length > 0 &&
    !texto.endsWith(':')
  );
}
