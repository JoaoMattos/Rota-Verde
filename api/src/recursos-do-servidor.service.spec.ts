import { Test } from '@nestjs/testing';
import { RecursosDoServidorService } from './recursos-do-servidor.service';
import { BloqueiosService } from './bloqueios/bloqueios.service';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { PrismaService } from './prisma/prisma.service';
import { GeocodingService } from './geocoding/geocoding.service';

/**
 * O que o servidor anuncia no `GET /health`. O aplicativo só liga cada parte
 * quando lê `true` aqui, então um `true` mentiroso liga uma tela que chama uma
 * rota que não funciona.
 */
describe('RecursosDoServidorService', () => {
  const bloqueios = { disponivel: jest.fn() };
  let service: RecursosDoServidorService;

  const ambienteAntes = {
    desligados: process.env.APP_RECURSOS_DESLIGADOS,
    minima: process.env.APP_VERSAO_MINIMA,
  };

  beforeEach(async () => {
    jest.resetAllMocks();
    delete process.env.APP_RECURSOS_DESLIGADOS;
    delete process.env.APP_VERSAO_MINIMA;
    bloqueios.disponivel.mockResolvedValue(true);

    const mod = await Test.createTestingModule({
      providers: [
        RecursosDoServidorService,
        { provide: BloqueiosService, useValue: bloqueios },
      ],
    }).compile();
    service = mod.get(RecursosDoServidorService);
  });

  afterAll(() => {
    const volta = (nome: string, valor?: string) => {
      if (valor === undefined) delete process.env[nome];
      else process.env[nome] = valor;
    };
    volta('APP_RECURSOS_DESLIGADOS', ambienteAntes.desligados);
    volta('APP_VERSAO_MINIMA', ambienteAntes.minima);
  });

  describe('anunciar', () => {
    it('anuncia os três recursos do contrato', async () => {
      await expect(service.anunciar()).resolves.toEqual({
        exclusaoDeConta: true,
        bloqueio: true,
        exportacaoDeDados: true,
      });
    });

    it('o bloqueio só é anunciado depois de a migração rodar', async () => {
      bloqueios.disponivel.mockResolvedValue(false);

      await expect(service.anunciar()).resolves.toEqual({
        exclusaoDeConta: true,
        bloqueio: false,
        exportacaoDeDados: true,
      });
    });

    it('APP_RECURSOS_DESLIGADOS tira um recurso do anúncio sem mexer no código', async () => {
      process.env.APP_RECURSOS_DESLIGADOS = 'exclusaoDeConta, bloqueio';

      await expect(service.anunciar()).resolves.toEqual({
        exclusaoDeConta: false,
        bloqueio: false,
        exportacaoDeDados: true,
      });
    });

    it('nome desconhecido no interruptor não inventa recurso', async () => {
      process.env.APP_RECURSOS_DESLIGADOS = 'naoExiste';

      const r = await service.anunciar();

      expect(Object.keys(r).sort()).toEqual([
        'bloqueio',
        'exclusaoDeConta',
        'exportacaoDeDados',
      ]);
    });
  });

  describe('app (versão mínima)', () => {
    it('sem a variável, nenhuma versão é barrada', () => {
      expect(service.app()).toBeUndefined();
    });

    it('anuncia a versão mínima quando é três números', () => {
      process.env.APP_VERSAO_MINIMA = ' 1.2.0 ';
      expect(service.app()).toEqual({ versaoMinima: '1.2.0' });
    });

    it.each(['1.2', 'v1.2.3', '1.2.3-beta', 'abc', ''])(
      'ignora o que não é versão (%p)',
      (valor) => {
        process.env.APP_VERSAO_MINIMA = valor;
        expect(service.app()).toBeUndefined();
      },
    );
  });
});

describe('AppController — GET /health', () => {
  const prisma = { $queryRaw: jest.fn() };
  const recursos = { anunciar: jest.fn(), app: jest.fn() };
  let controller: AppController;

  beforeEach(async () => {
    jest.resetAllMocks();
    prisma.$queryRaw.mockResolvedValue([{ 1: 1 }]);
    recursos.anunciar.mockResolvedValue({
      exclusaoDeConta: true,
      bloqueio: false,
      exportacaoDeDados: true,
    });
    recursos.app.mockReturnValue(undefined);

    const mod = await Test.createTestingModule({
      controllers: [AppController],
      providers: [
        { provide: AppService, useValue: {} },
        { provide: PrismaService, useValue: prisma },
        { provide: GeocodingService, useValue: {} },
        { provide: RecursosDoServidorService, useValue: recursos },
      ],
    }).compile();
    controller = mod.get(AppController);
  });

  it('traz o estado, o banco e os recursos', async () => {
    const r: any = await controller.health();

    expect(r).toMatchObject({
      status: 'ok',
      database: 'connected',
      recursos: {
        exclusaoDeConta: true,
        bloqueio: false,
        exportacaoDeDados: true,
      },
    });
    expect(r).not.toHaveProperty('app');
  });

  it('inclui app.versaoMinima só quando está configurada', async () => {
    recursos.app.mockReturnValue({ versaoMinima: '1.2.0' });

    const r: any = await controller.health();

    expect(r.app).toEqual({ versaoMinima: '1.2.0' });
  });

  it('com o banco fora do ar continua respondendo, degradado, sem vazar o erro', async () => {
    prisma.$queryRaw.mockRejectedValue(new Error('Access denied for user root@host'));

    const r: any = await controller.health();

    expect(r.status).toBe('degraded');
    expect(r.database).toBe('error');
    expect(r.recursos).toBeDefined();
    expect(JSON.stringify(r)).not.toContain('Access denied');
  });
});
