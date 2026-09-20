import {
  EntradaEmissao,
  ItemFiscal,
  ParticipanteFiscal,
} from '../provedores/provedor-documentos';
import { LITERAL_HOMOLOGACAO, montarXmlNfe } from './montar-xml-nfe';

/**
 * O que estes testes guardam.
 *
 * Não é a formatação do XML: é o punhado de regras que, se quebrarem, fazem o
 * documento mentir ou serem rejeitadas pela SEFAZ. Em ordem de gravidade:
 *
 *   1. O nome verdadeiro do destinatário NÃO pode estar em dest/xNome (Rejeição
 *      598), e precisa estar em infCpl — senão o documento perde a informação.
 *   2. Os totais têm de fechar com a soma dos itens (Rejeição 610).
 *   3. O Id do infNFe tem de ser 'NFe' + chave (Rejeição 502).
 *   4. Não pode existir Signature: se um dia aparecer um, é porque alguém achou
 *      que estava assinando de verdade, e não está.
 *   5. Texto digitado pelo vendedor tem de sair escapado, senão um '&' no nome
 *      do material quebra o XML inteiro.
 */

const CHAVE_EXEMPLO =
  '31' + // cUF
  '2609' + // AAMM
  '12345678000199' + // CNPJ emitente
  '55' + // modelo
  '001' + // série
  '000000123' + // nNF
  '1' + // tpEmis
  '12345678' + // cNF
  '7'; // cDV

const NOME_REAL_DESTINATARIO = 'RECICLADORA HORIZONTE LTDA';

function participante(
  papel: ParticipanteFiscal['papel'],
  parcial: Partial<ParticipanteFiscal>,
): ParticipanteFiscal {
  return {
    papel,
    nome: 'PARTICIPANTE',
    cnpj: '',
    inscricaoEstadual: null,
    crt: '3',
    endereco: {
      logradouro: 'RUA DAS ACACIAS',
      numero: '100',
      complemento: null,
      bairro: 'CENTRO',
      municipio: 'BELO HORIZONTE',
      codigoIbge: '3106200',
      uf: 'MG',
      cep: '30110-000',
    },
    ...parcial,
  } as ParticipanteFiscal;
}

function item(parcial: Partial<ItemFiscal>): ItemFiscal {
  return {
    descricao: 'Sucata de ferro fundido',
    categoria: 'metal',
    ncm: '72044100',
    cfop: '5102',
    unidadeComercial: 'KG',
    origem: '0',
    codigoResiduoIbama: '120101',
    classeNbr: 'IIB',
    estadoFisico: 'solido',
    acondicionamento: 'granel',
    tecnologia: 'reciclagem',
    unidadeMtr: 'kg',
    quantidadeKg: 100,
    valorUnitarioCentavos: 250,
    valorTotalCentavos: 25000,
    ...parcial,
  };
}

function entradaExemplo(parcial: Partial<EntradaEmissao> = {}): EntradaEmissao {
  const itens = parcial.itens ?? [item({})];
  const valorProdutos = itens.reduce((s, i) => s + i.valorTotalCentavos, 0);
  const valorFrete = parcial.valorFreteCentavos ?? 8000;

  return {
    referencia: 'RV-COLETA-123',
    tipo: 'nfe',
    emitente: participante('emitente', {
      nome: 'METALURGICA SAO JOAO LTDA',
      cnpj: '12345678000199',
      inscricaoEstadual: '0621234560012',
      crt: '3',
      telefone: '31999990000',
    }),
    destinatario: participante('destinatario', {
      nome: NOME_REAL_DESTINATARIO,
      cnpj: '98765432000188',
      inscricaoEstadual: '0629876540011',
      email: 'fiscal@reciclhorizonte.com.br',
    }),
    transportador: null,
    itens,
    valorProdutosCentavos: valorProdutos,
    valorFreteCentavos: valorFrete,
    valorTotalCentavos: valorProdutos + valorFrete,
    modalidadeFrete: '0',
    numero: 123,
    serie: 1,
    emitidoEm: new Date('2026-09-18T14:30:00.000Z'),
    pendencias: [],
    observacoes: null,
    ...parcial,
  };
}

/** Conteúdo da primeira ocorrência de uma tag. */
function conteudoDaTag(xml: string, nome: string): string {
  const achado = new RegExp(
    `<${nome}(?:\\s[^>]*)?>([\\s\\S]*?)</${nome}>`,
  ).exec(xml);
  return achado ? achado[1] : null;
}

/** Os blocos <det>, na ordem em que aparecem, com o nItem de cada um. */
function detalhes(xml: string): { nItem: string; corpo: string }[] {
  const encontrados: { nItem: string; corpo: string }[] = [];
  const padrao = /<det nItem="(\d+)">([\s\S]*?)<\/det>/g;
  let achado = padrao.exec(xml);
  while (achado) {
    encontrados.push({ nItem: achado[1], corpo: achado[2] });
    achado = padrao.exec(xml);
  }
  return encontrados;
}

