import { Module, forwardRef } from '@nestjs/common';
import { PagamentosController } from './pagamentos.controller';
import { PagamentosService } from './pagamentos.service';
import { PROVEDOR_PAGAMENTO } from './provedores/provedor-pagamento';
import { ProvedorSimulado } from './provedores/provedor-simulado';
import { ComprasModule } from '../compras/compras.module';

@Module({
  imports: [
    // forwardRef porque os dois módulos dependem um do outro: a entrada em
    // custódia manda registrar a comissão e abrir o card de transporte, e a
    // confirmação do recebimento manda liberar o pagamento.
    forwardRef(() => ComprasModule),
  ],
  controllers: [PagamentosController],
  providers: [
    PagamentosService,
    // Este é o ponto de troca do provedor.
    //
    // O serviço só conhece a interface `ProvedorPagamento`; quem escolhe o
    // adaptador é esta linha. Contratar um provedor de verdade é trocar o
    // `useClass` aqui, e o aviso de simulação some da tela sozinho porque ele
    // vem do provedor, não de constante do serviço.
    { provide: PROVEDOR_PAGAMENTO, useClass: ProvedorSimulado },
  ],
  exports: [PagamentosService],
})
export class PagamentosModule {}
