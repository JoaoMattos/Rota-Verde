import { NotificacaoTipo } from '@prisma/client';

/**
 * Agrupamento dos tipos de notificacao em categorias (issue #31).
 *
 * POR QUE CATEGORIA E NAO TIPO
 *
 * O enum `NotificacaoTipo` tem 27 valores. Vinte e sete interruptores numa
 * tela de Configuracoes nao e uma tela: e um formulario de auditoria. Pior,
 * sao 27 nomes internos (`coleta_em_transito`, `venda_fechada_outro`) que
 * dizem alguma coisa para quem escreveu o codigo e nada para quem usa o app.
 *
 * Aqui os 27 viram 6 grupos que o usuario reconhece. O enum continua sendo a
 * verdade do que aconteceu; a categoria e so a lente pela qual ele escolhe o
 * que quer receber.
 *
 * O MAPA E EXAUSTIVO, E ISSO E GARANTIDO DE DUAS MANEIRAS
 *
 *   1. em tempo de compilacao, pelo tipo `Record<NotificacaoTipo, ...>`: valor
 *      novo no enum sem linha aqui quebra o `tsc`;
 *   2. em tempo de teste, por categorias-notificacao.spec.ts, que percorre
 *      `Object.values(NotificacaoTipo)` em RUNTIME.
 *
 * As duas nao sao redundantes. A primeira so vale se o codigo for compilado
 * com o client do Prisma atualizado — e `prisma generate` esquecido depois de
 * mexer no schema e exatamente o acidente que faz o `tsc` passar com o enum
 * velho. O teste de runtime pega esse caso.
 *
 * O que NAO pode acontecer, e e o motivo de tudo isto existir: um valor novo
 * do enum cair silenciosamente numa categoria por default (`?? 'sistema'`,
 * por exemplo). Ele seria governado por um interruptor que o usuario nunca
 * associou aquele aviso, e a preferencia dele passaria a significar outra
 * coisa sem ninguem perceber.
 */

/**
 * As categorias que a tela desenha.
 *
 * A lista e curta de proposito e nao e "os grupos imaginaveis": e o menor
 * conjunto em que cada grupo corresponde a uma decisao que o usuario
 * consegue tomar sozinho ("quero saber de dinheiro?", "quero saber de
 * mensagem?").
 */
export const CATEGORIAS_NOTIFICACAO = [
  'negocio',
  'pagamento',
  'transporte',
  'documento',
  'mensagem',
  'sistema',
] as const;

export type CategoriaNotificacao = (typeof CATEGORIAS_NOTIFICACAO)[number];

/**
 * A categoria que NAO pode ser desligada.
 *
 * Por ela passam aviso de seguranca e aviso de falha — `alerta_sistema` e
 * `lembrete`. Deixar o usuario desligar isso significaria deixa-lo desligar o
 * canal pelo qual ele seria avisado de que algo deu errado na propria conta,
 * inclusive de que alguem entrou nela.
 *
 * A regra e aplicada em DOIS lugares, e os dois sao necessarios:
 *
 *   - na gravacao, pelo DTO de PATCH /preferencias, que recusa a chave; e
 *   - na leitura, por `categoriaEstaLigada`, que ignora o valor gravado.
 *
 * O segundo existe porque a coluna `usuario.preferencias` pode ter sido
 * escrita por fora da rota (PATCH /users/me aceita corpo livre). Validar so
 * na entrada seria confiar que a unica porta e a que conhecemos.
 *
 * E a tela precisa saber disto: GET /preferencias devolve a marca
 * `podeDesligar: false` para que o controle nasca travado, com a explicacao,
 * em vez de um interruptor que o usuario move e que volta sozinho.
 */
export const CATEGORIA_OBRIGATORIA: CategoriaNotificacao = 'sistema';

/**
 * O que a categoria significa para quem le a tela.
 *
 * Fica no backend, e nao no frontend, porque a lista de categorias tambem vem
 * daqui: rotulo e chave nascendo no mesmo arquivo nao podem sair de acordo.
 */
export const ROTULOS_CATEGORIA: Record<
  CategoriaNotificacao,
  { titulo: string; descricao: string }
