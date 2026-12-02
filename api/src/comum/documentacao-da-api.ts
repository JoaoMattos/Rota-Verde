import { existsSync, readFileSync } from 'fs';
import { dirname, join } from 'path';
import type { INestApplication } from '@nestjs/common';
import { DocumentBuilder, OpenAPIObject, SwaggerModule } from '@nestjs/swagger';

/**
 * A DOCUMENTAÇÃO INTERATIVA DA API (Swagger / OpenAPI).
 *
 * A página fica em `/api/docs` e o documento em JSON em `/api/docs-json`,
 * abertos, sem login: a documentação não dá acesso a nada que a própria API
 * não dê, e as rotas que pedem login continuam pedindo — a página só ensina a
 * mandar o token (botão "Authorize", com o `access_token` do login).
 *
 * O caminho já traz o `api/` escrito: o `SwaggerModule.setup` NÃO aplica o
 * prefixo global de `main.ts` ao endereço da página (só aplicaria com
 * `useGlobalPrefix`), mas o documento gerado traz as rotas com ele, porque
 * `createDocument` lê o prefixo da aplicação. Por isso o documento tem de ser
 * montado DEPOIS do `setGlobalPrefix`.
 *
 * Os campos dos DTOs entram sozinhos, pelo plugin do Swagger no `nest build`
 * (`nest-cli.json`), que lê os tipos, os decorators do class-validator e os
 * comentários. As rotas fora do escopo do produto (recuperação de senha por
 * código e proposta de preço do frete) continuam no código, mas ficam fora da
 * documentação com `@ApiExcludeEndpoint()`.
 */
export const CAMINHO_DA_DOCUMENTACAO = 'api/docs';
export const CAMINHO_DO_DOCUMENTO_JSON = 'api/docs-json';

/**
 * A versão do `package.json` da API. O caminho até ele muda conforme quem
 * roda: `src/comum` nos testes (ts-jest), `dist/src/comum` depois do
 * `nest build`. Sobe as pastas até achar o arquivo, em vez de fixar um dos
 * dois. Sem arquivo legível, a documentação sai sem versão, mas sai.
 */
export function versaoDaApi(pastaInicial: string = __dirname): string {
  let pasta = pastaInicial;
  for (let i = 0; i < 5; i++) {
    const arquivo = join(pasta, 'package.json');
    if (existsSync(arquivo)) {
      try {
        const pacote = JSON.parse(readFileSync(arquivo, 'utf8')) as {
          version?: unknown;
        } | null;
        const versao = pacote?.version;
        if (typeof versao === 'string' && versao) return versao;
      } catch {
        // package.json ilegível: segue procurando acima, e no fim desiste.
      }
    }
    const acima = dirname(pasta);
    if (acima === pasta) break;
    pasta = acima;
  }
  return 'desconhecida';
}

/** Monta o documento OpenAPI com as rotas registradas na aplicação. */
export function montarDocumentoDaApi(app: INestApplication): OpenAPIObject {
  const configuracao = new DocumentBuilder()
    .setTitle('API Rota Verde')
    .setDescription(
      'Serviço do Rota Verde, que integra quem gera resíduos recicláveis, ' +
        'quem os compra e quem os transporta: anúncios de coleta, compra, ' +
        'pagamento, frete, transporte, mensagens e documentos da operação. ' +
        'As rotas com cadeado exigem login: entre por `POST /api/auth/login` ' +
        'e informe o `access_token` devolvido no botão "Authorize".',
    )
    .setVersion(versaoDaApi())
    .addBearerAuth({
      type: 'http',
      scheme: 'bearer',
      bearerFormat: 'JWT',
      description: 'O `access_token` devolvido por `POST /api/auth/login`.',
    })
    .build();
  return SwaggerModule.createDocument(app, configuracao);
}

/**
 * Publica a página e o JSON. Recebe a FUNÇÃO que monta o documento, e não o
 * documento: o `SwaggerModule` só a chama na primeira visita e guarda o
 * resultado, então quem não abre a documentação não paga por ela no tempo de
 * subida da API.
 *
 * Tem de ser chamado antes do `listen`, depois do `setGlobalPrefix`.
 */
export function publicarDocumentacao(app: INestApplication): void {
  SwaggerModule.setup(
    CAMINHO_DA_DOCUMENTACAO,
    app,
    () => montarDocumentoDaApi(app),
    {
      jsonDocumentUrl: CAMINHO_DO_DOCUMENTO_JSON,
      // Só a página e o JSON: o YAML seria uma terceira rota para o mesmo
      // conteúdo.
      raw: ['json'],
      customSiteTitle: 'API Rota Verde',
      swaggerOptions: {
        // O token informado no "Authorize" sobrevive a recarregar a página.
        persistAuthorization: true,
      },
    },
  );
}
