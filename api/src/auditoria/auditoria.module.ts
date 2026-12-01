import { Global, Module } from '@nestjs/common';
import { AuditoriaService } from './auditoria.service';

/**
 * A trilha de auditoria (RNF14).
 *
 * `@Global`, como o PrismaModule, porque qualquer módulo pode precisar
 * registrar uma ação e exigir `imports: [AuditoriaModule]` em todos eles é o
 * tipo de burocracia que faz alguém esquecer — e a trilha esquecida é a que
 * ninguém nota.
 *
 * SEM array `imports`: o acesso ao banco vem do PrismaModule, que também é
 * global. Um módulo que não importa ninguém não fecha ciclo com ninguém.
 */
@Global()
@Module({
  providers: [AuditoriaService],
  exports: [AuditoriaService],
})
export class AuditoriaModule {}
