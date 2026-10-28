import { resolverOperacao } from '../catalogo-residuos';
import {
  EntradaEmissao,
  ItemFiscal,
  ParticipanteFiscal,
} from '../provedores/provedor-documentos';

/**
 * A montagem do XML no layout da NF-e 4.00, modelo 55.
 *
 * ================== LEIA ISTO ANTES DE USAR QUALQUER COISA DAQUI ==================
 *
 * 1. A TRIBUTAÇÃO ESCRITA NESTE ARQUIVO NÃO FOI VALIDADA POR CONTADOR. As regras
 *    abaixo foram lidas na legislação e aplicadas por um programador, o que não
 *    é a mesma coisa que apuração fiscal. Antes de qualquer emissão real, cada
 *    CST, cada CFOP e cada alíquota precisa passar pela contabilidade.
 *
 * 2. NENHUMA NOTA QUE SAI DAQUI TEM VALOR FISCAL. O que esta função devolve é
 *    uma string com a ESTRUTURA de uma NF-e — e uma NF-e é a estrutura MAIS a
 *    assinatura MAIS a autorização. Faltam as duas últimas.
 *
 * O QUE ESTE ARQUIVO NÃO FAZ, dito com todas as letras:
 *
 *    - NÃO ASSINA. Não há elemento `Signature` (XMLDSig) no que sai daqui. A
 *      assinatura exige a chave privada de um certificado ICP-Brasil A1 com o
 *      CNPJ do emitente, que o projeto não tem. Sem `Signature`, o XML é
 *      rejeitado na entrada do webservice, em homologação inclusive.
 *    - NÃO TRANSMITE E NÃO TEM PROTOCOLO. Não existe aqui o `nfeProc` nem o
 *      `protNFe` que a SEFAZ devolve ao autorizar. Sem protocolo de autorização
 *      o DANFE não serve para acompanhar a mercadoria em trânsito (Ajuste
 *      SINIEF 07/05, cláusula nona) — imprimir o que sai daqui e colocar num
 *      caminhão é transportar mercadoria desacompanhada de documento fiscal.
 *    - NÃO VALIDA CONTRA O XSD. A ordem dos grupos segue o layout de memória e
 *      conferida no Manual de Orientação do Contribuinte 7.0; não há schema
 *      aqui para provar isso.
 *
 * Por isso o grupo `infAdic/infCpl` concentra a honestidade do documento: é o
 * único campo do layout com espaço livre suficiente para dizer, dentro do
 * próprio XML, que ele não foi transmitido, quem é o destinatário de verdade e
 * o que ficou pendente. Quem abrir o arquivo solto, sem passar pela nossa tela,
 * ainda assim lê o aviso.
 *
 * ================================ AS ESCOLHAS =====================================
 *
 * AMBIENTE (tpAmb=2) e o literal obrigatório
 *   Em homologação, `dest/xNome` tem de conter exatamente
 *   'NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL' (NT 2011/002).
 *   Quem escreve o nome verdadeiro do destinatário nesse campo leva a Rejeição
 *   598. O literal é caixa alta, sem acento em HOMOLOGACAO, e o separador antes
 *   de SEM é espaço-hífen-espaço. Não é estilo: é comparação de string do lado
 *   da SEFAZ. O nome real vai para `infCpl`, e só para lá.
 *
 * ICMS
 *   Operação INTERNA em MG com sucata, apara, resíduo ou fragmento: o imposto é
 *   DIFERIDO pelo art. 150 do Anexo VIII do RICMS/MG 2023 (Decreto 48.589/2023).
 *   Diferimento não é isenção — é o imposto transferido para a etapa seguinte.
 *   No layout isso é CST 51, com base e valor zerados, e o motivo declarado em
 *   infCpl.
 *
 *   Operação INTERESTADUAL: o diferimento se encerra na saída para fora do
 *   Estado (inciso II do mesmo artigo) e a operação passa a ser tributada
 *   normalmente. A alíquota depende de dado que este sistema não tem (regime do
 *   destinatário, existência de benefício, DIFAL quando houver consumidor
 *   final). Chutar alíquota em documento fiscal é pior do que não apurar, então
 *   sai CST 90 com valores zerados E uma linha em infCpl dizendo, em texto, que
 *   a tributação interestadual não foi apurada. O documento denuncia a própria
 *   lacuna em vez de escondê-la atrás de um número inventado.
 *
 *   CRT: a montagem emite sempre grupos de CST (ICMS51/ICMS90), que é o que o
 *   layout pede para o regime Normal (CRT 3). Emitente do Simples Nacional
 *   (CRT 1 ou 2) precisaria dos grupos ICMSSN (CSOSN), que não estão
 *   implementados; quando o CRT recebido for 1 ou 2, isso vira uma linha de
 *   aviso em infCpl em vez de um XML calado e errado.
 *
 * PIS e COFINS
 *   CST 07 — operação isenta da contribuição. No layout, o CST 07 cai nos
 *   grupos PISNT/COFINSNT, que NÃO possuem campos de valor: "valor zerado"
 *   nesses grupos se escreve com a ausência das tags, e acrescentar um `vPIS`
 *   ali quebraria o schema. Também isto não passou por contador.
 *
 * DINHEIRO
 *   A entrada traz CENTAVOS INTEIROS, vindos de comum/calculo-financeiro.ts.
 *   A conversão para o texto do XML acontece num lugar só (`valorXml`), porque
 *   dinheiro formatado em dois lugares diferentes é dinheiro que diverge.
 */

