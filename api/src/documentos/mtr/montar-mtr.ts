/**
 * Monta o corpo do POST /salvarManifestoLote do MTR-MG.
 *
 * Fonte: Manual de Integração Web Service - Sistema MTR-MG, versão 14/02/2025,
 * publicado pela SEMAD/FEAM. O webservice espera um lote — por isso o corpo é
 * sempre `{"manifestoJSONDtos":[...]}` mesmo emitindo um manifesto por vez: um
 * elemento por pagamento confirmado, nunca mais de um, porque cada pagamento é
 * uma operação de coleta só.
 *
 * TRÊS AVISOS QUE PRECISAM FICAR REGISTRADOS AQUI, COM TODAS AS LETRAS:
 *
 * 1. Em Minas quem emite o MTR é o GERADOR (DN COPAM 232/2019, art. 7º), e o
 *    token do webservice fica amarrado ao CNPJ do titular da conta cadastrada
 *    na FEAM. O Rota Verde, como intermediário do marketplace, PROVAVELMENTE
 *    não pode emitir em nome do gerador usando uma credencial própria da
 *    plataforma — isso precisa ser confirmado com a FEAM antes de qualquer
 *    emissão real. Enquanto isso não acontece, o único provedor válido é o
 *    simulado (ver `provedor-documentos.ts` e o provedor que consome esta
 *    função).
 * 2. O MTR é documento de porte obrigatório no veículo (art. 6º). Isso
 *    confirma que montar o manifesto no momento em que o pagamento entra em
 *    custódia — antes de o caminhão sair — é o momento certo do fluxo, e não
 *    um adiantamento arriscado.
 * 3. O CDF (Certificado de Destinação Final) NÃO sai daqui junto com o MTR.
 *    Quem emite o CDF é o destinador, depois de receber e tratar a carga
 *    (art. 9º e 10º). Esta função — e esta entrega — não promete CDF.
 *
 * DECISÕES DE MONTAGEM (o que o manual não me deu pronto, e como preenchi):
 *
 * - Nomes de campo: os que o manual cita explicitamente no trecho consultado
 *   (`seuCodigoReferencia`, `manifGeradorNomeResponsavel`,
 *   `manifGeradorCargoResponsavel`, `tipoDensidadeValor`,
 *   `tipoDensidadeUnidade`) são usados literalmente. Os demais nomes de campo
 *   (CNPJ, unidade, resíduos, datas) seguem o mesmo padrão de prefixo
 *   (`manifGerador*`, `manifTransportador*`, `manifDestinador*`) por
 *   consistência, mas são a MELHOR APROXIMAÇÃO deste autor e precisam ser
 *   conferidos contra o manual completo (não só o trecho apurado) antes de
 *   qualquer emissão real — isso é uma pendência estrutural da integração,
 *   não desta função.
 * - Datas: o manual pede data de emissão E data de transporte, mas
 *   `EntradaEmissao` só carrega `emitidoEm`. Como o MTR é montado no instante
 *   em que o pagamento entra em custódia (aviso 2 acima) e o sistema ainda não
 *   tem uma data de coleta agendada separada, as duas saem iguais. No dia em
 *   que existir data de coleta prevista, ela deve substituir `emitidoEm` como
 *   data de transporte — troca de uma linha só, e a checagem 907 já existe e
 *   passa a valer de verdade.
 * - Modalidade de logística: `EntradaEmissao` não carrega o tipo de logística
 *   da coleta (retirada / entrega_gerador / terceirizada) diretamente, só
 *   `modalidadeFrete`, que é a tag `modFrete` da NF-e. Mapeio '9' (sem frete)
 *   → retirada, '0' (frete por conta do emitente) → entrega_gerador, '2'
 *   (frete por conta de terceiros) → terceirizada. É a mesma modalidade que
 *   `calculo-financeiro.ts` conhece; '1' (frete por conta do destinatário) não
 *   é produzido por este sistema hoje e cai no mesmo tratamento cauteloso de
 *   terceirizada (exige transportador explícito, senão pendência).
 * - Densidade: `ItemFiscal` não tem campo de densidade real — não existe de
 *   onde tirá-la. Por isso, para toda unidade em volume (litro ou m³), a
 *   densidade nunca é inventada: fica pendência, sempre, até o dia em que o
 *   catálogo de resíduos carregar densidade de verdade.
 * - Regra 901 (CNPJ do token não é de Gerador) NÃO é validada aqui: é uma
 *   checagem de credencial/runtime contra o webservice, e esta função não
 *   recebe nem token nem credencial — é responsabilidade do adaptador que
 *   chamar esta função no momento da emissão de fato.
 */

