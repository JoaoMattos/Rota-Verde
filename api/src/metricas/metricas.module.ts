import { Global, Module } from '@nestjs/common';
import { MetricasService } from './metricas.service';
import { RegistroRequisicoesService } from './registro-requisicoes.service';
import { RegistroNavegadorService } from './registro-navegador.service';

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
  // RegistroRequisicoesService grava em `log_requisicao`; vive aqui porque
  // quem o alimenta é o mesmo middleware das medidas. RegistroNavegadorService
  // grava em `log_navegador`: quem escreve é a rota pública de
  // LogsNavegadorModule e quem lê é o painel, então também é global.
  providers: [MetricasService, RegistroRequisicoesService, RegistroNavegadorService],
  exports: [MetricasService, RegistroRequisicoesService, RegistroNavegadorService],
})
export class MetricasModule {}
