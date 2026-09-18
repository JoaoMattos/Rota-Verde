import { Module, forwardRef } from '@nestjs/common';
import { ComprasController } from './compras.controller';
import { ComprasService } from './compras.service';
import { NotificacoesModule } from '../notificacoes/notificacoes.module';
import { PagamentosModule } from '../pagamentos/pagamentos.module';

@Module({
  imports: [
    NotificacoesModule,
    // forwardRef porque os dois módulos dependem um do outro: compras libera o
    // pagamento quando o comprador confirma o recebimento, e pagamentos manda
    // criar o card de transporte quando o valor entra em custódia. Sem isto o
    // Nest não consegue resolver a ordem de instanciação.
    forwardRef(() => PagamentosModule),
  ],
  controllers: [ComprasController],
  providers: [ComprasService],
  exports: [ComprasService],
})
export class ComprasModule {}