> = {
  negocio: {
    titulo: 'Negócios',
    descricao:
      'Coletas novas, propostas, negociações e o andamento das suas compras e vendas.',
  },
  pagamento: {
    titulo: 'Pagamentos',
    descricao:
      'Cobranças, confirmações, liberações e estornos dos seus pagamentos.',
  },
  transporte: {
    titulo: 'Transporte',
    descricao: 'Propostas de frete, rotas atribuídas e entregas concluídas.',
  },
  documento: {
    titulo: 'Documentos',
    descricao: 'Emissão de NF-e e MTR das suas compras, e falhas na emissão.',
  },
  mensagem: {
    titulo: 'Mensagens',
    descricao: 'Novas mensagens no chat das suas coletas.',
  },
  sistema: {
    titulo: 'Segurança e sistema',
    descricao:
      'Avisos de segurança, falhas e lembretes. Não pode ser desligado: é por aqui que você fica sabendo quando algo dá errado na sua conta.',
  },
};

/**
 * Categoria ausente da preferencia do usuario vale LIGADA.
 *
 * Esta constante e o comportamento de quem nunca abriu Configuracoes: ele
 * continua recebendo tudo, exatamente como antes desta entrega. Inverter isto
 * silenciaria todas as contas existentes na hora do deploy.
 */
export const CATEGORIA_PADRAO_LIGADA = true;

/**
 * Cada um dos 27 valores de `NotificacaoTipo` e a sua categoria.
 *
 * `Record<NotificacaoTipo, CategoriaNotificacao>` e o que torna o mapa
 * exaustivo para o compilador: falta uma chave, o `tsc` acusa.
 *
 * A ordem das linhas segue a ordem do enum em schema.prisma, e nao a ordem
 * alfabetica nem o agrupamento por categoria. E de proposito: assim a
 * conferencia contra o schema e linha a linha, e um valor novo acrescentado ao
 * fim do enum tem um lugar obvio para entrar aqui.
 */
export const CATEGORIA_POR_TIPO: Record<NotificacaoTipo, CategoriaNotificacao> =
  {
    // --- Ciclo de vida da coleta e da negociacao -> 'negocio' ---------------
    // Tudo que move a coleta de estado e visto pelo usuario como "a minha
    // negociacao andou", e nao como evento de transporte: quem leva a carga
    // pode ser outra pessoa, mas quem tem interesse no estado e o dono do
    // negocio.
    nova_coleta: 'negocio',
    coleta_agendada: 'negocio',
    coleta_em_transito: 'negocio',
    coleta_finalizada: 'negocio',
    coleta_cancelada: 'negocio',
    coleta_expirada: 'negocio',
    nova_negociacao: 'negocio',
    negociacao_aceita: 'negocio',
    negociacao_recusada: 'negocio',

    // --- Proposta e execucao do frete -> 'transporte' -----------------------
    // Estes tres sao dirigidos a transportadora, ou falam do transporte da
    // compra de alguem. Quem nao trabalha com frete nao tem o que fazer com
    // eles, e e justamente esse usuario que vai querer desligar a categoria.
    proposta_transporte: 'transporte',
    transporte_aceito: 'transporte',
    transporte_recusado: 'transporte',

    // --- Fechamento da compra -> 'negocio' ----------------------------------
    compra_aceita: 'negocio',
    compra_finalizada: 'negocio',

    // --- Rota -> 'transporte' -----------------------------------------------
    rota_atribuida: 'transporte',
    rota_concluida: 'transporte',

    // --- Chat -> 'mensagem' -------------------------------------------------
    mensagem_chat: 'mensagem',

    // --- Seguranca e avisos do proprio app -> 'sistema' ---------------------
    // Categoria obrigatoria. Ver CATEGORIA_OBRIGATORIA.
    //
    // `lembrete` fica aqui, e nao em 'negocio', embora hoje nada o dispare: ele
    // e o valor generico do enum, o balde em que cairia um aviso novo escrito as
    // pressas. Balde generico dentro de categoria que o usuario pode silenciar e
    // como um aviso importante desaparecer sem deixar rastro.
    alerta_sistema: 'sistema',
    lembrete: 'sistema',

    // --- Venda perdida para outro comprador -> 'negocio' --------------------
    // E o unico aviso que o perdedor recebe de que a disputa acabou. Sem ele a
    // coleta simplesmente some da lista dele.
    venda_fechada_outro: 'negocio',

    // --- Dinheiro -> 'pagamento' --------------------------------------------
    pagamento_pendente: 'pagamento',
    pagamento_confirmado: 'pagamento',
    pagamento_recusado: 'pagamento',
    pagamento_liberado: 'pagamento',
    pagamento_estornado: 'pagamento',

    // --- Documentos fiscais e ambientais -> 'documento' ---------------------
    // `documento_falhou` e um aviso de FALHA, e por um momento a tentacao foi
    // marca-lo como 'sistema' para nao poder ser desligado. Nao foi: ele nao e
    // aviso de seguranca, o pagamento nao e afetado pela falha (o proprio texto
    // da notificacao diz isso) e a reemissao fica disponivel no card da compra.
    // Quem desliga 'documento' desliga os dois lados, o que deu certo e o que
    // nao deu, e essa e uma escolha coerente.
    documento_emitido: 'documento',
    documento_falhou: 'documento',
  };