import {
  EntradaEmissao,
  ItemFiscal,
  ParticipanteFiscal,
} from '../provedores/provedor-documentos';

/** As três modalidades que o financeiro conhece, mais o caso não mapeado. */
type ModalidadeMtr = 'retirada' | 'entrega_gerador' | 'terceirizada' | 'indefinida';

/** Unidades do MTR que o contrato de `ItemFiscal` admite (comentário da porta). */
const UNIDADES_MTR_VALIDAS = ['t', 'kg', 'litro', 'm3', 'unidade'];

/** Unidades em volume: exigem densidade real, que este sistema não tem. */
const UNIDADES_DE_VOLUME = ['litro', 'm3'];

/** Classes ABNT NBR 10004 aceitas pelo MTR-MG. */
const CLASSES_NBR_VALIDAS = ['I', 'IIA', 'IIB'];

/**
 * Acondicionamento compatível por estado físico.
 *
 * Não é o texto integral do manual — é o mínimo defensável para pegar o erro
 * mais óbvio (ex.: resíduo líquido declarado em sacaria) sem travar em
 * combinações legítimas que este catálogo ainda não previu. Ampliar esta
 * tabela é seguro: ela só pode gerar MENOS falso-negativo, nunca mais.
 */
const ACONDICIONAMENTO_POR_ESTADO: Record<string, string[]> = {
  solido: ['tambor', 'bombona', 'caçamba', 'contêiner', 'bag', 'sacaria', 'a_granel', 'cilindro'],
  liquido: ['tambor', 'bombona', 'contêiner', 'cilindro', 'ibc'],
  semissolido: ['tambor', 'bombona', 'caçamba', 'contêiner', 'bag'],
  gasoso: ['cilindro', 'botijao'],
};

function normalizar(valor: string | null | undefined): string {
  return (valor ?? '').trim().toLowerCase();
}

/** yyyy-MM-dd: é webservice REST/JSON, não o SOAP do MTR Nacional. */
function formatarData(data: Date): string {
  return data.toISOString().slice(0, 10);
}

/**
 * Deriva a modalidade de logística a partir do `modalidadeFrete` (tag
 * `modFrete` da NF-e) que já está na entrada. Ver decisão no cabeçalho.
 */
function inferirModalidade(entrada: EntradaEmissao): ModalidadeMtr {
  switch (entrada.modalidadeFrete) {
    case '9':
      return 'retirada';
    case '0':
      return 'entrega_gerador';
    case '2':
      return 'terceirizada';
    default:
      return 'indefinida';
  }
}

/**
 * O responsável do GERADOR, obrigatório (erro 905 sem os dois campos).
 * Nunca lança: registra pendência e segue com string vazia, porque quem
 * decide se um manifesto incompleto pode ser mandado é o adaptador, não esta
 * função de montagem.
 */
function montarResponsavelGerador(
  emitente: ParticipanteFiscal,
  pendencias: string[],
): { manifGeradorNomeResponsavel: string; manifGeradorCargoResponsavel: string } {
  const nome = emitente.responsavelNome ?? '';
  const cargo = emitente.responsavelCargo ?? '';
  if (!nome || !cargo) {
    pendencias.push(
      'Responsável do gerador (nome e cargo) não informado; o MTR-MG rejeita com o erro 905 sem os dois campos.',
    );
  }
  return { manifGeradorNomeResponsavel: nome, manifGeradorCargoResponsavel: cargo };
}

/** Um bloco de participante (transportador ou destinador) para o manifesto. */
interface BlocoParticipanteMtr {
  cnpj: string;
  nome: string;
  unidade: string;
}

function blocoDe(participante: ParticipanteFiscal): BlocoParticipanteMtr {
  return {
    cnpj: participante.cnpj ?? '',
    nome: participante.nome ?? '',
    unidade: participante.unidadeMtr ?? '',
  };
}

