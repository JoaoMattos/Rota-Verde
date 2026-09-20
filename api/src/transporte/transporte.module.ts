import { Module } from '@nestjs/common';
import { TransporteController } from './transporte.controller';
import { TransporteService } from './transporte.service';
import { MensagensModule } from '../mensagens/mensagens.module';

@Module({
  imports: [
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
  controllers: [TransporteController],
  providers: [TransporteService],
  exports: [TransporteService],
})
export class TransporteModule {}