/**
 * A categoria de um tipo, ou `undefined` se o tipo nao for conhecido.
 *
 * Recebe `string` e nao `NotificacaoTipo` porque os quatro servicos que criam
 * notificacao passam o tipo como string solta (`'coleta_expirada'`), herdado
 * de antes de existir tipo gerado. Devolver `undefined` em vez de chutar uma
 * categoria e deliberado: quem chama decide o que fazer com o desconhecido, e
 * `criarSeQuiser` decide GRAVAR — perder um aviso e pior que mostrar um aviso
 * que o usuario poderia ter silenciado.
 */
export function categoriaDoTipo(
  tipo: string,
): CategoriaNotificacao | undefined {
  return CATEGORIA_POR_TIPO[tipo as NotificacaoTipo];
}

/**
 * Decide se uma categoria deve gerar notificacao para este usuario.
 *
 * `preferencias` e o conteudo cru da coluna JSON, que pode ser qualquer coisa:
 * NULL, string, array, objeto com `notificacoes` de tipo errado. Tudo que nao
 * for exatamente um booleano `false` na chave certa resulta em LIGADA.
 *
 * Essa tolerancia e a decisao central da funcao. O risco que ela cobre: a
 * coluna nao tem validacao no banco e PATCH /users/me aceita corpo livre, de
 * modo que um objeto malformado pode chegar aqui. Se esta funcao lancasse, ou
 * se tratasse o malformado como "desligado", um dado estranho silenciaria as
 * notificacoes de um usuario sem nenhum erro visivel em lugar nenhum.
 */
export function categoriaEstaLigada(
  preferencias: unknown,
  categoria: CategoriaNotificacao,
): boolean {
  // Nao pode ser desligada, qualquer que seja o que esteja gravado. Esta
  // linha vem ANTES da leitura de proposito: ela e a garantia de leitura que
  // torna a validacao do DTO uma conveniencia, e nao a unica defesa.
  if (categoria === CATEGORIA_OBRIGATORIA) {
    return true;
  }

  const bloco = blocoNotificacoes(preferencias);
  const valor = bloco?.[categoria];

  // Somente `false` explicito desliga. `undefined`, `null`, 0, '' e qualquer
  // outra coisa caem no padrao.
  return valor === false ? false : CATEGORIA_PADRAO_LIGADA;
}

/**
 * O bloco `notificacoes` de dentro da coluna, quando ele for mesmo um objeto.
 *
 * Array e rejeitado explicitamente: `typeof [] === 'object'` em JavaScript, e
 * um array indexado por nome de categoria devolveria `undefined` de qualquer
 * jeito — mas deixar a checagem implicita e como esse tipo de coisa vira bug
 * no dia em que alguem trocar a leitura por um `Object.keys`.
 */
function blocoNotificacoes(
  preferencias: unknown,
): Record<string, unknown> | undefined {
  if (
    typeof preferencias !== 'object' ||
    preferencias === null ||
    Array.isArray(preferencias)
  ) {
    return undefined;
  }

  const bloco = (preferencias as Record<string, unknown>).notificacoes;

  if (typeof bloco !== 'object' || bloco === null || Array.isArray(bloco)) {
    return undefined;
  }

  return bloco as Record<string, unknown>;
}