function centavos(valorDoXml: string): number {
  return Math.round(parseFloat(valorDoXml) * 100);
}

describe('montarXmlNfe — a regra de homologação', () => {
  it('põe o literal exato da NT 2011/002 em dest/xNome', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);
    const dest = conteudoDaTag(xml, 'dest');

    expect(conteudoDaTag(dest, 'xNome')).toBe(
      'NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL',
    );
    // A constante exportada e o literal cobrado pela SEFAZ são a mesma coisa.
    expect(LITERAL_HOMOLOGACAO).toBe(
      'NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL',
    );
  });

  it('não deixa o nome real do destinatário em dest, e o guarda em infCpl', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);

    const dest = conteudoDaTag(xml, 'dest');
    expect(dest).not.toContain(NOME_REAL_DESTINATARIO);

    const infCpl = conteudoDaTag(xml, 'infCpl');
    expect(infCpl).toContain(NOME_REAL_DESTINATARIO);
    expect(infCpl).toContain('98765432000188');
  });

  it('emite em ambiente de teste: tpAmb 2 e modelo 55', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);
    const ide = conteudoDaTag(xml, 'ide');

    expect(conteudoDaTag(ide, 'tpAmb')).toBe('2');
    expect(conteudoDaTag(ide, 'mod')).toBe('55');
  });
});

describe('montarXmlNfe — a chave e a identificação', () => {
  it('usa a chave recebida no Id do infNFe, sem remontá-la', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);

    expect(xml).toContain(`Id="NFe${CHAVE_EXEMPLO}"`);
    expect(xml).toContain('versao="4.00"');
  });

  it('lê cNF e cDV da própria chave, para os dois nunca divergirem', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);
    const ide = conteudoDaTag(xml, 'ide');

    expect(conteudoDaTag(ide, 'cNF')).toBe('12345678');
    expect(conteudoDaTag(ide, 'cDV')).toBe('7');
    expect(conteudoDaTag(ide, 'nNF')).toBe('123');
    expect(conteudoDaTag(ide, 'serie')).toBe('1');
  });

  it('carimba dhEmi com o fuso de Brasília, qualquer que seja o fuso do servidor', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);

    // 14:30 UTC é 11:30 em Brasília.
    expect(conteudoDaTag(xml, 'dhEmi')).toBe('2026-09-18T11:30:00-03:00');
  });
});

describe('montarXmlNfe — os itens e os totais', () => {
  it('gera um det por item, com nItem sequencial a partir de 1', () => {
    const xml = montarXmlNfe(
      entradaExemplo({
        itens: [
          item({ descricao: 'Sucata de ferro', valorTotalCentavos: 25000 }),
          item({
            descricao: 'Aparas de papelao',
            categoria: 'papel',
            valorTotalCentavos: 13000,
            valorUnitarioCentavos: 130,
          }),
          item({
            descricao: 'PET pos-consumo',
            categoria: 'plastico',
            valorTotalCentavos: 9000,
            valorUnitarioCentavos: 90,
          }),
        ],
      }),
      CHAVE_EXEMPLO,
    );

    const itens = detalhes(xml);
    expect(itens).toHaveLength(3);
    expect(itens.map((d) => d.nItem)).toEqual(['1', '2', '3']);
  });

  it('faz o vProd do total bater com a soma dos vProd dos itens', () => {
    const xml = montarXmlNfe(
      entradaExemplo({
        itens: [
          item({ valorTotalCentavos: 25000 }),
          item({ valorTotalCentavos: 13033, valorUnitarioCentavos: 130 }),
        ],
      }),
      CHAVE_EXEMPLO,
    );

    const somaDosItens = detalhes(xml).reduce(
      (soma, d) => soma + centavos(conteudoDaTag(d.corpo, 'vProd')),
      0,
    );
    const totais = conteudoDaTag(xml, 'ICMSTot');

    expect(somaDosItens).toBe(38033);
    expect(centavos(conteudoDaTag(totais, 'vProd'))).toBe(somaDosItens);
  });

  it('fecha vNF como vProd mais vFrete', () => {
    const xml = montarXmlNfe(
      entradaExemplo({ valorFreteCentavos: 8000 }),
      CHAVE_EXEMPLO,
    );
    const totais = conteudoDaTag(xml, 'ICMSTot');

    const vProd = centavos(conteudoDaTag(totais, 'vProd'));
    const vFrete = centavos(conteudoDaTag(totais, 'vFrete'));
    const vNF = centavos(conteudoDaTag(totais, 'vNF'));

    expect(vFrete).toBe(8000);
    expect(vNF).toBe(vProd + vFrete);
  });

  it('deriva o valor unitário do total quando o preço em centavos não o reconstrói', () => {
    // 1.000,55 kg a R$ 2,50 dá 2.501,375, que não fecha em centavos.
    const xml = montarXmlNfe(
      entradaExemplo({
        itens: [
          item({
            quantidadeKg: 1000.55,
            valorUnitarioCentavos: 250,
            valorTotalCentavos: 250139,
          }),
        ],
      }),
      CHAVE_EXEMPLO,
    );

    const prod = conteudoDaTag(xml, 'prod');
    const quantidade = parseFloat(conteudoDaTag(prod, 'qCom'));
    const unitario = parseFloat(conteudoDaTag(prod, 'vUnCom'));

    expect(conteudoDaTag(prod, 'qCom')).toBe('1000.5500');
    expect(centavos(conteudoDaTag(prod, 'vProd'))).toBe(250139);
    // O item reconstrói o total dentro do centavo.
    expect(Math.round(quantidade * unitario * 100)).toBe(250139);
  });
});

