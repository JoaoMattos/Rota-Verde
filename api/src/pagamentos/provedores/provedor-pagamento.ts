/**
 * A porta do pagamento.
 *
 * Nenhum provedor está contratado. Para que o dia da contratação seja a troca
 * de uma linha no módulo, e não a reescrita do fluxo, o serviço conversa só com
 * esta interface e nunca com o adaptador.
 *
 * Por isso os tipos daqui são próprios, e não os modelos do Prisma: se a
 * assinatura falasse em `Pagamento`, o provedor passaria a depender do nosso
 * schema e trocar de adaptador exigiria mexer no banco junto.
 *
 * O registro é por token (`PROVEDOR_PAGAMENTO`) pelo mesmo motivo: quem escolhe
 * o adaptador é o módulo, em um lugar só.
 */

/** Token de injeção. Trocar de provedor é trocar o `useClass` deste token. */
export const PROVEDOR_PAGAMENTO = 'PROVEDOR_PAGAMENTO';

export type MeioPagamento = 'pix' | 'credito' | 'debito';

export const MEIOS_PAGAMENTO: readonly MeioPagamento[] = [
  'pix',
  'credito',
  'debito',
];

/**
 * Os cenários do catálogo de cartões de teste.
 *
 * São chaves de comportamento, nunca número de cartão. Não existe, e não pode
 * existir, campo para digitar cartão: aceitar dígitos reais numa tela sem
 * PCI-DSS seria irresponsável, e guardá-los, ilegal.
 */
export type CartaoTeste =
  | 'aprovado'
  | 'recusado_saldo'
  | 'recusado_fraude'
  | 'sem_resposta';

export const CARTOES_TESTE: readonly CartaoTeste[] = [
  'aprovado',
  'recusado_saldo',
  'recusado_fraude',
  'sem_resposta',
];

/**
 * O que o provedor respondeu.
 *
 * `sem_resposta` é diferente de `recusado`: a cobrança continua aberta e o
 * comprador precisa de uma saída na tela, não de uma mensagem de erro.
 */
export type ResultadoCobranca =
  | 'aguardando'
  | 'aprovado'
  | 'recusado'
  | 'sem_resposta';

/** Um cartão do catálogo, como o provedor publica para a tela. */
export interface CartaoDeTeste {
  id: CartaoTeste;
  rotulo: string;
  descricao: string;
}

/**
 * O que a rota pública devolve.
 *
 * `simulado` e `aviso` saem daqui, e não de constante do serviço, para que no
 * dia do provedor real a faixa de simulação suma da tela sozinha.
 */
export interface DescricaoProvedor {
  /** Chave curta, a mesma gravada em cada linha de pagamento. */
  provedor: string;
  /** Rótulo de exibição. */
  nome: string;
  simulado: boolean;
  aviso: string;
  meios: readonly MeioPagamento[];
  parcelasMaximas: number;
  /** Vazio em provedor real: catálogo de teste só existe em simulação. */
  cartoesTeste: CartaoDeTeste[];
}

export interface EntradaCobranca {
  /** Identificador da operação do nosso lado, para rastrear no provedor. */
  referencia: string;
  meio: MeioPagamento;
  /** Sempre em centavos inteiros. Provedor nenhum recebe float daqui. */
  valorCentavos: number;
  descricao: string;
  parcelas?: number;
  /** Só faz sentido em provedor simulado; o real ignora. */
  cartaoTeste?: CartaoTeste;
  validadeMinutos?: number;
}

export interface DadosPix {
  copiaECola: string;
  expiraEm: Date;
}

export interface DadosCartao {
  bandeira: string;
  /** Quatro dígitos fictícios fixos. Nunca vem de cartão digitado. */
  final: string;
  parcelas: number;
}

export interface SaidaCobranca {
  idExterno: string;
  resultado: ResultadoCobranca;
  autorizacao?: string | null;
  motivoRecusa?: string | null;
  pix?: DadosPix | null;
  cartao?: DadosCartao | null;
}

export interface EntradaConfirmacaoPix {
  idExterno: string;
  /**
   * Cenário pedido pela tela de simulação.
   *
   * Provedor real ignora: quem decide se o Pix caiu é o banco, e a resposta
   * dele é a verdade. O campo existe para a demonstração conseguir mostrar
   * também o caminho da recusa sem o serviço inventar resposta de provedor.
   */
  cenarioSimulado?: 'aprovado' | 'recusado';
}

export interface EntradaMovimento {
  idExterno: string;
  valorCentavos: number;
  motivo?: string;
}

export interface SaidaMovimento {
  idExterno: string;
  efetivadoEm: Date;
  comprovante?: string | null;
}

export interface ProvedorPagamento {
  /** Chave curta gravada na linha do pagamento. Cabe em VARCHAR(40). */
  readonly nome: string;
  readonly rotulo: string;
  readonly simulado: boolean;
  /** Advertência gravada em cada linha. Cabe em VARCHAR(120). */
  readonly aviso: string;
  readonly meios: readonly MeioPagamento[];

  descrever(): DescricaoProvedor;

  criarCobranca(entrada: EntradaCobranca): Promise<SaidaCobranca>;

  /** Pergunta ao provedor o que houve com uma cobrança Pix em aberto. */
  confirmarPix(entrada: EntradaConfirmacaoPix): Promise<SaidaCobranca>;

  /** Solta o valor retido para o vendedor. */
  liberar(entrada: EntradaMovimento): Promise<SaidaMovimento>;

  /** Devolve o valor ao comprador. */
  estornar(entrada: EntradaMovimento): Promise<SaidaMovimento>;
}
