import { Test } from '@nestjs/testing';
import { Logger } from '@nestjs/common';
import { MensagensSistemaService } from './mensagens-sistema.service';
import { PrismaService } from '../prisma/prisma.service';

/**
 * As duas promessas do registro de evento na conversa, que são o motivo de o
 * serviço existir: não duplica quando o webhook chega duas vezes, e NUNCA
 * lança — porque quem chama está confirmando um pagamento.
 */
describe('MensagensSistemaService', () => {
  const COLETA = 7;

  let service: MensagensSistemaService;

  const prisma = {
    mensagem: {
      findFirst: jest.fn(async () => null as any),
      create: jest.fn(async ({ data }: any) => ({ id: 1, ...data })),
    },
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    prisma.mensagem.findFirst.mockResolvedValue(null);
    prisma.mensagem.create.mockImplementation(async ({ data }: any) => ({
      id: 1,
      ...data,
    }));

    // O serviço registra a falha no log de propósito. Silenciar aqui evita
    // que a saída de erro esperada suje o relatório do Jest.
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);

    const mod = await Test.createTestingModule({
      providers: [
        MensagensSistemaService,
        { provide: PrismaService, useValue: prisma },
      ],
    }).compile();

    service = mod.get(MensagensSistemaService);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('grava a linha com tipo sistema e o evento preenchido', async () => {
    await service.registrar(
      COLETA,
      'pagamento_confirmado',
      'Pagamento confirmado.',
    );

    expect(prisma.mensagem.create).toHaveBeenCalledWith({
      data: {
        coletaId: COLETA,
        remetenteId: null,
        tipo: 'sistema',
        evento: 'pagamento_confirmado',
        texto: 'Pagamento confirmado.',
      },
    });
  });

  it('guarda o ator quando houve um humano por trás do evento', async () => {
    await service.registrar(COLETA, 'compra_aceita', 'Compra aceita.', 42);

    expect(prisma.mensagem.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ remetenteId: 42 }),
      }),
    );
  });

  /**
   * Webhook de pagamento chega duas vezes com frequência. A conversa não pode
   * ganhar dois "Pagamento confirmado" seguidos por causa disso.
   */
  it('é idempotente por (coleta, evento)', async () => {
    prisma.mensagem.findFirst.mockResolvedValue({ id: 99 });

    await service.registrar(
      COLETA,
      'pagamento_confirmado',
      'Pagamento confirmado.',
    );

    expect(prisma.mensagem.create).not.toHaveBeenCalled();
    expect(prisma.mensagem.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          coletaId: COLETA,
          tipo: 'sistema',
          evento: 'pagamento_confirmado',
        },
      }),
    );
  });

  it('a segunda entrega do mesmo webhook não vira segunda linha', async () => {
    // Primeira passagem grava; a partir daí a consulta prévia encontra.
    await service.registrar(
      COLETA,
      'documentos_emitidos',
      'Documentos emitidos.',
    );
    prisma.mensagem.findFirst.mockResolvedValue({ id: 1 });
    await service.registrar(
      COLETA,
      'documentos_emitidos',
      'Documentos emitidos.',
    );

    expect(prisma.mensagem.create).toHaveBeenCalledTimes(1);
  });

  it('o mesmo evento em coletas diferentes continua sendo gravado', async () => {
    await service.registrar(
      COLETA,
      'entrega_confirmada',
      'Entrega confirmada.',
    );
    await service.registrar(
      COLETA + 1,
      'entrega_confirmada',
      'Entrega confirmada.',
    );

    expect(prisma.mensagem.create).toHaveBeenCalledTimes(2);
  });

  /**
   * O ponto mais importante do arquivo. Uma falha ao escrever um recado
   * informativo não pode derrubar o pagamento que a acionou — o dinheiro já
   * saiu da conta do comprador.
   */
  describe('não derruba quem chamou', () => {
    it('engole a falha de escrita e registra no log', async () => {
      prisma.mensagem.create.mockRejectedValue(new Error('banco fora do ar'));

      await expect(
        service.registrar(
          COLETA,
          'pagamento_confirmado',
          'Pagamento confirmado.',
        ),
      ).resolves.toBeUndefined();

      expect(Logger.prototype.error).toHaveBeenCalled();
    });

    it('engole também a falha da consulta prévia', async () => {
      prisma.mensagem.findFirst.mockRejectedValue(new Error('conexão perdida'));

      await expect(
        service.registrar(COLETA, 'compra_cancelada', 'Compra cancelada.'),
      ).resolves.toBeUndefined();
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('engole a corrida perdida — duas gravações simultâneas do mesmo evento', async () => {
      // Cenário real: as duas entregas do webhook consultam antes de qualquer
      // uma gravar. A segunda grava por cima; se o banco recusar por qualquer
      // motivo, quem chamou não pode nem ficar sabendo.
      prisma.mensagem.create.mockRejectedValueOnce(new Error('P2002'));

      await expect(
        Promise.all([
          service.registrar(
            COLETA,
            'transporte_contratado',
            'Transporte contratado.',
          ),
          service.registrar(
            COLETA,
            'transporte_contratado',
            'Transporte contratado.',
          ),
        ]),
      ).resolves.toEqual([undefined, undefined]);
    });
  });
});
