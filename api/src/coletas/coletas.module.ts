import { Module } from '@nestjs/common';
import { ColetasController } from './coletas.controller.js';
import { ColetasService } from './coletas.service.js';

@Module({
  controllers: [ColetasController],
  providers: [ColetasService],
  exports: [ColetasService],
})
export class ColetasModule {}
