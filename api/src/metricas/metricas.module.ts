import { Global, Module } from '@nestjs/common';
import { MetricasService } from './metricas.service';

/**
 * As medidas da API, em memória (veja `MetricasService`).
 *
 * `@Global` porque quem escreve (o middleware do `main.ts`, a JwtStrategy) e
 * quem lê (o painel de administração) estão em módulos sem relação entre si,
 * e a instância TEM de ser a mesma: duas instâncias contariam separado e o
 * painel leria a vazia.
 *
 * SEM array `imports`, pelo mesmo motivo dos outros módulos-folha do projeto.
 */
@Global()
@Module({
  providers: [MetricasService],
  exports: [MetricasService],
})
export class MetricasModule {}
