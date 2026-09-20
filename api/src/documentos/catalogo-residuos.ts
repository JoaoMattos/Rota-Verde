/**
 * Traduz a categoria de marketplace (`MaterialCategoria` do schema) para as
 * duas classificações que os documentos fiscal e ambiental exigem: NCM/CFOP
 * para a NF-e, código IBAMA/classe NBR para o MTR.
 *
 * Fontes dos códigos:
 *   - Lista Brasileira de Resíduos Sólidos, Instrução Normativa IBAMA n. 13,
 *     de 18/12/2012 (códigos de resíduo).
 *   - ABNT NBR 10004:2004 — Resíduos sólidos: classificação (classe I
 *     perigoso, II não perigoso, subdividido em IIA não inerte e IIB inerte).
 *   - NCM (Nomenclatura Comum do Mercosul), tabela vigente da Receita
 *     Federal — os códigos abaixo são o gênero mais próximo de cada
 *     categoria; não substituem a classificação fiscal item a item que um
 *     contador faria a partir da descrição real da mercadoria.
 *
 * Categoria desconhecida (card antigo, campo de enum ampliado depois desta
 * entrega etc.) cai em 'outro' em vez de lançar: uma classificação
 * genérica é preferível a derrubar a emissão do documento inteiro.
 */

/** Uma linha da tabela: só os dados que variam por categoria. */
interface EntradaCatalogo {
  descricaoIbama: string;
  codigoResiduoIbama: string;
  classeNbr: 'I' | 'IIA' | 'IIB';
  ncm: string;
  /** Marca resíduo perigoso (classe I). Hoje só o óleo usado. */
  perigoso: boolean;
}

/**
 * A tabela pedida, com a fonte de cada linha citada no cabeçalho do arquivo.
 * NCM guardado sem pontuação (8 dígitos), como documentado em
 * `ItemFiscal.ncm` na porta.
 */
const TABELA: Record<string, EntradaCatalogo> = {
  plastico: {
    descricaoIbama: 'Plásticos',
    codigoResiduoIbama: '200139',
    classeNbr: 'IIA',
    ncm: '39151000',
    perigoso: false,
  },
  papel: {
    descricaoIbama: 'Papel e cartão',
    codigoResiduoIbama: '200101',
    classeNbr: 'IIA',
    ncm: '47071000',
    perigoso: false,
  },
  papelao: {
    descricaoIbama: 'Embalagens de papel e cartão',
    codigoResiduoIbama: '150101',
    classeNbr: 'IIA',
    ncm: '47071000',
    perigoso: false,
  },
  vidro: {
    descricaoIbama: 'Vidro',
    codigoResiduoIbama: '200102',
    classeNbr: 'IIB',
    ncm: '70010000',
    perigoso: false,
  },
  metal: {
    descricaoIbama: 'Mistura de sucatas',
    codigoResiduoIbama: '170407',
    classeNbr: 'IIB',
    ncm: '72044900',
    perigoso: false,
  },
  // (*) Perigoso. A IN IBAMA 13/2012 marca 130201 com asterisco — óleo usado
  // é classe I na ABNT NBR 10004, e o documento precisa carregar esse
  // alerta explicitamente, não só o código.
  oleo: {
    descricaoIbama: 'Óleos de motores, transmissões e lubrificação usados',
    codigoResiduoIbama: '130201',
    classeNbr: 'I',
    ncm: '27109900',
    perigoso: true,
  },
  eletronico: {
    descricaoIbama:
      'Produtos eletroeletrônicos fora de uso não abrangidos em 200121/200123/200135',
    codigoResiduoIbama: '200136',
    classeNbr: 'IIA',
    ncm: '85480000',
    perigoso: false,
  },
  organico: {
    descricaoIbama: 'Resíduos biodegradáveis de cozinhas e cantinas',
    codigoResiduoIbama: '200108',
    classeNbr: 'IIA',
    ncm: '23080000',
    perigoso: false,
  },
  outro: {
    descricaoIbama: 'Outros resíduos urbanos e equiparados',
    codigoResiduoIbama: '200399',
    classeNbr: 'IIA',
    ncm: '39159000',
    perigoso: false,
  },
};

