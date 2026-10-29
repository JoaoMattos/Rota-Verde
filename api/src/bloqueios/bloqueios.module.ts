import { Module } from '@nestjs/common';
import { BloqueiosController } from './bloqueios.controller';
import { BloqueiosService } from './bloqueios.service';

/**
 * Bloqueio de pessoas.
 *
 * SEM array `imports`: Prisma e Auditoria são módulos @Global. O serviço é
 * exportado porque o chat (MensagensModule), a exclusão de conta
 * (UsersModule) e o `/health` (AppModule) precisam dele.
 *
 * Precisa estar registrado em app.module.ts; sem isso as rotas de /bloqueios
 * não existem e nada quebra na compilação.
 */
@Module({
  controllers: [BloqueiosController],
  providers: [BloqueiosService],
  exports: [BloqueiosService],
})
export class BloqueiosModule {}
