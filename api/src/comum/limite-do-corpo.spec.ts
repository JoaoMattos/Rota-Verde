import { Body, Controller, INestApplication, Post } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import type { NestExpressApplication } from '@nestjs/platform-express';
// Sem `esModuleInterop` no tsconfig, o `import request from` vira `undefined`.
import request = require('supertest');
import { aplicarLimiteDoCorpo, LIMITE_DO_CORPO_BYTES } from './limite-do-corpo';

@Controller('eco')
class EcoController {
  @Post()
  eco(@Body() corpo: { texto?: string }) {
    return { recebido: corpo?.texto?.length ?? 0 };
  }
}

/**
 * A foto chega ao serviço em vez de morrer num 413 do Express. Sem o teto, o
 * JSON padrão é de 100 KB, e uma foto de celular reduzida já passa disso.
 */
describe('limite do corpo da requisição', () => {
  let app: INestApplication;

  const subir = async (comLimite: boolean) => {
    const mod = await Test.createTestingModule({
      controllers: [EcoController],
    }).compile();
    // Sem log: o 413 esperado sairia no console como erro.
    const nest = mod.createNestApplication<NestExpressApplication>({ logger: false });
    if (comLimite) aplicarLimiteDoCorpo(nest);
    await nest.init();
    return nest;
  };

  afterEach(async () => {
    await app?.close();
  });

  it('o teto cabe cinco fotos de 2 MB em base64, e não passa de 15 MB', () => {
    expect(LIMITE_DO_CORPO_BYTES).toBeGreaterThan(5 * 2_796_204);
    expect(LIMITE_DO_CORPO_BYTES).toBeLessThan(15 * 1024 * 1024);
  });

  it('sem o teto, uma foto de 300 KB já volta 413 (o que acontecia antes)', async () => {
    app = await subir(false);
    const r = await request(app.getHttpServer())
      .post('/eco')
      .send({ texto: 'A'.repeat(300 * 1024) });
    expect(r.status).toBe(413);
  });

  it('com o teto, um anúncio com fotos grandes chega ao controller', async () => {
    app = await subir(true);
    const tamanho = 3 * 2_796_204;
    const r = await request(app.getHttpServer())
      .post('/eco')
      .send({ texto: 'A'.repeat(tamanho) });
    expect(r.status).toBe(201);
    expect(r.body.recebido).toBe(tamanho);
  });

  it('acima do teto, continua recusando', async () => {
    app = await subir(true);
    const r = await request(app.getHttpServer())
      .post('/eco')
      .send({ texto: 'A'.repeat(LIMITE_DO_CORPO_BYTES + 1) });
    expect(r.status).toBe(413);
  });
});
