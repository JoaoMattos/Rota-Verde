import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { LogsNavegadorController } from './logs-navegador.controller';

/**
 * A rota pública POST /api/logs/navegador.
 *
 * Importa AuthModule só pelo JwtService (exportado por ele), para saber quem
 * estava logado quando o erro aconteceu. O serviço que grava vem do
 * MetricasModule, que é global. Ninguém importa este módulo além do
 * app.module.ts — esquecê-lo lá tira a rota da API sem quebrar compilação.
 */
@Module({
  imports: [AuthModule],
  controllers: [LogsNavegadorController],
})
export class LogsNavegadorModule {}
