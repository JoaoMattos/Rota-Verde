import { Module } from '@nestjs/common';
import { PreferenciasController } from './preferencias.controller';
import { PreferenciasService } from './preferencias.service';

/**
 * As preferências da conta (issue #31).
 *
 * SEM array `imports`, como NotificacoesModule e MensagensModule: o acesso ao
 * banco vem de PrismaModule, que é `@Global`, e o guard é uma classe
 * importada direto, não um provider que precise de módulo.
 *
 * Isso é uma propriedade e não um acaso — um módulo que não importa ninguém
 * não pode fechar ciclo com ninguém, e é o que permite que outros o importem
 * sem `forwardRef`. Quem for acrescentar um `imports` aqui um dia está
 * gastando essa garantia.
 *
 * Este módulo precisa estar registrado em app.module.ts. Sem isso as duas
 * rotas simplesmente não existem, e nada quebra na compilação — é o mesmo
 * acidente que app.module.spec.ts já pegou com o módulo de documentos.
 */
@Module({
  controllers: [PreferenciasController],
  providers: [PreferenciasService],
  exports: [PreferenciasService],
})
export class PreferenciasModule {}
