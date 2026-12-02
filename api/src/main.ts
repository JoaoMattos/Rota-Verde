import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import { AppModule } from './app.module';
import { MetricasService } from './metricas/metricas.service';
import { criarMiddlewareMetricas } from './metricas/metricas.middleware';
import { RegistroRequisicoesService } from './metricas/registro-requisicoes.service';
import { PedidosService } from './pedidos/pedidos.service';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { aplicarLimiteDoCorpo } from './comum/limite-do-corpo';
import {
  CacheDaListaDeAnuncios,
  criarMiddlewareDaLista,
} from './coletas/cache-da-lista';
import { confiarNoProxyDaRender } from './comum/proxy-confiavel';
import { publicarDocumentacao } from './comum/documentacao-da-api';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule);

  // Um salto de proxy (o da Render): o `req.ip` passa a ser o endereço que
  // ele viu, e não o que o cliente escreve no X-Forwarded-For. É o IP que o
  // limite de tentativas, a trilha e os registros leem (ver
  // `proxy-confiavel.ts`).
  confiarNoProxyDaRender(app);

  // Antes de tudo o que lê o corpo: sem isto vale o teto padrão de 100 KB do
  // Express, e foto nenhuma chega à validação (ver `limite-do-corpo.ts`).
  aplicarLimiteDoCorpo(app);

  app.enableCors({
    origin: true,
    credentials: true,
    // SEM ISTO O NOME DO ARQUIVO NAO CHEGA AO NAVEGADOR.
    //
    // `Content-Disposition` nao esta na lista segura do CORS: numa resposta
    // de outra origem — e o front esta em dev.rottaverde.com enquanto a API
    // esta na Render — `response.headers.get('Content-Disposition')` devolve
    // null mesmo com o cabecalho tendo sido enviado. O cliente caia no nome
    // de reserva e todo download saia como `documento-3.pdf`.
    //
    // O servidor mandava o nome certo desde sempre; o navegador e que nao
    // tinha permissao de le-lo. Descoberto em 20/09/2026.
    exposedHeaders: ['Content-Disposition'],
  });

  // Validação de entrada em todas as rotas.
  //
  // `whitelist` descarta campos não declarados no DTO em vez de recusar a
  // requisição, para não quebrar clientes que enviem campos a mais. Também
  // impede que um corpo carregue atributos inesperados até o Prisma.
  //
  // `transform` converte os tipos primitivos conforme a declaração do DTO,
  // necessário porque o corpo chega como JSON sem tipagem.
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true },
    }),
  );

  // Mede cada resposta (requisições, 5xx, duração) para o painel de
  // administração. Por `app.use` e não por módulo: ver o comentário de
  // `criarMiddlewareMetricas`.
  app.use(
    criarMiddlewareMetricas(
      app.get(MetricasService),
      app.get(RegistroRequisicoesService),
      app.get(PedidosService),
    ),
  );

  // Toda escrita que pode mexer num anúncio apaga o cache de GET /coletas ao
  // começar e ao terminar — é o que impede a lista de mostrar a quem acabou
  // de comprar ou publicar o estado de antes (ver `cache-da-lista.ts`).
  app.use(criarMiddlewareDaLista(app.get(CacheDaListaDeAnuncios)));

  app.setGlobalPrefix('api');

  // Documentação interativa em /api/docs (JSON em /api/docs-json). Depois do
  // prefixo, para as rotas saírem no documento com o `/api` na frente (ver
  // `documentacao-da-api.ts`).
  publicarDocumentacao(app);

  const port = process.env.PORT ?? 3000;
  await app.listen(port);
  console.log(`API rodando na porta ${port}`);
}
bootstrap();