/** Unidade comercial da NF-e: 'KG' em tudo que este marketplace negocia. */
export const UNIDADE_COMERCIAL_NFE = 'KG';

/** Origem da mercadoria (tag `orig`): '0' nacional, para tudo que passa aqui. */
export const ORIGEM_MERCADORIA = '0';

/**
 * CFOP para venda de sucata/resíduo pelo próprio estabelecimento gerador.
 *
 * DECISÃO DOCUMENTADA, NÃO UM CHUTE — e também NÃO VALIDADA POR CONTADOR:
 *
 * A Consulta de Contribuinte SEF/MG n. 183/2016 responde, para a venda de
 * sucata pelo próprio estabelecimento que a gerou (que é exatamente o caso do
 * gerador neste marketplace — ele não compra resíduo de terceiro para
 * revender, gera o resíduo na própria atividade): "CFOP 5.101 - Venda de
 * produção do estabelecimento" na operação interna, e o correspondente
 * 6.101 na interestadual.
 *
 * Só que há uso corrente no mercado do par 5.949/6.949 ("Outra saída de
 * mercadoria ou prestação de serviço não especificado") para o mesmo caso,
 * porque muita empresa trata sucata como "resíduo descartado" e não como
 * "produção própria". As duas leituras circulam. Este código segue a
 * consulta de MG citada acima porque é a fonte mais específica que
 * encontramos para o caso do gerador vendendo o que ele mesmo gerou, mas
 * ISSO NÃO É PARECER CONTÁBIL: o par CFOP+CST efetivo — e se cabe alguma
 * tributação de ICMS/PIS/COFINS sobre a operação — precisa de validação por
 * contador antes de qualquer emissão real. Como estamos em modo simulado
 * (ver `provedor-documentos.ts`), essa validação ainda não aconteceu e não
 * bloqueia a entrega; ela bloqueia é o dia de trocar o provedor simulado por
 * um de verdade.
 */
export const CFOP_INTERNO = '5101';
export const CFOP_INTERESTADUAL = '6101';

/** A outra leitura possível, documentada para quem for revisar com contador. */
export const CFOP_ALTERNATIVO = {
  interno: '5949',
  interestadual: '6949',
} as const;

/** O que a classificação de um item devolve. */
export interface ClassificacaoResiduo {
  // --- fiscal (NF-e) ---
  ncm: string;
  cfop: string;
  unidadeComercial: string;
  origem: string;

  // --- ambiental (MTR) ---
  codigoResiduoIbama: string;
  classeNbr: 'I' | 'IIA' | 'IIB';
  estadoFisico: 'solido' | 'liquido';
  acondicionamento: string;
  tecnologia: string;
  unidadeMtr: string;

  /** Classe I da ABNT NBR 10004. Hoje só verdadeiro para óleo usado. */
  perigoso: boolean;
  /** Aviso a exibir junto do documento quando `perigoso` é verdadeiro. */
  alertaPerigoso: string | null;
  /**
   * O que a classificação não conseguiu resolver sozinha (ex.: densidade do
   * óleo, exigida pelo MTR-MG para converter litro em massa). Some para a
   * lista de `pendencias` da entrada de emissão — nunca é inventado aqui.
   */
  pendencias: string[];
}

const ACONDICIONAMENTO_LIQUIDO = 'Tambor';

/**
 * Acondicionamento por categoria, coerente com o estado físico de cada uma.
 *
 * O MTR-MG recusa com erro 910 quando o acondicionamento é incompatível com
 * o estado físico declarado, então usamos só os dois valores citados na
 * especificação para resíduo sólido ('Big bag' e 'A granel') — metal e vidro
 * tipicamente saem soltos/a granel do gerador, os demais sólidos em big bag —
 * e 'Tambor' para o único líquido do catálogo.
 */
const ACONDICIONAMENTO_SOLIDO: Record<string, string> = {
  plastico: 'Big bag',
  papel: 'Big bag',
  papelao: 'Big bag',
  vidro: 'A granel',
  metal: 'A granel',
  eletronico: 'Big bag',
  organico: 'Big bag',
  outro: 'Big bag',
};

/** Tecnologia de destinação pretendida, por categoria. */
function tecnologiaPara(categoria: string): string {
  if (categoria === 'oleo') return 'Re-refino';
  if (categoria === 'organico') return 'Compostagem';
  return 'Reciclagem';
}

