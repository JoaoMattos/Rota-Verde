import { Module } from '@nestjs/common';
import { DocumentosController } from './documentos.controller';
import { DocumentosService } from './documentos.service';
import { PrismaModule } from '../prisma/prisma.module';
import { MensagensModule } from '../mensagens/mensagens.module';
import { NotificacoesModule } from '../notificacoes/notificacoes.module';
import { PROVEDOR_DOCUMENTOS } from './provedores/provedor-documentos';
import { ProvedorDocumentosSimulado } from './provedores/provedor-simulado';

/**
 * O módulo dos documentos fiscais e ambientais da compra.
 *
 * Não há `forwardRef` com pagamentos aqui, ao contrário do que compras e
 * pagamentos precisam entre si: a dependência é de mão única. O pagamento
 * chama `emitirPorPagamento` quando o valor entra em custódia; a emissão não
 * chama pagamento nenhum de volta, e nem poderia — um documento que não saiu
 * não desfaz um pagamento que já aconteceu.
 */
@Module({
  // PrismaModule é `@Global`, então este import é redundante para o
  // funcionamento e proposital para a leitura: quem abre o módulo vê de onde
  // vem o acesso ao banco sem precisar saber que existe um módulo global.
  imports: [
    PrismaModule,
    // Entra por causa da issue #31: a criação de notificação deste serviço
    // passou a delegar para NotificacoesService, que consulta a preferência do
    // usuário antes de gravar.
    //
    // DIRETO, sem forwardRef, pela verificação mais simples que existe:
    // NotificacoesModule NÃO TEM array `imports`. Não importa módulo nenhum,
    // logo não pode fechar ciclo com este nem com qualquer outro.
    NotificacoesModule,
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
  controllers: [DocumentosController],
  providers: [
    DocumentosService,
    // Este é o ponto de troca do emissor.
    //
    // O serviço só conhece a interface `ProvedorDocumentos`; quem escolhe o
    // adaptador é esta linha. Ligar um emissor de verdade é trocar o
    // `useClass` aqui, e a faixa de simulação some da tela sozinha, porque
    // `simulado` e `aviso` vêm do provedor e não de constante do serviço.
    //
    // O padrão é o SIMULADO, e isso não é provisório por acidente:
    //
    //   - NF-e: a SEFAZ exige certificado digital ICP-Brasil A1 com o CNPJ do
    //     emitente, para assinar o XML e para o TLS mútuo. Homologação não
    //     dispensa nenhum dos dois. Não temos certificado.
    //   - MTR: Minas usa o MTR-MG da FEAM, não o SINIR. O webservice de
    //     homologação existe e não pede certificado, mas pede credencial
    //     (CNPJ + CPF + senha) de conta cadastrada. Não temos credencial.
    //
    // Trocar esta linha para `ProvedorOrgaosOficiais` sem resolver as duas
    // coisas acima não passa a emitir de verdade: aquele adaptador responde
    // `indisponivel` e lista o que falta, que é a resposta honesta.
    { provide: PROVEDOR_DOCUMENTOS, useClass: ProvedorDocumentosSimulado },
  ],
  exports: [DocumentosService],
})
export class DocumentosModule {}