/**
 * Decide quem é o TRANSPORTADOR, um caso por modalidade, como o manual e o
 * processo de negócio exigem:
 *
 * - retirada: quem transporta é o comprador, que vem buscar. Não existe um
 *   `ParticipanteFiscal` de transportador separado — reaproveita os dados do
 *   destinatário, porque no MTR-MG destinador e transportador podem ser a
 *   mesma pessoa jurídica nessa modalidade.
 * - entrega_gerador: quem transporta é o próprio vendedor. Se a entrada já
 *   trouxer `transportador` preenchido (o contrato registra que isso pode
 *   acontecer nesta modalidade), usa; senão reaproveita os dados do emitente.
 * - terceirizada: só há transportador se `entrada.transportador` já existir.
 *   No momento do pagamento a transportadora pode ainda não ter sido
 *   escolhida — nesse caso não inventa CNPJ nenhum, registra pendência e
 *   devolve o bloco vazio.
 * - indefinida: mesmo tratamento cauteloso da terceirizada.
 */
function montarTransportador(
  entrada: EntradaEmissao,
  modalidade: ModalidadeMtr,
  pendencias: string[],
): BlocoParticipanteMtr {
  if (modalidade === 'retirada') {
    return blocoDe(entrada.destinatario);
  }

  if (modalidade === 'entrega_gerador') {
    return blocoDe(entrada.transportador ?? entrada.emitente);
  }

  // terceirizada ou indefinida: exige transportador explícito.
  if (entrada.transportador) {
    return blocoDe(entrada.transportador);
  }

  pendencias.push(
    'Transportador ainda não definido para esta coleta; a modalidade terceirizada exige uma transportadora cadastrada antes da emissão real do MTR-MG.',
  );
  return { cnpj: '', nome: '', unidade: '' };
}

/**
 * Checa o par estado físico / acondicionamento contra `ACONDICIONAMENTO_POR_ESTADO`
 * (erro 910 do manual: acondicionamento incompatível com o estado físico).
 */
function validarAcondicionamento(item: ItemFiscal, pendencias: string[]): void {
  const estado = normalizar(item.estadoFisico);
  const acondicionamento = normalizar(item.acondicionamento);
  const permitidos = ACONDICIONAMENTO_POR_ESTADO[estado];
  if (!permitidos) {
    pendencias.push(
      `Estado físico "${item.estadoFisico}" do item "${item.descricao}" não é reconhecido; não foi possível validar o acondicionamento contra ele.`,
    );
    return;
  }
  if (acondicionamento && !permitidos.includes(acondicionamento)) {
    pendencias.push(
      `Acondicionamento "${item.acondicionamento}" incompatível com o estado físico "${item.estadoFisico}" do item "${item.descricao}" (erro 910 do MTR-MG).`,
    );
  }
}

/** Erro 911: classe fora da NBR 10004. */
function validarClasse(item: ItemFiscal, pendencias: string[]): void {
  if (!CLASSES_NBR_VALIDAS.includes(item.classeNbr)) {
    pendencias.push(
      `Classe "${item.classeNbr}" do item "${item.descricao}" não é uma classe NBR 10004 reconhecida (erro 911 do MTR-MG).`,
    );
  }
}

/** Erro 914: sem checar contra o rol completo do manual, só exige que exista. */
function validarTecnologia(item: ItemFiscal, pendencias: string[]): void {
  if (!item.tecnologia || !item.tecnologia.trim()) {
    pendencias.push(
      `Tecnologia de destinação não informada para o item "${item.descricao}" (erro 914 do MTR-MG).`,
    );
  }
}

/** Erro 915: unidade fora do conjunto que `ItemFiscal.unidadeMtr` admite. */
function validarUnidade(item: ItemFiscal, pendencias: string[]): void {
  if (!UNIDADES_MTR_VALIDAS.includes(item.unidadeMtr)) {
    pendencias.push(
      `Unidade "${item.unidadeMtr}" do item "${item.descricao}" não é reconhecida pelo MTR-MG (erro 915).`,
    );
  }
}

/**
 * `tipoDensidadeValor` e `tipoDensidadeUnidade`: 1 para todas as unidades,
 * exceto litro, em que `tipoDensidadeUnidade` é 2 (regra literal apurada com a
 * fonte). Unidade em volume (litro ou m³) exige densidade real — como
 * `ItemFiscal` não carrega densidade nenhuma, isso vira pendência sempre,
 * nunca um número inventado (erros 918/920 do manual são exatamente isso: a
 * densidade errada ou ausente).
 */
function montarDensidade(
  item: ItemFiscal,
  pendencias: string[],
): { tipoDensidadeValor: number; tipoDensidadeUnidade: number } {
  const unidade = normalizar(item.unidadeMtr);
  const ehLitro = unidade === 'litro';
  const tipoDensidadeUnidade = ehLitro ? 2 : 1;

  if (UNIDADES_DE_VOLUME.includes(unidade)) {
    pendencias.push(
      `Densidade real do item "${item.descricao}" não informada; o MTR-MG exige densidade para unidade em volume (erros 918/920 sem ela).`,
    );
  }

  return { tipoDensidadeValor: 1, tipoDensidadeUnidade };
}

