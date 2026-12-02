import {
  CanActivate,
  ExecutionContext,
  INestApplication,
} from '@nestjs/common';
import { Test } from '@nestjs/testing';
// Sem `esModuleInterop` no tsconfig, o `import request from` vira `undefined`.
import request = require('supertest');
import { ColetasController } from './coletas.controller';
import { ColetasService } from './coletas.service';
import { CacheDaListaDeAnuncios, criarMiddlewareDaLista } from './cache-da-lista';
import { decodificarFoto } from './fotos-do-anuncio';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { JwtOpcionalGuard } from '../auth/jwt-opcional.guard';
import {
  bancoDeFotos,
  type MaterialNoBanco,
} from '../../test/fotos-no-banco-de-mentira';

/**
 * As rotas de coletas de ponta a ponta, pelo HTTP: o cache da lista com o
 * middleware de escritas de verdade, a rota da foto com os cabeçalhos de
 * cache, e a prova de recebimento só para quem participa.
 */

/** O guard de mentira: o usuário vem do cabeçalho `x-usuario`. */
class UsuarioDoCabecalho implements CanActivate {
  canActivate(contexto: ExecutionContext) {
    const req = contexto.switchToHttp().getRequest();
    const id = req.headers['x-usuario'];
    req.user = id ? { id: Number(id), roles: [] } : null;
    return true;
  }
}

/** Lê o corpo binário inteiro, como o navegador recebe a imagem. */
const binario = (res: any, pronto: (erro: Error | null, corpo: Buffer) => void) => {
  const partes: Buffer[] = [];
  res.on('data', (p: Buffer) => partes.push(p));
  res.on('end', () => pronto(null, Buffer.concat(partes)));
};

