import { Controller, Get, Req } from '@nestjs/common';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { Test } from '@nestjs/testing';
import type { Request } from 'express';
// Sem `esModuleInterop` no tsconfig, o `import request from` vira `undefined`.
import request = require('supertest');
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import {
  PROXIES_CONFIAVEIS_PADRAO,
  confiarNoProxyDaRender,
  proxiesConfiaveis,
} from './proxy-confiavel';

describe('proxiesConfiaveis', () => {
  it('sem a variável, é um salto: o proxy da Render', () => {
    expect(PROXIES_CONFIAVEIS_PADRAO).toBe(1);
    expect(proxiesConfiaveis(undefined)).toBe(1);
    expect(proxiesConfiaveis('')).toBe(1);
  });

  it('aceita um número inteiro de saltos', () => {
    expect(proxiesConfiaveis('2')).toBe(2);
    expect(proxiesConfiaveis(' 3 ')).toBe(3);
    expect(proxiesConfiaveis('0')).toBe(0);
  });

  it('valor torto cai no padrão, e nunca vira "confiar em todos"', () => {
    // `true` faria o Express pegar o primeiro endereço da lista — o que o
    // cliente escreve. Nenhuma entrada pode levar a isso.
    for (const torto of ['true', 'abc', '-1', '1.5', '99']) {
      expect(proxiesConfiaveis(torto)).toBe(1);
    }
  });
});

@Controller()
class EcoDoIpController {
  @Get('ip')
  ip(@Req() req: Request) {
    return origemDaRequisicao(req);
  }
}

/**
 * O `req.ip` de verdade, numa aplicação montada como a de `main.ts`. O
 * supertest faz o papel do proxy da Render: fala direto com a API e manda o
 * `X-Forwarded-For` já com o endereço do visitante no fim da lista.
 */
describe('confiarNoProxyDaRender — o IP que a API enxerga', () => {
  let app: NestExpressApplication;
  const antes = process.env.PROXIES_CONFIAVEIS;

  beforeEach(async () => {
    delete process.env.PROXIES_CONFIAVEIS;
    const mod = await Test.createTestingModule({
      controllers: [EcoDoIpController],
    }).compile();
    app = mod.createNestApplication<NestExpressApplication>({ logger: false });
    confiarNoProxyDaRender(app);
    await app.init();
  });

  afterEach(async () => {
    await app.close();
    if (antes === undefined) delete process.env.PROXIES_CONFIAVEIS;
    else process.env.PROXIES_CONFIAVEIS = antes;
  });

  const ip = async (encaminhado?: string) => {
    const r = request(app.getHttpServer()).get('/ip');
    if (encaminhado !== undefined) r.set('X-Forwarded-For', encaminhado);
    return (await r).body.ip;
  };

  it('é o último endereço da lista, o que o proxy acrescentou', async () => {
    expect(await ip('177.1.2.3')).toBe('177.1.2.3');
    expect(await ip('6.6.6.6, 177.1.2.3')).toBe('177.1.2.3');
    expect(await ip('6.6.6.6, 7.7.7.7, 177.1.2.3')).toBe('177.1.2.3');
  });

  it('sem o cabeçalho, é o endereço da conexão', async () => {
    expect(await ip()).toMatch(/127\.0\.0\.1|::1/);
  });
});