/**
 * Erro 907: data de transporte posterior à de emissão. Hoje as duas datas
 * sempre saem iguais (ver decisão no cabeçalho), então esta checagem nunca
 * dispara na prática — ela fica pronta para o dia em que uma data de coleta
 * real entrar no lugar de `dataTransporte`.
 */
function validarDatas(dataEmissao: string, dataTransporte: string, pendencias: string[]): void {
  if (dataTransporte > dataEmissao) {
    pendencias.push(
      'Data de transporte posterior à data de emissão; o MTR-MG rejeita com o erro 907.',
    );
  }
}

/**
 * Monta o corpo de `/salvarManifestoLote` a partir de uma `EntradaEmissao` já
 * fechada pelo serviço de documentos.
 *
 * Não lança por dado incompleto: cada problema encontrado vira uma pendência
 * empurrada em `entrada.pendencias` (o mesmo array que a entrada já carrega,
 * por contrato — ver `EntradaEmissao.pendencias`), e a montagem segue até o
 * fim com o melhor dado disponível. Quem decide se um manifesto com pendência
 * pode ir a sério para a FEAM é o provedor que chama esta função, não ela.
 */
export function montarManifesto(entrada: EntradaEmissao): object {
  const pendencias = entrada.pendencias;

  const dataEmissao = formatarData(entrada.emitidoEm);
  // Ver decisão no cabeçalho: sem data de coleta agendada própria, a data de
  // transporte é a mesma da emissão.
  const dataTransporte = dataEmissao;
  validarDatas(dataEmissao, dataTransporte, pendencias);

  const modalidade = inferirModalidade(entrada);
  if (modalidade === 'indefinida') {
    pendencias.push(
      `Modalidade de frete "${entrada.modalidadeFrete}" não corresponde a nenhuma modalidade de logística conhecida (retirada, entrega pelo gerador ou terceirizada); o transportador não pôde ser inferido com segurança.`,
    );
  }

  const responsavelGerador = montarResponsavelGerador(entrada.emitente, pendencias);
  const transportador = montarTransportador(entrada, modalidade, pendencias);
  const destinador = blocoDe(entrada.destinatario);

  if (!entrada.emitente.unidadeMtr) {
    pendencias.push(
      'Gerador sem código de unidade no MTR-MG; provavelmente não está cadastrado no sistema da FEAM.',
    );
  }
  if (!entrada.destinatario.unidadeMtr) {
    pendencias.push(
      'Destinador (comprador) sem código de unidade no MTR-MG; provavelmente não está cadastrado no sistema da FEAM.',
    );
  }

  const residuos = entrada.itens.map((item) => {
    validarAcondicionamento(item, pendencias);
    validarClasse(item, pendencias);
    validarTecnologia(item, pendencias);
    validarUnidade(item, pendencias);
    const densidade = montarDensidade(item, pendencias);

    return {
      codigoResiduo: item.codigoResiduoIbama,
      classe: item.classeNbr,
      quantidade: item.quantidadeKg,
      unidade: item.unidadeMtr,
      estadoFisico: item.estadoFisico,
      acondicionamento: item.acondicionamento,
      tecnologia: item.tecnologia,
      tipoDensidadeValor: densidade.tipoDensidadeValor,
      tipoDensidadeUnidade: densidade.tipoDensidadeUnidade,
    };
  });

  const manifesto = {
    seuCodigoReferencia: entrada.referencia,
    dataEmissao,
    dataTransporte,

    manifGeradorCnpj: entrada.emitente.cnpj,
    manifGeradorUnidade: entrada.emitente.unidadeMtr ?? '',
    manifGeradorNomeResponsavel: responsavelGerador.manifGeradorNomeResponsavel,
    manifGeradorCargoResponsavel: responsavelGerador.manifGeradorCargoResponsavel,

    manifTransportadorCnpj: transportador.cnpj,
    manifTransportadorNome: transportador.nome,
    manifTransportadorUnidade: transportador.unidade,

    manifDestinadorCnpj: destinador.cnpj,
    manifDestinadorUnidade: destinador.unidade,

    residuos,
  };

  return { manifestoJSONDtos: [manifesto] };
}