describe('ColetasController — pelo HTTP', () => {
  const FOTO = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
  const MINI = 'data:image/jpeg;base64,/9j/AAAA';
  const PROVA = ['data:image/jpeg;base64,/9j/PROVA'];
  const COMPRADOR = 20;

  let app: INestApplication;
  let linhas: any[];
  let materiais: MaterialNoBanco[];
  let prisma: any;
  let service: ColetasService;

  const coleta = (id: number, extra: any = {}) => ({
    id,
    ativo: true,
    status: 'disponivel',
    geradorId: 10,
    compradorId: null,
    transportadoraId: null,
    modeloPreco: 'fixo',
    precoSugerido: 100,
    precoFinal: null,
    precoFrete: 20,
    freteSugerido: 18,
    expiraEm: null,
    materiais: [{ id: id * 10, categoria: 'plastico', descricao: 'PET' }],
    disponibilidades: [{ tiposLogistica: ['retirada'] }],
    ...extra,
  });

  beforeEach(async () => {
    linhas = [coleta(1, { status: 'finalizada', compradorId: COMPRADOR })];
    materiais = [{ id: 10, coletaId: 1, fotos: [{ foto: FOTO, miniatura: MINI }] }];
    const banco = bancoDeFotos(materiais);
    prisma = {
      $queryRaw: banco.$queryRaw,
      coleta: {
        findMany: jest.fn(async ({ take }: any) => linhas.slice(0, take)),
        count: jest.fn(async () => linhas.length),
        findUnique: jest.fn(async ({ where, select }: any) => {
          const c = linhas.find((l) => l.id === where.id);
          if (!c) return null;
          if (select?.fotos) return { fotos: PROVA };
          if (select) return { id: c.id, ativo: c.ativo };
          return c;
        }),
      },
    };
    const cache = new CacheDaListaDeAnuncios();
    service = new ColetasService(
      prisma,
      {} as any,
      {} as any,
      { verificarExpiracao: jest.fn(async () => false) } as any,
      {} as any,
      {} as any,
      cache,
    );

    const mod = await Test.createTestingModule({
      controllers: [ColetasController],
      providers: [
        { provide: ColetasService, useValue: service },
        { provide: CacheDaListaDeAnuncios, useValue: cache },
      ],
    })
      .overrideGuard(JwtOpcionalGuard)
      .useClass(UsuarioDoCabecalho)
      .overrideGuard(JwtAuthGuard)
      .useClass(UsuarioDoCabecalho)
      .compile();

    app = mod.createNestApplication({ logger: false });
    app.use(criarMiddlewareDaLista(cache));
    app.setGlobalPrefix('api');
    await app.init();
  });

  afterEach(async () => {
    await app?.close();
  });

  describe('GET /coletas', () => {
    it('sai como JSON, com a miniatura na capa e sem a foto inteira', async () => {
      const r = await request(app.getHttpServer()).get('/api/coletas');

      expect(r.status).toBe(200);
      expect(r.headers['content-type']).toMatch(/^application\/json/);
      expect(r.body.data[0].materiais[0].fotos).toEqual([MINI]);
      expect(r.body.data[0].totalDeFotos).toBe(1);
      expect(r.text).not.toContain(FOTO);
      expect(r.body.meta).toEqual({ total: 1, page: 1, limit: 20, totalPages: 1 });
    });

    it('a mesma página pedida de novo vem do cache, sem consulta', async () => {
      await request(app.getHttpServer()).get('/api/coletas?limit=100');
      await request(app.getHttpServer()).get('/api/coletas?limit=100');
      expect(prisma.coleta.findMany).toHaveBeenCalledTimes(1);

      await request(app.getHttpServer()).get('/api/coletas?limit=50');
      expect(prisma.coleta.findMany).toHaveBeenCalledTimes(2);
    });

    it('depois de uma escrita, quem lê de novo vê o que mudou', async () => {
      jest.spyOn(service, 'create').mockImplementation(async () => {
        linhas = [coleta(2), ...linhas];
        return { id: 2 } as any;
      });

      const antes = await request(app.getHttpServer()).get('/api/coletas');
      expect(antes.body.data.map((c: any) => c.id)).toEqual([1]);

      const criada = await request(app.getHttpServer())
        .post('/api/coletas')
        .set('x-usuario', '10')
        .send({});
      expect(criada.status).toBe(201);

      const depois = await request(app.getHttpServer()).get('/api/coletas');
      expect(depois.body.data.map((c: any) => c.id)).toEqual([2, 1]);
      expect(prisma.coleta.findMany).toHaveBeenCalledTimes(2);
    });

    it('o tamanho da página tem teto, e status inexistente volta 400', async () => {
      await request(app.getHttpServer()).get('/api/coletas?limit=5000');
      expect(prisma.coleta.findMany.mock.calls[0][0].take).toBe(100);

      const r = await request(app.getHttpServer()).get('/api/coletas?status=vendida');
      expect(r.status).toBe(400);
    });
  });

  describe('GET /coletas/:id/fotos/:indice', () => {
    const pedir = (caminho: string) =>
      request(app.getHttpServer()).get(caminho).buffer(true).parse(binario);

    it('devolve a imagem, com o tipo certo e cache de uma semana', async () => {
      const r = await pedir('/api/coletas/1/fotos/0');

      expect(r.status).toBe(200);
      expect(r.headers['content-type']).toBe('image/jpeg');
      expect(r.headers['cache-control']).toBe('public, max-age=604800');
      expect(r.headers['x-content-type-options']).toBe('nosniff');
      expect(r.headers.etag).toMatch(/^"[A-Za-z0-9_-]+"$/);
      expect(r.body).toEqual(decodificarFoto(FOTO)!.bytes);
    });

    it('quem já tem a foto recebe 304, sem a imagem', async () => {
      const primeira = await pedir('/api/coletas/1/fotos/0');
      const segunda = await pedir('/api/coletas/1/fotos/0').set(
        'If-None-Match',
        primeira.headers.etag,
      );

      expect(segunda.status).toBe(304);
      expect(segunda.body.length ?? 0).toBe(0);
    });

    it('404 para foto que não existe, 400 para índice que não é número', async () => {
      expect((await pedir('/api/coletas/1/fotos/3')).status).toBe(404);
      expect((await pedir('/api/coletas/9/fotos/0')).status).toBe(404);
      expect((await pedir('/api/coletas/1/fotos/abc')).status).toBe(400);
    });
  });

  describe('GET /coletas/:id', () => {
    it('para o visitante, sem a prova de recebimento', async () => {
      const r = await request(app.getHttpServer()).get('/api/coletas/1');

      expect(r.status).toBe(200);
      expect(r.body).not.toHaveProperty('fotos');
      expect(r.body.materiais[0].fotos).toEqual([
        { miniatura: MINI, url: '/coletas/1/fotos/0' },
      ]);
    });

    it('para o comprador da coleta, com a prova de recebimento', async () => {
      const r = await request(app.getHttpServer())
        .get('/api/coletas/1')
        .set('x-usuario', String(COMPRADOR));

      expect(r.body.fotos).toEqual(PROVA);
    });

    it('para outra conta, sem a prova', async () => {
      const r = await request(app.getHttpServer()).get('/api/coletas/1').set('x-usuario', '99');
      expect(r.body).not.toHaveProperty('fotos');
    });
  });
});
