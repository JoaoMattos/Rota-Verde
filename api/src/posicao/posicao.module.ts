import { Module } from '@nestjs/common';
import { PosicaoController } from './posicao.controller';
import { PosicaoService } from './posicao.service';

// Sem `imports`: o Prisma e a trilha de auditoria são módulos globais.
@Module({
  controllers: [PosicaoController],
  providers: [PosicaoService],
  exports: [PosicaoService],
})
export class PosicaoModule {}