/**
 * A ÚNICA definição de "operação interna" do sistema.
 *
 * Existe porque havia duas, e elas discordavam. `cfopPara` comparava as duas
 * UFs direto: com as duas vazias, `'' === ''` dava interna e o CFOP saía
 * 5101. `montarXmlNfe` exigia as duas preenchidas: com as duas vazias dava
 * interestadual e o XML saía com `idDest=2` e `CST 90`.
 *
 * Resultado, visto num documento emitido de verdade em 20/09/2026: a mesma
 * nota com CFOP de operação interna e destino interestadual. Nenhuma SEFAZ
 * aceitaria, e nenhum teste pegava, porque cada metade estava certa sozinha.
 *
 * `conhecida` é o que faltava para decidir honestamente. UF vazia não é
 * "igual", é DESCONHECIDA — e aí a escolha segura é tratar como
 * interestadual, que é o caminho SEM benefício fiscal. Errar para o lado de
 * pagar imposto é recuperável; errar para o lado de não pagar é autuação.
 */
export function resolverOperacao(
  ufOrigem: string,
  ufDestino: string,
): { interna: boolean; conhecida: boolean } {
  const origem = (ufOrigem ?? '').trim().toUpperCase();
  const destino = (ufDestino ?? '').trim().toUpperCase();
  const conhecida = origem.length === 2 && destino.length === 2;

  return { interna: conhecida && origem === destino, conhecida };
}

function cfopPara(ufOrigem: string, ufDestino: string): string {
  return resolverOperacao(ufOrigem, ufDestino).interna
    ? CFOP_INTERNO
    : CFOP_INTERESTADUAL;
}

/**
 * Classifica uma categoria de marketplace nas duas classificações que os
 * documentos exigem.
 *
 * @param categoria  valor de `MaterialCategoria`, como string — categoria
 *                    fora da tabela (card antigo, enum ampliado) cai em
 *                    'outro' em vez de lançar.
 * @param ufOrigem    UF do gerador (emitente / expedidor).
 * @param ufDestino   UF do comprador (destinatário / destinador).
 */
export function classificar(
  categoria: string,
  ufOrigem: string,
  ufDestino: string,
): ClassificacaoResiduo {
  const chave = categoria in TABELA ? categoria : 'outro';
  const entrada = TABELA[chave];

  const ehLiquido = chave === 'oleo';
  const estadoFisico: 'solido' | 'liquido' = ehLiquido ? 'liquido' : 'solido';
  const unidadeMtr = ehLiquido ? 'litro' : 'kg';
  const acondicionamento = ehLiquido
    ? ACONDICIONAMENTO_LIQUIDO
    : ACONDICIONAMENTO_SOLIDO[chave];

  const pendencias: string[] = [];
  if (ehLiquido) {
    // O MTR-MG pede massa (kg) para o balanço de resíduos, mesmo quando a
    // unidade declarada é litro; a conversão exige densidade do produto, que
    // não temos de fonte nenhuma no card. Registrar como pendência em vez de
    // chutar um valor de densidade que apareceria como se fosse dado real.
    pendencias.push(
      'Densidade do óleo não informada — necessária para o MTR-MG converter ' +
        'litro em quilograma; não foi estimada por falta de fonte confiável.',
    );
  }

  return {
    ncm: entrada.ncm,
    cfop: cfopPara(ufOrigem, ufDestino),
    unidadeComercial: UNIDADE_COMERCIAL_NFE,
    origem: ORIGEM_MERCADORIA,

    codigoResiduoIbama: entrada.codigoResiduoIbama,
    classeNbr: entrada.classeNbr,
    estadoFisico,
    acondicionamento,
    tecnologia: tecnologiaPara(chave),
    unidadeMtr,

    perigoso: entrada.perigoso,
    alertaPerigoso: entrada.perigoso
      ? `Resíduo classe I (perigoso) pela ABNT NBR 10004 — código IBAMA ` +
        `${entrada.codigoResiduoIbama} (${entrada.descricaoIbama}). Exige ` +
        `destinador licenciado para resíduo perigoso e apontamento de ` +
        `classe I no MTR; confira antes de qualquer emissão real.`
      : null,
    pendencias,
  };
}
