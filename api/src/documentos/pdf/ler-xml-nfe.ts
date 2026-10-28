/**
 * Extrai do XML da NF-e os campos que o DANFE imprime.
 *
 * POR QUE UM EXTRATOR PRÓPRIO E NÃO UM PARSER DE XML DE VERDADE
 *
 * Este módulo lê exclusivamente XML que ESTE sistema gerou, em
 * `montar-xml-nfe.ts`, com estrutura fixa, sem namespace variável, sem
 * atributo fora de ordem e sem CDATA. Para esse caso um extrator por tag é
 * previsível e não acrescenta dependência.
 *
 * O limite está escrito de propósito: no dia em que o sistema passar a
 * RECEBER XML de fora — de um provedor, da SEFAZ, de um upload — este arquivo
 * não serve. Aí entra um parser de verdade, porque XML de terceiro tem
 * namespace, ordem livre e entidade que regex não trata.
 *
 * A prova de que os dois lados concordam é o teste: ele monta um XML com
 * `montarXmlNfe` e lê de volta com este extrator.
 */

export interface ItemDanfe {
  codigo: string;
  descricao: string;
  ncm: string;
  cfop: string;
  unidade: string;
  quantidade: string;
  valorUnitario: string;
  valorTotal: string;
  /** Situacao tributaria do ICMS. A montagem emite 51 (interna) ou 90. */
  cst: string;
  baseIcms: string;
  valorIcms: string;
  aliquotaIcms: string;
  valorIpi: string;
  aliquotaIpi: string;
}

export interface EnderecoDanfe {
  logradouro: string;
  numero: string;
  bairro: string;
  municipio: string;
  uf: string;
  cep: string;
  fone: string;
}

export interface ParteDanfe {
  nome: string;
  documento: string;
  inscricaoEstadual: string;
  endereco: EnderecoDanfe;
}

export interface DadosDanfe {
  chave: string;
  numero: string;
  serie: string;
  emitidoEm: string;
  naturezaOperacao: string;
  /** '1' produção, '2' homologação. */
  ambiente: string;
  emitente: ParteDanfe;
  destinatario: ParteDanfe;
  itens: ItemDanfe[];
  /** tpNF: '0' entrada, '1' saida. O DANFE marca um dos dois no cabecalho. */
  tipoOperacao: string;
  valorProdutos: string;
  valorFrete: string;
  valorTotal: string;
  /** Quadro CALCULO DO IMPOSTO — todos os campos sao obrigatorios no layout. */
  baseIcms: string;
  valorIcms: string;
  baseIcmsSt: string;
  valorIcmsSt: string;
  valorSeguro: string;
  desconto: string;
  outrasDespesas: string;
  valorIpi: string;
  modalidadeFrete: string;
  informacoesComplementares: string;
  /** Sem protocolo o DANFE não vale para acompanhar mercadoria. */
  protocolo: string;
  assinado: boolean;
}

const ENTIDADES: Record<string, string> = {
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&apos;': "'",
  '&#39;': "'",
};

