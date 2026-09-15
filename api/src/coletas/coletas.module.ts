import { Module } from '@nestjs/common';
import { ColetasController } from './coletas.controller';
import { ColetasService } from './coletas.service';
import { FreteModule } from '../frete/frete.module';
import { ComprasModule } from '../compras/compras.module';
import { PagamentosModule } from '../pagamentos/pagamentos.module';

@Module({
  // FreteModule: a criação do card congela a sugestão chamando o serviço direto.
  // ComprasModule: a expiração da compra passou a ter uma implementação só, a de
  // lá — este módulo mantinha uma cópia que já divergia dela.
  // PagamentosModule: iniciar a entrega e cancelar a coleta passaram a depender
  // do pagamento. Sem ele, o vendedor punha a carga na rua antes de o comprador
  // pagar, e cancelar uma coleta paga deixava o dinheiro preso em custódia.
  //
  // Import direto, sem forwardRef: pagamentos não depende de coletas, então não
  // há ciclo aqui. Usar forwardRef onde não é preciso esconde o ciclo de verdade
  // quando ele aparece.
  imports: [FreteModule, ComprasModule, PagamentosModule],
  controllers: [ColetasController],
  providers: [ColetasService],
  exports: [ColetasService],
})
export class ColetasModule {}
