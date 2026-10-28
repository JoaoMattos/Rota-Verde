import { Module, forwardRef } from '@nestjs/common';
import { ComprasController } from './compras.controller';
import { ComprasService } from './compras.service';
import { NotificacoesModule } from '../notificacoes/notificacoes.module';
import { PagamentosModule } from '../pagamentos/pagamentos.module';
import { MensagensModule } from '../mensagens/mensagens.module';

@Module({
  imports: [
    // Já estava aqui antes da issue #31, e agora é USADO: o
    // `criarNotificacao` privado deste serviço passou a delegar para
    // NotificacoesService, que consulta a preferência do usuário antes de
    // gravar.
    //
    // Continua DIRETO, sem forwardRef, e a verificação foi refeita:
    // NotificacoesModule não tem array `imports`, logo não pode fechar ciclo
    // com este nem com qualquer outro.
    NotificacoesModule,
    // forwardRef porque os dois módulos dependem um do outro: compras libera o
    // pagamento quando o comprador confirma o recebimento, e pagamentos manda
    // criar o card de transporte quando o valor entra em custódia. Sem isto o
    // Nest não consegue resolver a ordem de instanciação.
    forwardRef(() => PagamentosModule),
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
  controllers: [ComprasController],
  providers: [ComprasService],
  exports: [ComprasService],
})
export class ComprasModule {}