describe('montarXmlNfe — a tributação', () => {
  it('operação dentro de MG sai com ICMS diferido, CST 51', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);

    expect(conteudoDaTag(xml, 'ICMS51')).not.toBeNull();
    expect(conteudoDaTag(xml, 'ICMS90')).toBeNull();
    expect(conteudoDaTag(conteudoDaTag(xml, 'ICMS51'), 'CST')).toBe('51');
    expect(conteudoDaTag(xml, 'idDest')).toBe('1');
    expect(conteudoDaTag(xml, 'infCpl')).toContain('ART. 150');
  });

  it('operação para fora de MG sai com CST 90 e declara que não apurou', () => {
    const xml = montarXmlNfe(
      entradaExemplo({
        destinatario: participante('destinatario', {
          nome: NOME_REAL_DESTINATARIO,
          cnpj: '98765432000188',
          inscricaoEstadual: '111222333444',
          endereco: {
            logradouro: 'AVENIDA PAULISTA',
            numero: '1000',
            complemento: null,
            bairro: 'BELA VISTA',
            municipio: 'SAO PAULO',
            codigoIbge: '3550308',
            uf: 'SP',
            cep: '01310-100',
          },
        }),
      }),
      CHAVE_EXEMPLO,
    );

    expect(conteudoDaTag(xml, 'ICMS90')).not.toBeNull();
    expect(conteudoDaTag(xml, 'ICMS51')).toBeNull();
    expect(conteudoDaTag(conteudoDaTag(xml, 'ICMS90'), 'CST')).toBe('90');
    expect(conteudoDaTag(xml, 'idDest')).toBe('2');
    expect(conteudoDaTag(xml, 'infCpl')).toContain(
      'TRIBUTACAO INTERESTADUAL NAO FOI APURADA',
    );
  });

  it('PIS e COFINS saem com CST 07', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);

    expect(conteudoDaTag(conteudoDaTag(xml, 'PISNT'), 'CST')).toBe('07');
    expect(conteudoDaTag(conteudoDaTag(xml, 'COFINSNT'), 'CST')).toBe('07');
  });
});

describe('montarXmlNfe — o que o documento confessa', () => {
  it('não tem assinatura, e não pode passar a ter sem ninguém perceber', () => {
    const xml = montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO);

    expect(xml).not.toContain('<Signature');
    expect(xml).not.toContain('SignedInfo');
    expect(xml).not.toContain('<nfeProc');
    expect(xml).not.toContain('<protNFe');
  });

  it('avisa em infCpl que não foi assinado nem transmitido', () => {
    const infCpl = conteudoDaTag(
      montarXmlNfe(entradaExemplo(), CHAVE_EXEMPLO),
      'infCpl',
    );

    expect(infCpl).toContain('SEM VALOR FISCAL');
    expect(infCpl).toContain('NAO TRANSMITIDO A SEFAZ');
    expect(infCpl).toContain('NAO FOI VALIDADA POR CONTADOR');
  });

  it('leva as pendências da emissão para dentro do XML', () => {
    const xml = montarXmlNfe(
      entradaExemplo({
        pendencias: [
          'CNPJ do destinatario ausente',
          'Codigo IBGE do municipio do emitente ausente',
        ],
      }),
      CHAVE_EXEMPLO,
    );

    const infCpl = conteudoDaTag(xml, 'infCpl');
    expect(infCpl).toContain('PENDENCIAS DA EMISSAO');
    expect(infCpl).toContain('CNPJ do destinatario ausente');
    expect(infCpl).toContain('Codigo IBGE do municipio do emitente ausente');
  });
});

describe('montarXmlNfe — texto vindo do vendedor', () => {
  it('escapa os caracteres especiais da descrição do material', () => {
    const xml = montarXmlNfe(
      entradaExemplo({
        itens: [
          item({
            descricao: `Aparas & sucata <mista> "grau A" da 'linha 2'`,
          }),
        ],
      }),
      CHAVE_EXEMPLO,
    );

    const xProd = conteudoDaTag(conteudoDaTag(xml, 'prod'), 'xProd');

    expect(xProd).toBe(
      'Aparas &amp; sucata &lt;mista&gt; &quot;grau A&quot; da &apos;linha 2&apos;',
    );
    // O que quebraria o XML não pode ter sobrado em lugar nenhum.
    expect(xml).not.toContain('<mista>');
    expect(xml).not.toContain('&amp;lt;');
  });
});
