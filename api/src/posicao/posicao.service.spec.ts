import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
  ValidationPipe,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import {
  INTERVALO_MINIMO_MS,
  PosicaoService,
  VALIDADE_MS,
} from './posicao.service';
import { RegistrarPosicaoDto } from './dto/registrar-posicao.dto';
import { PosicaoController } from './posicao.controller';
import { ROLES_KEY } from '../auth/roles';

/**
 * A posição da carga em trânsito (issue #75).
 *
 * Três grupos: o DTO, passando pelo ValidationPipe com as MESMAS opções do
 * `main.ts` (`whitelist` é o que descarta campo sem decorator); o serviço,
 * contra um dublê de Prisma; e o controlador, só para provar os papéis.
 */

const TRANSPORTADORA = 30;
const COMPRADOR = 20;
const VENDEDOR = 10;
const COLETA = 7;

function coleta(sobrescreve: Record<string, unknown> = {}) {
  return {
    ativo: true,
    status: 'em_transito',
    compradorId: COMPRADOR,
    transportadoraId: TRANSPORTADORA,
    ...sobrescreve,
  };
}

function dto(sobrescreve: Partial<RegistrarPosicaoDto> = {}): RegistrarPosicaoDto {
  return {
    latitude: -22.9056,
    longitude: -47.0608,
    precisaoM: 12,
    consentimento: '2026-10-26',
    ...sobrescreve,
  } as RegistrarPosicaoDto;
}

