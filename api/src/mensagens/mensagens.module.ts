import { Module } from '@nestjs/common';
import { MensagensController } from './mensagens.controller.js';
import { MensagensService } from './mensagens.service.js';

@Module({
  controllers: [MensagensController],
  providers: [MensagensService],
  exports: [MensagensService],
})
export class MensagensModule {}
