import { Module } from '@nestjs/common';
import { FreteController } from './frete.controller';
import { FreteService } from './frete.service';

/**
 * Exporta o serviço porque a criação da coleta precisa da mesma sugestão para
 * gravar `freteSugerido`. Ela chama o método direto, sem passar por HTTP: são
 * duas leituras da mesma fórmula, e uma segunda implementação seria uma segunda
 * verdade livre para divergir da que fica congelada no card.
 */
@Module({
  controllers: [FreteController],
  providers: [FreteService],
  exports: [FreteService],
})
export class FreteModule {}
