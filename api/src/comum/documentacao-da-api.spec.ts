import { readFileSync } from 'fs';
import { join } from 'path';
import { RequestMethod } from '@nestjs/common';
import {
  GUARDS_METADATA,
  METHOD_METADATA,
  PATH_METADATA,
} from '@nestjs/common/constants';
import { MetadataScanner, ModulesContainer } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { Test } from '@nestjs/testing';
// Sem `esModuleInterop` no tsconfig, o `import request from` vira `undefined`.
import request = require('supertest');
import { AppModule } from '../app.module';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.service';
import { confiarNoProxyDaRender } from './proxy-confiavel';
import { publicarDocumentacao, versaoDaApi } from './documentacao-da-api';

/**
 * As rotas fora do escopo do produto: continuam no código, mas não na
 * documentação. Recuperação de senha por código e negociação do preço do
 * frete.
 */
const FORA_DA_DOCUMENTACAO = [
  'post /api/auth/forgot-password',
  'post /api/auth/verify-code',
  'post /api/auth/reset-password',
  'post /api/transporte/{propostaId}/proposta-preco',
  'patch /api/transporte/{propostaId}/aceitar-proposta',
  'patch /api/transporte/{propostaId}/recusar-proposta',
];

interface Rota {
  chave: string;
  pedeLogin: boolean;
}

/** `:id` vira `{id}`, como no OpenAPI, e as barras são acertadas. */
function caminhoOpenApi(...partes: (string | undefined)[]): string {
  const juntas = partes
    .flatMap((p) => (p ?? '').split('/'))
    .filter((p) => p.length > 0)
    .map((p) => (p.startsWith(':') ? `{${p.slice(1)}}` : p));
  return `/${juntas.join('/')}`;
}

/**
 * Todas as rotas registradas na aplicação, lidas dos próprios controllers —
 * e não do documento —, com a informação de se pedem login (JwtAuthGuard na
 * classe ou na rota).
 */
function rotasDaAplicacao(app: NestExpressApplication): Rota[] {
  const scanner = new MetadataScanner();
  const rotas: Rota[] = [];
  for (const modulo of app.get(ModulesContainer).values()) {
    for (const { metatype } of modulo.controllers.values()) {
      if (!metatype) continue;
      const base = Reflect.getMetadata(PATH_METADATA, metatype) as string;
      const guardsDaClasse: unknown[] =
        Reflect.getMetadata(GUARDS_METADATA, metatype) ?? [];
      const prototipo = (metatype as { prototype: object }).prototype;
      for (const nome of scanner.getAllMethodNames(prototipo)) {
        const handler = (prototipo as Record<string, unknown>)[nome] as object;
        const metodo = Reflect.getMetadata(METHOD_METADATA, handler) as
          | RequestMethod
          | undefined;
        if (metodo === undefined) continue;
        const caminho = Reflect.getMetadata(PATH_METADATA, handler) as string;
        const guards: unknown[] = [
          ...guardsDaClasse,
          ...(Reflect.getMetadata(GUARDS_METADATA, handler) ?? []),
        ];
        rotas.push({
          chave: `${RequestMethod[metodo].toLowerCase()} ${caminhoOpenApi('api', base, caminho)}`,
          pedeLogin: guards.includes(JwtAuthGuard),
        });
      }
    }
  }
  return rotas;
}

/**
 * A documentação interativa (Swagger), montada sobre a aplicação inteira —
 * o mesmo `AppModule` e a mesma ordem de `main.ts` —, com o banco trocado por
 * um dublê: montar o documento não consulta nada.
 *
 * Aqui o plugin do Swagger não roda (ele entra no `nest build`, não no
 * ts-jest), então os campos dos DTOs não aparecem; o que se confere é o
 * endereço da página, as rotas, o cadeado de login e as rotas escondidas.
 */
