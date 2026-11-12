import { Module, forwardRef } from '@nestjs/common';
import { PagamentosController } from './pagamentos.controller';
import { PagamentosService } from './pagamentos.service';
import { PROVEDOR_PAGAMENTO } from './provedores/provedor-pagamento';
import { ProvedorSimulado } from './provedores/provedor-simulado';
import { ComprasModule } from '../compras/compras.module';
import { DocumentosModule } from '../documentos/documentos.module';
import { MensagensModule } from '../mensagens/mensagens.module';
import { NotificacoesModule } from '../notificacoes/notificacoes.module';

@Module({
  imports: [
    // Entra por causa da issue #31: a criação de notificação deste serviço
    // passou a delegar para NotificacoesService, que consulta a preferência do
    // usuário antes de gravar.
    //
    // DIRETO, sem forwardRef, e a verificação foi feita: NotificacoesModule
    // NÃO TEM array `imports`. Não importa módulo nenhum, logo não pode fechar
    // ciclo com pagamentos — diferente de ComprasModule logo abaixo, que
    // importa PagamentosModule de volta e por isso precisa de forwardRef.
    NotificacoesModule,
    // forwardRef porque os dois módulos dependem um do outro: a entrada em
    // custódia manda registrar a comissão e abrir o card de transporte, e a
    // confirmação do recebimento manda liberar o pagamento.
    forwardRef(() => ComprasModule),
    // DocumentosModule entra DIRETO, sem forwardRef, e a diferença em relação
    // à linha de cima é o ponto: aqui não há ciclo.
    //
    // Documentos depende do Prisma e do provedor de emissão, e de mais nada —
    // não importa pagamentos, não injeta PagamentosService e não teria como:
    // um documento que não saiu não desfaz um pagamento que já aconteceu, e o
    // dia em que alguém escrever essa volta é o dia em que a emissão passa a
    // poder derrubar a cobrança do comprador.
    //
    // É o mesmo raciocínio já escrito em coletas.module.ts: forwardRef onde
    // não é preciso esconde o ciclo de verdade quando ele aparece. Se algum
    // dia isto aqui só compilar com forwardRef, a leitura correta não é
    // acrescentá-lo — é procurar a dependência de volta que alguém criou.
    DocumentosModule,
    // MensagensModule entra DIRETO, sem forwardRef, e a razao e a mais forte
    // que ha: ele NAO TEM array `imports`. Nao importa modulo nenhum, logo nao
    // pode fechar ciclo com este nem com qualquer outro. O que ele exporta e
    // apenas o MensagensSistemaService, cujo unico metodo nao lanca.
    //
    // E o mesmo criterio ja escrito em coletas.module.ts: usar forwardRef onde
    // nao e preciso esconde o ciclo de verdade no dia em que ele aparecer. Se
    // um dia este import so funcionar com forwardRef, a leitura certa nao e
    // acrescenta-lo — e procurar a dependencia de volta que alguem criou do
    // chat para este modulo.
    MensagensModule,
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