function desescapar(texto: string): string {
  return texto.replace(/&(amp|lt|gt|quot|apos|#39);/g, (e) => ENTIDADES[e] ?? e);
}

/** O conteúdo da primeira ocorrência da tag dentro de `escopo`. */
function tag(escopo: string, nome: string): string {
  const m = new RegExp(`<${nome}>([\\s\\S]*?)</${nome}>`).exec(escopo);
  return m ? desescapar(m[1]).trim() : '';
}

/** O bloco inteiro da tag, com as próprias marcas. Vazio quando não há. */
function bloco(escopo: string, nome: string): string {
  const m = new RegExp(`<${nome}\\b[^>]*>([\\s\\S]*?)</${nome}>`).exec(escopo);
  return m ? m[1] : '';
}

function blocos(escopo: string, nome: string): string[] {
  const achados: string[] = [];
  const re = new RegExp(`<${nome}\\b[^>]*>([\\s\\S]*?)</${nome}>`, 'g');
  let m: RegExpExecArray | null;
  while ((m = re.exec(escopo)) !== null) achados.push(m[1]);
  return achados;
}

function lerParte(escopo: string): ParteDanfe {
  const ender = bloco(escopo, 'enderEmit') || bloco(escopo, 'enderDest');
  return {
    nome: tag(escopo, 'xNome'),
    // A NF-e usa CNPJ ou CPF conforme o participante; um dos dois vem vazio.
    documento: tag(escopo, 'CNPJ') || tag(escopo, 'CPF'),
    inscricaoEstadual: tag(escopo, 'IE'),
    endereco: {
      logradouro: tag(ender, 'xLgr'),
      numero: tag(ender, 'nro'),
      bairro: tag(ender, 'xBairro'),
      municipio: tag(ender, 'xMun'),
      uf: tag(ender, 'UF'),
      cep: tag(ender, 'CEP'),
      fone: tag(ender, 'fone'),
    },
  };
}

export function lerXmlNfe(xml: string): DadosDanfe {
  const texto = String(xml ?? '');
  const infNFe = bloco(texto, 'infNFe');
  const escopo = infNFe || texto;

  const ide = bloco(escopo, 'ide');
  const emit = bloco(escopo, 'emit');
  const dest = bloco(escopo, 'dest');
  const total = bloco(bloco(escopo, 'total'), 'ICMSTot');
  const transp = bloco(escopo, 'transp');

  const idAttr = /<infNFe[^>]*\bId="NFe(\d{44})"/.exec(texto);

  const itens: ItemDanfe[] = blocos(escopo, 'det').map((det) => {
    const prod = bloco(det, 'prod');
    // O grupo do ICMS muda de nome conforme a tributacao (ICMS51 quando a
    // operacao e interna e diferida, ICMS90 quando e interestadual). Ler os
    // dois e a unica forma de a coluna do DANFE nao sair vazia num deles.
    const imposto = bloco(det, 'imposto');
    const icms = bloco(imposto, 'ICMS51') || bloco(imposto, 'ICMS90') || bloco(imposto, 'ICMS');
    const ipi = bloco(bloco(imposto, 'IPI'), 'IPITrib');
    return {
      codigo: tag(prod, 'cProd'),
      descricao: tag(prod, 'xProd'),
      ncm: tag(prod, 'NCM'),
      cfop: tag(prod, 'CFOP'),
      unidade: tag(prod, 'uCom'),
      quantidade: tag(prod, 'qCom'),
      valorUnitario: tag(prod, 'vUnCom'),
      valorTotal: tag(prod, 'vProd'),
      cst: tag(icms, 'CST'),
      baseIcms: tag(icms, 'vBC'),
      valorIcms: tag(icms, 'vICMS'),
      aliquotaIcms: tag(icms, 'pICMS'),
      valorIpi: tag(ipi, 'vIPI'),
      aliquotaIpi: tag(ipi, 'pIPI'),
    };
  });

  return {
    chave: idAttr ? idAttr[1] : '',
    numero: tag(ide, 'nNF'),
    serie: tag(ide, 'serie'),
    emitidoEm: tag(ide, 'dhEmi'),
    naturezaOperacao: tag(ide, 'natOp'),
    ambiente: tag(ide, 'tpAmb'),
    emitente: lerParte(emit),
    destinatario: lerParte(dest),
    itens,
    tipoOperacao: tag(ide, 'tpNF'),
    valorProdutos: tag(total, 'vProd'),
    valorFrete: tag(total, 'vFrete'),
    valorTotal: tag(total, 'vNF'),
    baseIcms: tag(total, 'vBC'),
    valorIcms: tag(total, 'vICMS'),
    baseIcmsSt: tag(total, 'vBCST'),
    valorIcmsSt: tag(total, 'vST'),
    valorSeguro: tag(total, 'vSeg'),
    desconto: tag(total, 'vDesc'),
    outrasDespesas: tag(total, 'vOutro'),
    valorIpi: tag(total, 'vIPI'),
    modalidadeFrete: tag(transp, 'modFrete'),
    informacoesComplementares: tag(bloco(escopo, 'infAdic'), 'infCpl'),
    // Ausentes de propósito no simulado, e o DANFE precisa dizer isso.
    protocolo: tag(texto, 'nProt'),
    assinado: /<Signature\b/.test(texto),
  };
}
