import { Module } from '@nestjs/common';
import { ColetasController } from './coletas.controller';
import { ColetasService } from './coletas.service';
import { FreteModule } from '../frete/frete.module';
import { ComprasModule } from '../compras/compras.module';

@Module({
  // FreteModule: a criação do card congela a sugestão chamando o serviço direto.
  // ComprasModule: a expiração da compra passou a ter uma implementação só, a de
  // lá — este módulo mantinha uma cópia que já divergia dela.
  imports: [FreteModule, ComprasModule],
  controllers: [ColetasController],
  providers: [ColetasService],
  exports: [ColetasService],
})
export class ColetasModule {}