describe('PosicaoService', () => {
  let coletaAtual: any;
  let linha: any;
  let prisma: any;
  let auditoria: { registrar: jest.Mock };
  let service: PosicaoService;

  beforeEach(() => {
    coletaAtual = coleta();
    linha = null;
    prisma = {
      coleta: {
        findUnique: jest.fn(async () => coletaAtual),
      },
      coletaPosicao: {
        findUnique: jest.fn(async () => linha),
        upsert: jest.fn(async ({ create, update }: any) => {
          linha = linha
            ? { ...linha, ...update, atualizadoEm: new Date() }
            : { ...create, atualizadoEm: new Date(), iniciadaEm: new Date() };
          return linha;
        }),
        // Entende os dois filtros que o serviço usa: por coleta (parar,
        // transportadora trocada) e a varredura, que só apaga a linha de
        // coleta que já não está em trânsito.
        deleteMany: jest.fn(async ({ where }: any) => {
          const porColeta = where?.coletaId !== undefined;
          const apaga =
            !!linha && (porColeta || coletaAtual?.status !== 'em_transito');
          if (apaga) linha = null;
          return { count: apaga ? 1 : 0 };
        }),
      },
    };
    auditoria = { registrar: jest.fn(async () => undefined) };
    service = new PosicaoService(prisma, auditoria as any);
  });

  // -----------------------------------------------------------------
  // O corpo
  // -----------------------------------------------------------------

  describe('o corpo (DTO)', () => {
    const pipe = new ValidationPipe({
      whitelist: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true },
    });
    const validar = (corpo: unknown) =>
      pipe.transform(corpo, { type: 'body', metatype: RegistrarPosicaoDto });

    it('aceita latitude, longitude, precisão, horário e o texto aceito', async () => {
      const ok = await validar({
        latitude: -22.9,
        longitude: -47.06,
        precisaoM: 8.5,
        registradaEm: '2026-10-26T12:00:00.000Z',
        consentimento: '2026-10-26',
      });
      expect(ok).toMatchObject({ latitude: -22.9, longitude: -47.06 });
    });

    it('recusa o que não é coordenada', async () => {
      for (const ruim of [
        { latitude: 91, longitude: 0 },
        { latitude: -91, longitude: 0 },
        { latitude: 0, longitude: 181 },
        { latitude: 0, longitude: -181 },
        { latitude: 'norte', longitude: 0 },
        { latitude: null, longitude: 0 },
        { longitude: 0 },
      ]) {
        await expect(
          validar({ ...ruim, consentimento: 'v1' }),
        ).rejects.toBeInstanceOf(BadRequestException);
      }
    });

    it('sem o texto aceito, não há posição', async () => {
      await expect(
        validar({ latitude: 0, longitude: 0 }),
      ).rejects.toBeInstanceOf(BadRequestException);
      await expect(
        validar({ latitude: 0, longitude: 0, consentimento: '' }),
      ).rejects.toBeInstanceOf(BadRequestException);
    });

    it('recusa precisão negativa ou absurda e horário que não é data', async () => {
      for (const ruim of [
        { precisaoM: -1 },
        { precisaoM: 1_000_000 },
        { registradaEm: 'ontem' },
      ]) {
        await expect(
          validar({ latitude: 0, longitude: 0, consentimento: 'v1', ...ruim }),
        ).rejects.toBeInstanceOf(BadRequestException);
      }
    });

    it('descarta em silêncio o campo que não conhece', async () => {
      const ok: any = await validar({
        latitude: 0,
        longitude: 0,
        consentimento: 'v1',
        transportadoraId: 999,
        velocidade: 80,
      });
      expect(ok.transportadoraId).toBeUndefined();
      expect(ok.velocidade).toBeUndefined();
    });
  });

  // -----------------------------------------------------------------
  // Enviar
  // -----------------------------------------------------------------

  describe('registrar', () => {
    it('grava a primeira posição e registra o aceite na trilha, sem coordenada', async () => {
      const r = await service.registrar(TRANSPORTADORA, COLETA, dto(), {
        ip: '1.2.3.4',
        userAgent: 'app',
      });

      expect(r).toEqual({ gravada: true });
      expect(prisma.coletaPosicao.upsert).toHaveBeenCalledTimes(1);
      const { create } = prisma.coletaPosicao.upsert.mock.calls[0][0];
      expect(create).toMatchObject({
        coletaId: COLETA,
        transportadoraId: TRANSPORTADORA,
        latitude: -22.9056,
        longitude: -47.0608,
        precisaoM: 12,
        consentimentoVersao: '2026-10-26',
      });
      expect(auditoria.registrar).toHaveBeenCalledTimes(1);
      const trilha = auditoria.registrar.mock.calls[0][0];
      expect(trilha).toMatchObject({
        usuarioId: TRANSPORTADORA,
        acao: 'criar',
        entidade: 'posicao_coleta',
        entidadeId: COLETA,
        dadosDepois: { consentimento: '2026-10-26' },
        ip: '1.2.3.4',
      });
      // Nenhuma coordenada vai para a trilha.
      expect(JSON.stringify(trilha)).not.toContain('22.9056');
      expect(JSON.stringify(trilha)).not.toContain('47.0608');
    });

    it('o envio seguinte sobrescreve, sem acumular trajeto e sem nova linha na trilha', async () => {
      await service.registrar(TRANSPORTADORA, COLETA, dto());
      // Passou do intervalo mínimo.
      linha.atualizadoEm = new Date(Date.now() - INTERVALO_MINIMO_MS - 1000);

      await service.registrar(
        TRANSPORTADORA,
        COLETA,
        dto({ latitude: -22.8, longitude: -47.1 }),
      );

      expect(prisma.coletaPosicao.upsert).toHaveBeenCalledTimes(2);
      expect(linha).toMatchObject({ latitude: -22.8, longitude: -47.1 });
      expect(auditoria.registrar).toHaveBeenCalledTimes(1);
    });

    it('envio antes do intervalo mínimo não grava, e não é erro', async () => {
      await service.registrar(TRANSPORTADORA, COLETA, dto());

      const r = await service.registrar(
        TRANSPORTADORA,
        COLETA,
        dto({ latitude: 1 }),
      );

      expect(r).toEqual({ gravada: false });
      expect(prisma.coletaPosicao.upsert).toHaveBeenCalledTimes(1);
      expect(linha.latitude).toBe(-22.9056);
    });

    it('só a transportadora desta coleta envia', async () => {
      for (const quem of [COMPRADOR, VENDEDOR, 999]) {
        await expect(
          service.registrar(quem, COLETA, dto()),
        ).rejects.toBeInstanceOf(ForbiddenException);
      }
      expect(prisma.coletaPosicao.upsert).not.toHaveBeenCalled();
    });

    it('coleta sem transportadora: ninguém envia', async () => {
      coletaAtual = coleta({ transportadoraId: null });
      await expect(
        service.registrar(TRANSPORTADORA, COLETA, dto()),
      ).rejects.toBeInstanceOf(ForbiddenException);
    });

    it('só com a carga em trânsito', async () => {
      for (const status of [
        'disponivel',
        'negociando',
        'agendada',
        'finalizada',
        'cancelada',
      ]) {
        coletaAtual = coleta({ status });
        await expect(
          service.registrar(TRANSPORTADORA, COLETA, dto()),
        ).rejects.toBeInstanceOf(ConflictException);
      }
      expect(prisma.coletaPosicao.upsert).not.toHaveBeenCalled();
    });

    it('coleta que não existe ou foi apagada é 404', async () => {
      coletaAtual = null;
      await expect(
        service.registrar(TRANSPORTADORA, COLETA, dto()),
      ).rejects.toBeInstanceOf(NotFoundException);
      coletaAtual = coleta({ ativo: false });
      await expect(
        service.registrar(TRANSPORTADORA, COLETA, dto()),
      ).rejects.toBeInstanceOf(NotFoundException);
    });

    it('usa o horário do aparelho se for plausível, e o de agora se faltar', async () => {
      const dois = new Date(Date.now() - 2 * 60_000);
      await service.registrar(
        TRANSPORTADORA,
        COLETA,
        dto({ registradaEm: dois.toISOString() }),
      );
      expect(linha.registradaEm.getTime()).toBe(dois.getTime());

      linha = null;
      const antes = Date.now();
      await service.registrar(TRANSPORTADORA, COLETA, dto());
      expect(linha.registradaEm.getTime()).toBeGreaterThanOrEqual(antes);
    });

    it('recusa leitura velha demais ou do futuro, em vez de mostrá-la como de agora', async () => {
      const velha = new Date(Date.now() - 11 * 60_000).toISOString();
      const futura = new Date(Date.now() + 5 * 60_000).toISOString();
      for (const registradaEm of [velha, futura]) {
        await expect(
          service.registrar(TRANSPORTADORA, COLETA, dto({ registradaEm })),
        ).rejects.toBeInstanceOf(BadRequestException);
      }
      expect(prisma.coletaPosicao.upsert).not.toHaveBeenCalled();
    });

    it('sem precisão, grava nulo', async () => {
      await service.registrar(
        TRANSPORTADORA,
        COLETA,
        dto({ precisaoM: undefined }),
      );
      expect(linha.precisaoM).toBeNull();
    });

    it('a varredura que falha não derruba o envio', async () => {
      prisma.coletaPosicao.deleteMany.mockRejectedValue(new Error('banco'));
      await expect(
        service.registrar(TRANSPORTADORA, COLETA, dto()),
      ).resolves.toEqual({ gravada: true });
    });
  });

  // -----------------------------------------------------------------
  // Ver
  // -----------------------------------------------------------------

  describe('consultar', () => {
    const recente = () => ({
      coletaId: COLETA,
      transportadoraId: TRANSPORTADORA,
      latitude: -22.9,
      longitude: -47.06,
      precisaoM: 9,
      registradaEm: new Date(),
      atualizadoEm: new Date(),
    });

    it('o comprador vê a posição, e a própria transportadora também', async () => {
      linha = recente();

      for (const quem of [COMPRADOR, TRANSPORTADORA]) {
        const r = await service.consultar(quem, COLETA);
        expect(r).toMatchObject({
          compartilhando: true,
          latitude: -22.9,
          longitude: -47.06,
          precisaoM: 9,
          desatualizada: false,
        });
      }
    });

    it('o vendedor não vê: a carga já não é dele', async () => {
      linha = recente();
      await expect(
        service.consultar(VENDEDOR, COLETA),
      ).rejects.toBeInstanceOf(ForbiddenException);
    });

    it('quem não participa recebe 403, sem saber se a coleta tem posição', async () => {
      await expect(service.consultar(999, COLETA)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('sem posição, a resposta é "não está compartilhando" (e não um erro)', async () => {
      const r = await service.consultar(COMPRADOR, COLETA);
      expect(r).toEqual({ compartilhando: false });
    });

    it('fora de trânsito não há posição, e a linha esquecida é apagada', async () => {
      linha = recente();
      coletaAtual = coleta({ status: 'finalizada' });

      const r = await service.consultar(COMPRADOR, COLETA);

      expect(r).toEqual({ compartilhando: false });
      expect(prisma.coletaPosicao.deleteMany).toHaveBeenCalled();
      expect(linha).toBeNull();
    });

    it('posição de outra transportadora (a anterior foi recusada) não é mostrada e é apagada', async () => {
      linha = { ...recente(), transportadoraId: 99 };

      const r = await service.consultar(COMPRADOR, COLETA);

      expect(r).toEqual({ compartilhando: false });
      expect(prisma.coletaPosicao.deleteMany).toHaveBeenCalledWith({
        where: { coletaId: COLETA },
      });
    });

    it('sem posição nova por muito tempo, avisa que está desatualizada', async () => {
      linha = {
        ...recente(),
        atualizadoEm: new Date(Date.now() - VALIDADE_MS - 1000),
      };

      const r = await service.consultar(COMPRADOR, COLETA);

      expect(r).toMatchObject({ compartilhando: true, desatualizada: true });
    });
  });

  // -----------------------------------------------------------------
  // Parar
  // -----------------------------------------------------------------

  describe('parar', () => {
    it('apaga a posição na hora e registra na trilha', async () => {
      linha = { coletaId: COLETA };

      const r = await service.parar(TRANSPORTADORA, COLETA, {
        ip: '1.2.3.4',
        userAgent: 'app',
      });

      expect(r).toEqual({ ok: true });
      expect(linha).toBeNull();
      expect(auditoria.registrar).toHaveBeenCalledWith(
        expect.objectContaining({
          usuarioId: TRANSPORTADORA,
          acao: 'deletar',
          entidade: 'posicao_coleta',
          entidadeId: COLETA,
        }),
      );
    });

    it('parar o que já parou não é erro e não suja a trilha', async () => {
      const r = await service.parar(TRANSPORTADORA, COLETA);

      expect(r).toEqual({ ok: true });
      expect(auditoria.registrar).not.toHaveBeenCalled();
    });

    it('só a transportadora desta coleta para', async () => {
      linha = { coletaId: COLETA };
      for (const quem of [COMPRADOR, VENDEDOR, 999]) {
        await expect(service.parar(quem, COLETA)).rejects.toBeInstanceOf(
          ForbiddenException,
        );
      }
      expect(linha).not.toBeNull();
    });

    it('coleta que não existe é 404', async () => {
      coletaAtual = null;
      await expect(
        service.parar(TRANSPORTADORA, COLETA),
      ).rejects.toBeInstanceOf(NotFoundException);
    });
  });

  // -----------------------------------------------------------------
  // A varredura
  // -----------------------------------------------------------------

  describe('varrer', () => {
    it('apaga a posição de toda coleta que não está em trânsito', async () => {
      await service.varrer();

      expect(prisma.coletaPosicao.deleteMany).toHaveBeenCalledWith({
        where: { coleta: { is: { status: { not: 'em_transito' } } } },
      });
    });

    it('nunca lança', async () => {
      prisma.coletaPosicao.deleteMany.mockRejectedValue(new Error('banco'));
      await expect(service.varrer()).resolves.toBeUndefined();
    });
  });
});

describe('PosicaoController', () => {
  const reflector = new Reflector();
  const papeis = (metodo: keyof PosicaoController) =>
    reflector.get<string[] | undefined>(
      ROLES_KEY,
      PosicaoController.prototype[metodo],
    );

  it('enviar e parar exigem o papel de transportadora; ver não exige papel', () => {
    expect(papeis('registrar')).toEqual(['transportadora']);
    expect(papeis('parar')).toEqual(['transportadora']);
    // Ver é do comprador ou da transportadora: quem decide é o serviço, pela
    // coleta, e não o papel da conta.
    expect(papeis('consultar')).toBeUndefined();
  });
});