/** Código IBGE da UF do emitente. O projeto opera em Minas Gerais. */
const CODIGO_UF_MG = '31';

const MODELO_NFE = '55';
const VERSAO_LAYOUT = '4.00';
const VERSAO_APLICATIVO = 'RotaVerde-1.0';

/** tpAmb 2. Nunca 1: produção exigiria certificado e credenciamento. */
const TP_AMB_HOMOLOGACAO = '2';

const CODIGO_PAIS_BRASIL = '1058';
const NOME_PAIS_BRASIL = 'BRASIL';

const NATUREZA_OPERACAO = 'VENDA DE RESIDUOS E SUCATAS PARA RECICLAGEM';

/**
 * O literal da NT 2011/002. Exportado porque o teste precisa comparar contra a
 * mesma string, e porque duplicá-lo no teste transformaria um erro de digitação
 * em um teste verde.
 */
export const LITERAL_HOMOLOGACAO =
  'NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL';

const AVISO_SEM_VALOR_FISCAL =
  'DOCUMENTO SEM VALOR FISCAL, GERADO EM AMBIENTE SIMULADO DO ROTA VERDE.';

const AVISO_SEM_TRANSMISSAO =
  'XML NAO ASSINADO DIGITALMENTE E NAO TRANSMITIDO A SEFAZ: NAO HA PROTOCOLO DE AUTORIZACAO E O DOCUMENTO NAO SERVE PARA ACOMPANHAR O TRANSITO DA MERCADORIA.';

const MOTIVO_DIFERIMENTO =
  'ICMS DIFERIDO NA FORMA DO ART. 150 DO ANEXO VIII DO RICMS/MG (DECRETO 48.589/2023), OPERACAO INTERNA COM RESIDUO, SUCATA OU APARA.';

const AVISO_INTERESTADUAL =
  'OPERACAO INTERESTADUAL: O DIFERIMENTO SE ENCERRA NA SAIDA PARA FORA DE MINAS GERAIS (ART. 150, II) E A OPERACAO E TRIBUTADA, MAS A TRIBUTACAO INTERESTADUAL NAO FOI APURADA POR FALTA DE DADOS; O ICMS SAI COM CST 90 E VALORES ZERADOS.';

const AVISO_PIS_COFINS =
  'PIS E COFINS LANCADOS COM CST 07, OPERACAO ISENTA DA CONTRIBUICAO, SEM VALIDACAO POR CONTADOR.';

const AVISO_TRIBUTACAO_NAO_VALIDADA =
  'A TRIBUTACAO DESTE DOCUMENTO NAO FOI VALIDADA POR CONTADOR.';

/** Tamanhos máximos do layout, aplicados na borda para não estourar campo. */
const MAX_XNOME = 60;
const MAX_XLGR = 60;
const MAX_XCPL = 60;
const MAX_XBAIRRO = 60;
const MAX_XMUN = 60;
const MAX_NRO = 60;
const MAX_XPROD = 120;
const MAX_CPROD = 60;
const MAX_INFCPL = 5000;

