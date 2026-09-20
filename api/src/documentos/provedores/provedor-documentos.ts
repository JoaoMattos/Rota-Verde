/**
 * A porta da emissão documental.
 *
 * Mesma decisão que a porta do pagamento, pelo mesmo motivo: o serviço conversa
 * só com esta interface, e trocar quem emite é trocar o `useClass` do módulo.
 * Aqui a razão é ainda mais forte, porque os dois documentos têm donos
 * diferentes e prazos diferentes para ficarem reais:
 *
 *   NF-e  — SEFAZ. Exige certificado digital ICP-Brasil A1 com o CNPJ do
 *           emitente, usado duas vezes: para assinar o XML (XMLDSig) e para o
 *           handshake TLS mútuo contra o webservice. Homologação NÃO dispensa
 *           nenhum dos dois. Exige ainda credenciamento no Módulo NF-e do
 *           SIARE, com Inscrição Estadual ativa.
 *   MTR   — FEAM/SEMAD, sistema estadual MTR-MG (DN COPAM 232/2019). Minas não
 *           usa o MTR Nacional. O webservice é REST/JSON e NÃO exige
 *           certificado: exige credencial (CNPJ + CPF + senha) de uma conta
 *           cadastrada, e que gerador, transportador e destinador já estejam
 *           cadastrados no sistema.
 *
 * Por isso `indisponivel` é um resultado de primeira classe, e não um erro. O
 * adaptador é quem sabe o que lhe falta; devolver isso como dado permite à tela
 * dizer ao usuário o que está faltando, em vez de mostrar uma falha genérica.
 *
 * Os tipos daqui são próprios e não falam em modelo do Prisma, pela mesma razão
 * da porta do pagamento: se a assinatura falasse em `Documento`, trocar de
 * adaptador passaria a exigir mexer no banco junto.
 */

/** Token de injeção. Trocar de emissor é trocar o `useClass` deste token. */
export const PROVEDOR_DOCUMENTOS = 'PROVEDOR_DOCUMENTOS';

export type TipoDocumento = 'nfe' | 'mtr';

export const TIPOS_DOCUMENTO: readonly TipoDocumento[] = ['nfe', 'mtr'];

/**
 * Onde o documento foi emitido.
 *
 * `simulado` não é um ambiente da SEFAZ nem da FEAM: é a declaração de que
 * nenhum órgão foi consultado. Fica separado de `homologacao` de propósito —
 * homologação é ambiente oficial, com valor de teste reconhecido pelo órgão;
 * simulado é o nosso próprio adaptador respondendo. Chamar um de outro seria a
 * mentira mais fácil de contar neste módulo.
 */
export type AmbienteDocumento = 'simulado' | 'homologacao' | 'producao';

/**
 * O desfecho da tentativa.
 *
 * `rejeitado` é o órgão dizendo não — os dados estão errados e alguém precisa
 * corrigi-los. `indisponivel` é não ter havido pergunta: falta credencial,
 * falta certificado, o webservice não respondeu. São dois botões diferentes na
 * tela, e misturá-los faria o usuário corrigir dado que estava certo.
 */
export type ResultadoEmissao = 'emitido' | 'rejeitado' | 'indisponivel';

/** Papel do participante na operação, na linguagem dos dois documentos. */
export type PapelFiscal = 'emitente' | 'destinatario' | 'transportador';

/**
 * Um endereço em campos separados.
 *
 * O sistema guarda endereço como uma string única de 500 caracteres
 * (`Empresa.endereco`, `Usuario.endereco`). A NF-e exige logradouro, número,
 * bairro, município com código IBGE, UF e CEP em campos próprios, e o MTR exige
 * o mesmo do gerador e do destinador. O que não der para separar vem vazio e
 * entra na lista de pendências da emissão — nunca inventado.
 */
export interface EnderecoFiscal {
  logradouro: string;
  numero: string;
  complemento?: string | null;
  bairro: string;
  municipio: string;
  /** Código IBGE de 7 posições. Vazio quando não se sabe. */
  codigoIbge: string;
  uf: string;
  cep: string;
}

export interface ParticipanteFiscal {
  papel: PapelFiscal;
  /** Razão social, ou nome do usuário quando não há empresa. */
  nome: string;
  /** Só dígitos, 14 posições. Vazio quando o participante é pessoa física. */
  cnpj: string;
  /** Só dígitos, 11 posições. Usado quando não há CNPJ. */
  cpf?: string | null;
  /** Inscrição estadual, ou 'ISENTO'. Vazio quando não se sabe. */
  inscricaoEstadual?: string | null;
  /** Código de Regime Tributário: 1 Simples, 2 Simples excesso, 3 Normal. */
  crt?: '1' | '2' | '3' | null;
  endereco: EnderecoFiscal;
  telefone?: string | null;
  email?: string | null;
  /** Obrigatórios no MTR-MG (erro 905 do salvarManifestoLote sem eles). */
  responsavelNome?: string | null;
  responsavelCargo?: string | null;
  /** Código da unidade no MTR-MG. Só existe para quem está cadastrado lá. */
  unidadeMtr?: string | null;
}

/**
 * Um item da operação, com as duas classificações.
 *
 * Fiscal e ambiental convivem no mesmo objeto porque saem do mesmo material e
 * são derivadas da mesma categoria — separá-las em dois tipos obrigaria o
 * serviço a montar duas listas em paralelo e mantê-las alinhadas na mão.
 */
