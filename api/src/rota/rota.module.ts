import { Module } from '@nestjs/common';
import { RotaController } from './rota.controller';
import { RotaService } from './rota.service';

// Sem `imports`: o acesso ao banco vem do PrismaModule, que é `@Global`, e a
// rota do dia não chama nenhum outro serviço — só lê.
@Module({
  controllers: [RotaController],
  providers: [RotaService],
  exports: [RotaService],
})
export class RotaModule {}
