import { Global, Module } from '@nestjs/common';
import { APP_INTERCEPTOR } from '@nestjs/core';
import { IdempotenciaInterceptor } from './idempotencia.interceptor';
import { IdempotenciaService } from './idempotencia.service';

/**
 * A chave de idempotência (`Idempotency-Key`) das rotas que escrevem.
 *
 * `@Global` porque o `AppController` (o `GET /health`, que conta ao aplicativo
 * se a chave funciona) a consulta, e o interceptor é registrado para a API
 * inteira. Sem `imports`: o banco vem do PrismaModule, que também é global.
 *
 * Esquecer este módulo no `app.module.ts` não quebra a compilação: o
 * aplicativo só deixa de enfileirar mensagens, porque o health não anuncia o
 * recurso.
 */
@Global()
@Module({
  providers: [
    IdempotenciaService,
    { provide: APP_INTERCEPTOR, useClass: IdempotenciaInterceptor },
  ],
  exports: [IdempotenciaService],
})
export class IdempotenciaModule {}
