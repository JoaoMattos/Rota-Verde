import { Global, Module } from '@nestjs/common';
import { PedidosService } from './pedidos.service';

/**
 * Global pelo mesmo motivo de MetricasModule: quem alimenta os pedidos é o
 * middleware de requisições, registrado em main.ts fora de qualquer módulo,
 * e o painel lê a mesma instância.
 */
@Global()
@Module({
  providers: [PedidosService],
  exports: [PedidosService],
})
export class PedidosModule {}