/**
 * O deslocamento de Brasília, fixo em -03:00.
 *
 * Fixo porque o horário de verão foi extinto em 2019 (Decreto 9.772/2019) e
 * Minas não tem outro fuso. Fixo TAMBÉM porque a data é formatada a partir dos
 * getters UTC: assim o XML sai igual em qualquer servidor, inclusive num que
 * esteja configurado em UTC ou na máquina de quem desenvolve.
 */
const DESLOCAMENTO_BRASILIA_MINUTOS = -180;

// ----------------------------------------------------------------------------
// Utilidades de XML. Sem biblioteca externa, de propósito: o projeto não ganha
// nada em trazer uma dependência para concatenar tag, e ganha uma superfície de
// atualização a menos.
// ----------------------------------------------------------------------------

/**
 * Escapa os cinco caracteres que não podem aparecer crus em XML.
 *
 * A ordem importa: o `&` tem de ser o primeiro, senão as entidades geradas
 * pelas substituições seguintes seriam escapadas de novo e virariam `&amp;lt;`.
 * Isto não é preciosismo — a descrição do material é texto livre digitado pelo
 * vendedor, e "Aparas & sucata <mista>" é um nome plausível de anúncio.
 */
function escaparXml(texto: string): string {
  return String(texto)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function montarAtributos(atributos?: Record<string, string>): string {
  if (!atributos) return '';
  return Object.keys(atributos)
    .map((nome) => ` ${nome}="${escaparXml(atributos[nome])}"`)
    .join('');
}

/**
 * Uma tag simples.
 *
 * Valor vazio devolve string vazia, ou seja, a tag some. Isso vale também para
 * campo obrigatório do layout que chegou sem dado: preferimos a tag ausente à
 * tag preenchida com marcador inventado, porque a falta já está registrada em
 * `entrada.pendencias` e reaparece em infCpl. Um XML incompleto é visivelmente
 * incompleto; um XML com 'NAO INFORMADO' no lugar do município parece pronto.
 */
function tag(
  nome: string,
  valor: string | number | null | undefined,
  atributos?: Record<string, string>,
): string {
  if (valor === null || valor === undefined) return '';
  const texto = String(valor);
  if (texto.length === 0) return '';
  return `<${nome}${montarAtributos(atributos)}>${escaparXml(texto)}</${nome}>`;
}

/** Um grupo com filhos já montados. Filhos vazios são descartados. */
function grupo(
  nome: string,
  filhos: string[],
  atributos?: Record<string, string>,
): string {
  const corpo = filhos.filter((filho) => !!filho && filho.length > 0).join('');
  return `<${nome}${montarAtributos(atributos)}>${corpo}</${nome}>`;
}

// ----------------------------------------------------------------------------
// Normalização de dados
// ----------------------------------------------------------------------------

function texto(valor: unknown, maximo: number): string {
  if (valor === null || valor === undefined) return '';
  return String(valor).trim().replace(/\s+/g, ' ').slice(0, maximo);
}

function somenteDigitos(valor: unknown): string {
  if (valor === null || valor === undefined) return '';
  return String(valor).replace(/\D/g, '');
}

/** Centavos inteiros para o formato do layout: duas casas, ponto decimal. */
function valorXml(centavos: number): string {
  const inteiros = Math.round(Number(centavos) || 0);
  return (inteiros / 100).toFixed(2);
}

/** Quantidade comercial: quatro casas decimais, conforme o layout. */
function quantidadeXml(quantidade: number): string {
  const numero = Number(quantidade);
  return (Number.isFinite(numero) ? numero : 0).toFixed(4);
}

/** Corta zeros à direita, mantendo um mínimo de casas. */
function decimalXml(valor: number, casasMinimas: number, casasMaximas: number): string {
  const numero = Number.isFinite(valor) ? valor : 0;
  let saida = numero.toFixed(casasMaximas);
  if (casasMaximas > casasMinimas) {
    saida = saida.replace(
      new RegExp(`(\\.\\d{${casasMinimas}}\\d*?)0+$`),
      '$1',
    );
  }
  return saida;
}

/**
 * O valor unitário, com até dez casas — e por que ele às vezes não é o preço
 * unitário que veio na entrada.
 *
 * O layout aceita dez casas em vUnCom justamente porque a SEFAZ confere se
 * `qCom × vUnCom` reconstrói `vProd`. Com preço em centavos e quilo com duas
 * casas, essa conta quase nunca fecha: 1.000,55 kg a R$ 2,50 dá R$ 2.501,375,
 * que vira R$ 2.501,38 no total cobrado e deixa o item devendo meio centavo.
 *
 * Quem manda é o VALOR TOTAL, porque foi ele que o comprador pagou e é ele que
 * está no extrato do pagamento. Então: se o preço unitário declarado reconstrói
 * o total exatamente, ele é usado como veio; se não reconstrói, o unitário é
 * derivado do total com as casas extras que o layout permite. Assim o item
 * fecha com o total, e o total fecha com a cobrança.
 */
function valorUnitarioXml(item: ItemFiscal): string {
  const quantidade = Number(item.quantidadeKg);
  const totalCentavos = Math.round(Number(item.valorTotalCentavos) || 0);
  const unitarioCentavos = Math.round(Number(item.valorUnitarioCentavos) || 0);

  if (!Number.isFinite(quantidade) || quantidade <= 0) {
    return decimalXml(unitarioCentavos / 100, 2, 10);
  }

  const reconstruido = Math.round(unitarioCentavos * quantidade);
  if (reconstruido === totalCentavos) {
    return decimalXml(unitarioCentavos / 100, 2, 10);
  }

  return decimalXml(totalCentavos / 100 / quantidade, 2, 10);
}

/**
 * dhEmi no formato do layout, com fuso explícito.
 *
 * Montado com os getters UTC sobre o instante já deslocado, e não com
 * `getHours()`, para que o XML não dependa do fuso configurado no servidor.
 */
function dataHoraXml(data: Date): string {
  const instante =
    data instanceof Date && !Number.isNaN(data.getTime()) ? data : new Date();
  const deslocado = new Date(
    instante.getTime() + DESLOCAMENTO_BRASILIA_MINUTOS * 60000,
  );
  const dois = (numero: number) => String(numero).padStart(2, '0');
  return (
    `${deslocado.getUTCFullYear()}-${dois(deslocado.getUTCMonth() + 1)}-${dois(deslocado.getUTCDate())}` +
    `T${dois(deslocado.getUTCHours())}:${dois(deslocado.getUTCMinutes())}:${dois(deslocado.getUTCSeconds())}` +
    '-03:00'
  );
}

/**
 * Código do produto.
 *
 * O marketplace não tem cadastro de produto com código próprio, e cProd é
 * obrigatório. Derivar da categoria mais o número do item dá um código estável
 * dentro da nota e legível para quem for conferir, sem fingir que existe um
 * SKU.
 */
function codigoProduto(item: ItemFiscal, numeroItem: number): string {
  const base = texto(item.categoria, 40)
    .toUpperCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/[^A-Z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
  return texto(`RV-${base || 'RESIDUO'}-${numeroItem}`, MAX_CPROD);
}

/**
 * indIEDest: como o destinatário se apresenta perante o ICMS.
 *
 * 1 contribuinte, 2 isento de inscrição, 9 não contribuinte. Pessoa física sem
 * CNPJ é sempre 9. A tag IE só acompanha o contribuinte — mandar IE junto com
 * indIEDest 9 é rejeição certa.
 */
function indicadorIeDestinatario(destinatario: ParticipanteFiscal): '1' | '2' | '9' {
  const inscricao = texto(destinatario?.inscricaoEstadual, 20).toUpperCase();
  if (!somenteDigitos(destinatario?.cnpj)) return '9';
  if (inscricao === 'ISENTO') return '2';
  if (somenteDigitos(inscricao).length > 0) return '1';
  return '9';
}

function montarEndereco(
  nomeGrupo: 'enderEmit' | 'enderDest',
  participante: ParticipanteFiscal,
): string {
  const endereco =
    (participante && participante.endereco) ||
    ({} as ParticipanteFiscal['endereco']);
  return grupo(nomeGrupo, [
    tag('xLgr', texto(endereco.logradouro, MAX_XLGR)),
    tag('nro', texto(endereco.numero, MAX_NRO)),
    tag('xCpl', texto(endereco.complemento, MAX_XCPL)),
    tag('xBairro', texto(endereco.bairro, MAX_XBAIRRO)),
    tag('cMun', somenteDigitos(endereco.codigoIbge)),
    tag('xMun', texto(endereco.municipio, MAX_XMUN)),
    tag('UF', texto(endereco.uf, 2).toUpperCase()),
    tag('CEP', somenteDigitos(endereco.cep)),
    tag('cPais', CODIGO_PAIS_BRASIL),
    tag('xPais', NOME_PAIS_BRASIL),
    tag('fone', somenteDigitos(participante?.telefone)),
  ]);
}

/**
 * O grupo de impostos do item.
 *
 * Interna: ICMS51 (diferido). Interestadual: ICMS90 zerado, com a lacuna
 * declarada em infCpl. Ver o cabeçalho do arquivo para o porquê de cada um.
 */
function montarImposto(item: ItemFiscal, operacaoInterna: boolean): string {
  const origem = texto(item.origem, 1) || '0';

  const icms = operacaoInterna
    ? grupo('ICMS51', [
        tag('orig', origem),
        tag('CST', '51'),
        tag('modBC', '3'),
        tag('vBC', valorXml(0)),
        tag('pICMS', decimalXml(0, 4, 4)),
        tag('vICMS', valorXml(0)),
      ])
    : grupo('ICMS90', [
        tag('orig', origem),
        tag('CST', '90'),
        tag('modBC', '3'),
        tag('vBC', valorXml(0)),
        tag('pICMS', decimalXml(0, 4, 4)),
        tag('vICMS', valorXml(0)),
      ]);

  return grupo('imposto', [
    grupo('ICMS', [icms]),
    // PISNT e COFINSNT não têm campo de valor no layout: o CST 07 já diz que
    // não há contribuição a recolher.
    grupo('PIS', [grupo('PISNT', [tag('CST', '07')])]),
    grupo('COFINS', [grupo('COFINSNT', [tag('CST', '07')])]),
  ]);
}

function montarDetalhe(
  item: ItemFiscal,
  numeroItem: number,
  operacaoInterna: boolean,
): string {
  const unidade = texto(item.unidadeComercial, 6).toUpperCase() || 'KG';
  const quantidade = quantidadeXml(item.quantidadeKg);
  const unitario = valorUnitarioXml(item);
  const total = valorXml(item.valorTotalCentavos);

  const produto = grupo('prod', [
    tag('cProd', codigoProduto(item, numeroItem)),
    // Sem GTIN: resíduo não tem código de barras de produto. 'SEM GTIN' é o
    // literal que o layout manda usar nesse caso.
    tag('cEAN', 'SEM GTIN'),
    tag('xProd', texto(item.descricao, MAX_XPROD)),
    tag('NCM', somenteDigitos(item.ncm)),
    tag('CFOP', somenteDigitos(item.cfop)),
    tag('uCom', unidade),
    tag('qCom', quantidade),
    tag('vUnCom', unitario),
    tag('vProd', total),
    tag('cEANTrib', 'SEM GTIN'),
    tag('uTrib', unidade),
    tag('qTrib', quantidade),
    tag('vUnTrib', unitario),
    // indTot 1: o valor do item compõe o total da nota.
    tag('indTot', '1'),
  ]);

  return grupo(
    'det',
    [produto, montarImposto(item, operacaoInterna)],
    { nItem: String(numeroItem) },
  );
}

/**
 * As informações complementares — onde este documento conta a verdade sobre si.
 *
 * Aqui entram, nesta ordem: o aviso de que não tem valor fiscal, o aviso de que
 * não foi assinado nem transmitido, o nome REAL do destinatário (que não pode
 * estar em dest/xNome por causa da regra de homologação), o regime tributário
 * aplicado, as pendências da emissão e as observações do serviço.
 */
function montarInformacoesComplementares(
  entrada: EntradaEmissao,
  operacaoInterna: boolean,
  somaItensCentavos: number,
): string {
  const destinatario = entrada.destinatario;
  const documentoDestinatario =
    somenteDigitos(destinatario?.cnpj) || somenteDigitos(destinatario?.cpf);

  const linhas: string[] = [
    AVISO_SEM_VALOR_FISCAL,
    AVISO_SEM_TRANSMISSAO,
    AVISO_TRIBUTACAO_NAO_VALIDADA,
    `DESTINATARIO REAL: ${texto(destinatario?.nome, MAX_XNOME) || 'NAO INFORMADO'}` +
      (documentoDestinatario ? ` - DOCUMENTO ${documentoDestinatario}` : ''),
    operacaoInterna ? MOTIVO_DIFERIMENTO : AVISO_INTERESTADUAL,
    AVISO_PIS_COFINS,
    `REFERENCIA INTERNA: ${texto(entrada.referencia, 60)}`,
  ];

  const crt = entrada.emitente?.crt;
  if (crt === '1' || crt === '2') {
    linhas.push(
      'EMITENTE OPTANTE PELO SIMPLES NACIONAL: O LAYOUT EXIGIRIA GRUPO ICMSSN COM CSOSN, QUE ESTA MONTAGEM NAO IMPLEMENTA, E O ICMS SAIU EM GRUPO DE CST.',
    );
  }

  // Divergência entre o total declarado e a soma das linhas é defeito de quem
  // montou a entrada. O XML fecha pela soma das linhas (é o que a SEFAZ
  // confere), e a divergência fica registrada aqui em vez de sumir.
  const declarado = Math.round(Number(entrada.valorProdutosCentavos) || 0);
  if (declarado !== somaItensCentavos) {
    linhas.push(
      `DIVERGENCIA: VALOR DE PRODUTOS INFORMADO ${valorXml(declarado)} DIFERE DA SOMA DOS ITENS ${valorXml(somaItensCentavos)}; PREVALECEU A SOMA DOS ITENS.`,
    );
  }

  const pendencias = (entrada.pendencias || []).filter((p) => !!p);
  if (pendencias.length > 0) {
    linhas.push(`PENDENCIAS DA EMISSAO: ${pendencias.join('; ')}`);
  }

  const observacoes = texto(entrada.observacoes, 500);
  if (observacoes) linhas.push(`OBSERVACOES: ${observacoes}`);

  return texto(linhas.join(' | '), MAX_INFCPL);
}

/**
 * Monta o XML.
 *
 * A chave chega pronta (ver nfe/chave-acesso.ts) e é ela quem manda em dois
 * campos do grupo ide: cNF e cDV são LIDOS da chave, não recalculados. São os
 * mesmos oito dígitos aleatórios e o mesmo dígito verificador que já estão nas
 * posições 36 a 44 dela; recalcular por fora abriria a chance de o XML dizer um
 * cNF e a chave dizer outro, que é a Rejeição 502 (chave de acesso inconsistente
 * com os dados da NF-e).
 */
export function montarXmlNfe(entrada: EntradaEmissao, chave: string): string {
  const chaveLimpa = somenteDigitos(chave);
  const chaveValida = chaveLimpa.length === 44;

  // Posições 36-43 (cNF) e 44 (cDV) da chave, em índice zero-based.
  const codigoNumerico = chaveValida ? chaveLimpa.slice(35, 43) : '';
  const digitoVerificadorChave = chaveValida ? chaveLimpa.slice(43, 44) : '';

  const emitente = entrada.emitente;
  const destinatario = entrada.destinatario;

  const ufEmitente = texto(emitente?.endereco?.uf, 2).toUpperCase();
  const ufDestinatario = texto(destinatario?.endereco?.uf, 2).toUpperCase();
  // A decisão vem de `resolverOperacao`, do catálogo, e NÃO é recalculada
  // aqui. Era recalculada, com outra regra, e as duas discordavam quando a UF
  // estava vazia: o CFOP saía 5101 (interna) e o resto do XML saía como
  // interestadual. A nota de 20/09/2026 saiu assim.
  //
  // Enquanto houver duas contas para a mesma pergunta, elas vão divergir de
  // novo. Uma conta, um lugar.
  const { interna: operacaoInterna } = resolverOperacao(
    ufEmitente,
    ufDestinatario,
  );

  const itens = Array.isArray(entrada.itens) ? entrada.itens : [];
  const detalhes = itens.map((item, indice) =>
    montarDetalhe(item, indice + 1, operacaoInterna),
  );

  const somaItensCentavos = itens.reduce(
    (soma, item) => soma + Math.round(Number(item.valorTotalCentavos) || 0),
    0,
  );
  const freteCentavos = Math.round(Number(entrada.valorFreteCentavos) || 0);
  // vNF fecha pela conta do layout, e não por entrada.valorTotalCentavos: aqui
  // não há desconto, seguro nem outras despesas, então é produtos mais frete.
  const totalNotaCentavos = somaItensCentavos + freteCentavos;

  const ide = grupo('ide', [
    tag('cUF', CODIGO_UF_MG),
    tag('cNF', codigoNumerico),
    tag('natOp', NATUREZA_OPERACAO),
    tag('mod', MODELO_NFE),
    tag('serie', String(Number(entrada.serie) || 0)),
    tag('nNF', String(Number(entrada.numero) || 0)),
    tag('dhEmi', dataHoraXml(entrada.emitidoEm)),
    // tpNF 1: saída. O vendedor do resíduo é quem emite.
    tag('tpNF', '1'),
    tag('idDest', operacaoInterna ? '1' : '2'),
    // Fato gerador ocorre no município do emitente (saída da mercadoria).
    tag('cMunFG', somenteDigitos(emitente?.endereco?.codigoIbge)),
    tag('tpImp', '1'),
    // tpEmis 1: emissão normal. Contingência não faz sentido em simulação.
    tag('tpEmis', '1'),
    tag('cDV', digitoVerificadorChave),
    tag('tpAmb', TP_AMB_HOMOLOGACAO),
    tag('finNFe', '1'),
    // indFinal 0: o destinatário é reciclador, compra para industrializar.
    tag('indFinal', '0'),
    // indPres 9: operação não presencial, fora as demais hipóteses.
    tag('indPres', '9'),
    tag('procEmi', '0'),
    tag('verProc', VERSAO_APLICATIVO),
  ]);

  const emit = grupo('emit', [
    tag('CNPJ', somenteDigitos(emitente?.cnpj)),
    tag('xNome', texto(emitente?.nome, MAX_XNOME)),
    // xFant não é emitido: o cadastro não guarda nome fantasia, e repetir a
    // razão social ali seria preencher campo com dado que não existe.
    montarEndereco('enderEmit', emitente),
    tag('IE', somenteDigitos(emitente?.inscricaoEstadual)),
    tag('CRT', texto(emitente?.crt, 1) || '3'),
  ]);

  const indIeDest = indicadorIeDestinatario(destinatario);
  const cnpjDestinatario = somenteDigitos(destinatario?.cnpj);
  const dest = grupo('dest', [
    cnpjDestinatario
      ? tag('CNPJ', cnpjDestinatario)
      : tag('CPF', somenteDigitos(destinatario?.cpf)),
    // REGRA DE HOMOLOGAÇÃO: literal exato, nunca o nome verdadeiro. Ver o
    // cabeçalho do arquivo. O nome real está em infCpl.
    tag('xNome', LITERAL_HOMOLOGACAO),
    montarEndereco('enderDest', destinatario),
    tag('indIEDest', indIeDest),
    indIeDest === '1'
      ? tag('IE', somenteDigitos(destinatario?.inscricaoEstadual))
      : '',
    tag('email', texto(destinatario?.email, 60)),
  ]);

  const total = grupo('total', [
    grupo('ICMSTot', [
      tag('vBC', valorXml(0)),
      tag('vICMS', valorXml(0)),
      tag('vICMSDeson', valorXml(0)),
      tag('vFCP', valorXml(0)),
      tag('vBCST', valorXml(0)),
      tag('vST', valorXml(0)),
      tag('vFCPST', valorXml(0)),
      tag('vFCPSTRet', valorXml(0)),
      tag('vProd', valorXml(somaItensCentavos)),
      tag('vFrete', valorXml(freteCentavos)),
      tag('vSeg', valorXml(0)),
      tag('vDesc', valorXml(0)),
      tag('vII', valorXml(0)),
      tag('vIPI', valorXml(0)),
      tag('vIPIDevol', valorXml(0)),
      tag('vPIS', valorXml(0)),
      tag('vCOFINS', valorXml(0)),
      tag('vOutro', valorXml(0)),
      tag('vNF', valorXml(totalNotaCentavos)),
    ]),
  ]);

  const transp = grupo('transp', [
    tag('modFrete', entrada.modalidadeFrete || '9'),
  ]);

  const infAdic = grupo('infAdic', [
    tag(
      'infCpl',
      montarInformacoesComplementares(entrada, operacaoInterna, somaItensCentavos),
    ),
  ]);

  const infNFe = grupo(
    'infNFe',
    [ide, emit, dest, ...detalhes, total, transp, infAdic],
    { versao: VERSAO_LAYOUT, Id: `NFe${chaveLimpa}` },
  );

  // Sem `Signature` depois do infNFe, e sem `nfeProc` em volta do NFe: as duas
  // ausências são o documento dizendo que não foi assinado nem autorizado.
  return (
    '<?xml version="1.0" encoding="UTF-8"?>' +
    grupo('NFe', [infNFe], { xmlns: 'http://www.portalfiscal.inf.br/nfe' })
  );
}