export interface ItemFiscal {
  /** Descrição que o vendedor escreveu no card. */
  descricao: string;
  /** A categoria do marketplace, de onde as classificações são derivadas. */
  categoria: string;

  // --- classificação fiscal (NF-e) ---
  /** NCM de 8 dígitos. */
  ncm: string;
  /** CFOP de 4 dígitos, já decidido conforme a UF das duas pontas. */
  cfop: string;
  /** Unidade comercial. 'KG' em tudo que este marketplace negocia. */
  unidadeComercial: string;
  /** Origem da mercadoria (tag orig). '0' nacional. */
  origem: string;

  // --- classificação ambiental (MTR) ---
  /** Código de 6 dígitos da Lista Brasileira de Resíduos (IN IBAMA 13/2012). */
  codigoResiduoIbama: string;
  /** Classe ABNT NBR 10004: 'I', 'IIA' ou 'IIB'. */
  classeNbr: string;
  /** Estado físico: 'solido', 'liquido', 'semissolido', 'gasoso'. */
  estadoFisico: string;
  /** Acondicionamento declarado. Precisa ser compatível com o estado físico. */
  acondicionamento: string;
  /** Tecnologia de destinação pretendida. */
  tecnologia: string;
  /** Unidade do MTR: 't', 'kg', 'litro', 'm3' ou 'unidade'. */
  unidadeMtr: string;

  // --- números ---
  /** Quantidade em quilos, com duas casas. */
  quantidadeKg: number;
  /** Preço unitário em CENTAVOS inteiros. */
  valorUnitarioCentavos: number;
  /** Valor da linha em CENTAVOS inteiros. */
  valorTotalCentavos: number;
}

export interface EntradaEmissao {
  /** Identificador da operação do nosso lado. Ex.: 'RV-COLETA-123'. */
  referencia: string;
  tipo: TipoDocumento;

  emitente: ParticipanteFiscal;
  destinatario: ParticipanteFiscal;
  /** Ausente na retirada; é o próprio vendedor na entrega pelo gerador. */
  transportador?: ParticipanteFiscal | null;

  itens: ItemFiscal[];

  /** Tudo em CENTAVOS inteiros, vindo de calculo-financeiro.ts. */
  valorProdutosCentavos: number;
  valorFreteCentavos: number;
  valorTotalCentavos: number;

  /** 0 emitente, 1 destinatário, 2 terceiros, 9 sem frete (tag modFrete). */
  modalidadeFrete: '0' | '1' | '2' | '9';

  /** Número sequencial por série, já reservado pelo serviço. */
  numero: number;
  serie: number;

  emitidoEm: Date;

  /**
   * O que faltou nos dados e foi preenchido com marcador.
   *
   * Sobe junto com a entrada, e não fica só no log, porque o adaptador real
   * precisa poder recusar por causa dela — e porque a tela mostra essa lista ao
   * usuário. Um documento emitido com pendência é um documento que alguém
   * precisa olhar.
   */
  pendencias: string[];

  observacoes?: string | null;
}

export interface SaidaEmissao {
  resultado: ResultadoEmissao;

  /** Número do documento no órgão. Na NF-e é o nNF; no MTR, o manifestoCodigo. */
  numero?: string | null;
  serie?: string | null;
  /** Chave de acesso da NF-e, 44 posições. */
  chaveAcesso?: string | null;
  /** Código de barras do MTR-MG, 34 posições. */
  codigoBarras?: string | null;
  /** Protocolo de autorização. Sem ele o DANFE não vale para transitar. */
  protocolo?: string | null;

  /** O documento em si: XML da NF-e ou JSON do manifesto. */
  conteudo?: string | null;
  contentType?: string | null;

  /** Motivo da rejeição, ou o que faltou quando `indisponivel`. */
  motivo?: string | null;
  /** Em `indisponivel`, a lista literal do que falta para destravar. */
  faltando?: string[];

  emitidoEm?: Date | null;
}

/**
 * O que a rota pública devolve.
 *
 * `simulado`, `ambiente` e `aviso` saem daqui e não de constante do serviço,
 * para que no dia do emissor real a faixa de simulação suma da tela sozinha —
 * é a mesma disciplina de `DescricaoProvedor` no pagamento.
 */
export interface DescricaoProvedorDocumentos {
  provedor: string;
  nome: string;
  ambiente: AmbienteDocumento;
  simulado: boolean;
  aviso: string;
  tipos: readonly TipoDocumento[];
  /** Vazio quando o provedor está pronto para emitir. */
  prerequisitosFaltando: string[];
}

export interface ProvedorDocumentos {
  /** Chave curta gravada em cada linha de documento. Cabe em VARCHAR(40). */
  readonly nome: string;
  readonly rotulo: string;
  readonly ambiente: AmbienteDocumento;
  readonly simulado: boolean;
  /** Advertência gravada em cada documento. Cabe em VARCHAR(160). */
  readonly aviso: string;
  readonly tipos: readonly TipoDocumento[];

  descrever(): DescricaoProvedorDocumentos;

  /**
   * Tenta emitir. Não lança por indisponibilidade nem por recusa do órgão:
   * essas são respostas, e o serviço precisa gravá-las. Lançar fica reservado
   * a defeito de programação.
   */
  emitir(entrada: EntradaEmissao): Promise<SaidaEmissao>;
}
