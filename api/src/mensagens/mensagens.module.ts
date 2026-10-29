import { Module } from '@nestjs/common';
import { MensagensController } from './mensagens.controller';
import { MensagensService } from './mensagens.service';
import { MensagensSistemaService } from './mensagens-sistema.service';
import { BloqueiosModule } from '../bloqueios/bloqueios.module';

/**
 * `MensagensSistemaService` é exportado para que pagamentos, transporte,
 * documentos e compras consigam escrever o marco da transação na conversa.
 *
 * Exportar o serviço de sistema, e não o MensagensService inteiro, é
 * deliberado: quem dispara evento não deve enxergar `create` nem
 * `findByColeta`. O único método que sai daqui para fora não lança e não
 * devolve nada, então nenhum desses módulos consegue, por acidente, fazer o
 * chat derrubar um pagamento.
 */
@Module({
  // O chat esconde de quem bloqueou o que a pessoa bloqueada escreve.
  imports: [BloqueiosModule],
  controllers: [MensagensController],
  providers: [MensagensService, MensagensSistemaService],
  exports: [MensagensService, MensagensSistemaService],
})
export class MensagensModule {}
