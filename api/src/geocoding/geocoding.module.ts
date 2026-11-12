import { Global, Module } from '@nestjs/common';
import { GeocodingService } from './geocoding.service';

/**
 * Global para que cadastro e criação de coleta usem a mesma instância — o
 * cache e o controle de intervalo entre chamadas só funcionam compartilhados.
 */
@Global()
@Module({
  providers: [GeocodingService],
  exports: [GeocodingService],
})
export class GeocodingModule {}