describe('Documentação da API (Swagger) em /api/docs', () => {
  let app: NestExpressApplication;
  let documento: any;
  let rotas: Rota[];

  beforeAll(async () => {
    const mod = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(PrismaService)
      .useValue({ $disconnect: async () => undefined })
      .compile();

    app = mod.createNestApplication<NestExpressApplication>({ logger: false });
    confiarNoProxyDaRender(app);
    app.setGlobalPrefix('api');
    publicarDocumentacao(app);
    await app.init();

    const r = await request(app.getHttpServer()).get('/api/docs-json');
    expect(r.status).toBe(200);
    documento = r.body;
    rotas = rotasDaAplicacao(app);
  });

  afterAll(async () => {
    await app?.close();
  });

  const operacoes = (): { chave: string; operacao: any }[] =>
    Object.entries(
      documento.paths as Record<string, Record<string, any>>,
    ).flatMap(([caminho, metodos]) =>
      Object.entries(metodos).map(([metodo, operacao]) => ({
        chave: `${metodo} ${caminho}`,
        operacao,
      })),
    );

  it('a página abre em /api/docs, sem login', async () => {
    const r = await request(app.getHttpServer()).get('/api/docs');
    expect(r.status).toBe(200);
    expect(r.headers['content-type']).toContain('text/html');
    expect(r.text).toContain('API Rota Verde');
  });

  it('o JSON fica em /api/docs-json, e não há outros endereços', async () => {
    expect(documento.openapi).toMatch(/^3\./);
    expect(
      (await request(app.getHttpServer()).get('/api/docs-yaml')).status,
    ).toBe(404);
    // O prefixo não é aplicado duas vezes.
    expect(
      (await request(app.getHttpServer()).get('/api/api/docs')).status,
    ).toBe(404);
  });

  it('título, versão do package.json e login por token (Bearer JWT)', () => {
    const pacote = JSON.parse(
      readFileSync(join(__dirname, '..', '..', 'package.json'), 'utf8'),
    );
    expect(documento.info.title).toBe('API Rota Verde');
    expect(documento.info.version).toBe(pacote.version);
    expect(versaoDaApi()).toBe(pacote.version);
    expect(documento.info.description).toContain('POST /api/auth/login');
    expect(documento.components.securitySchemes.bearer).toMatchObject({
      type: 'http',
      scheme: 'bearer',
      bearerFormat: 'JWT',
    });
  });

  it('documenta todas as rotas da API, menos as fora do escopo', () => {
    const doDocumento = operacoes()
      .map((o) => o.chave)
      .sort();
    const registradas = rotas.map((r) => r.chave);

    for (const fora of FORA_DA_DOCUMENTACAO) {
      expect(registradas).toContain(fora); // continua no código...
      expect(doDocumento).not.toContain(fora); // ...mas não na documentação.
    }
    expect(doDocumento).toEqual(
      registradas.filter((r) => !FORA_DA_DOCUMENTACAO.includes(r)).sort(),
    );
    // O número em si, para a mudança aparecer no diff do teste quando uma
    // rota entrar ou sair.
    expect(registradas).toHaveLength(88);
    expect(doDocumento).toHaveLength(82);
  });

  it('todas as rotas saem com o prefixo /api', () => {
    for (const caminho of Object.keys(documento.paths)) {
      expect(caminho.startsWith('/api')).toBe(true);
    }
  });

  it('o cadeado de login aparece exatamente nas rotas que pedem token', () => {
    const porChave = new Map(operacoes().map((o) => [o.chave, o.operacao]));
    for (const rota of rotas) {
      const operacao = porChave.get(rota.chave);
      if (!operacao) continue; // as fora do escopo
      const temCadeado = (operacao.security ?? []).some(
        (s: Record<string, unknown>) => 'bearer' in s,
      );
      expect({ rota: rota.chave, cadeado: temCadeado }).toEqual({
        rota: rota.chave,
        cadeado: rota.pedeLogin,
      });
    }
    expect(porChave.get('post /api/auth/login').security).toBeUndefined();
    expect(porChave.get('patch /api/auth/senha').security).toEqual([
      { bearer: [] },
    ]);
  });

  it('toda rota tem um grupo com nome em português (nada cai em "default")', () => {
    for (const { chave, operacao } of operacoes()) {
      expect({ chave, tags: operacao.tags?.length ?? 0 }).toEqual({
        chave,
        tags: 1,
      });
    }
    const grupos = new Set(operacoes().flatMap((o) => o.operacao.tags));
    expect(grupos).toContain('Acesso');
    expect(grupos).toContain('Transporte');
    expect(grupos).not.toContain('default');
  });
});
