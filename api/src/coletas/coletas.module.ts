import { Module } from '@nestjs/common';
import { ColetasController } from './coletas.controller';
import { ColetasService } from './coletas.service';
import { FreteModule } from '../frete/frete.module';
import { ComprasModule } from '../compras/compras.module';
import { PagamentosModule } from '../pagamentos/pagamentos.module';
import { MensagensModule } from '../mensagens/mensagens.module';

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
  imports: [
    FreteModule,
    ComprasModule,
    PagamentosModule,
    // MensagensModule entra DIRETO, sem forwardRef, e a razao e a mais forte
    // que ha: ele NAO TEM array `imports`. Nao importa modulo nenhum, logo nao
    // pode fechar ciclo com este nem com qualquer outro. O que ele exporta e
    // apenas o MensagensSistemaService, cujo unico metodo nao lanca.
    //
    // E o mesmo criterio ja escrito em coletas.module.ts: usar forwardRef onde
    // nao e preciso esconde o ciclo de verdade no dia em que ele aparecer. Se
    // um dia este import so funcionar com forwardRef, a leitura certa nao e
    // acrescenta-lo — e procurar a dependencia de volta que alguem criou do
    // chat para este modulo.
    MensagensModule,
  ],
  controllers: [ColetasController],
  providers: [ColetasService],
  exports: [ColetasService],
})
export class ColetasModule {}
