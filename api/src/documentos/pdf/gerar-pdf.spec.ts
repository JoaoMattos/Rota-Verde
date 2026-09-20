import { montarXmlNfe } from '../nfe/montar-xml-nfe';
import { montarChaveAcesso } from '../nfe/chave-acesso';
import { montarManifesto } from '../mtr/montar-mtr';
import { classificar } from '../catalogo-residuos';
import { lerXmlNfe } from './ler-xml-nfe';
import { gerarPdfDanfe, gerarPdfMtr } from './gerar-pdf';
import type {
  EntradaEmissao,
  ParticipanteFiscal,
} from '../provedores/provedor-documentos';

/**
 * O extrator do XML só é confiável enquanto concordar com o montador. Por isso
 * estes testes NÃO usam XML escrito à mão: montam com `montarXmlNfe` e leem de
 * volta. Se o montador mudar uma tag de lugar, é aqui que quebra.
 */

function parte(papel: any, nome: string, uf: string): ParticipanteFiscal {
  return {
    papel,
    nome,
    cnpj: '12345678000195',
    inscricaoEstadual: '0623456780012',
    crt: '3',
    endereco: {
      logradouro: 'Rua das Industrias',
      numero: '400',
      bairro: 'Serra Verde',
      municipio: 'Belo Horizonte',
      codigoIbge: '3106200',
      uf,
      cep: '31630901',
    },
    responsavelNome: 'Joao Vitor',
    responsavelCargo: 'Gerente',
  };
}

function entradaDe(tipo: 'nfe' | 'mtr'): EntradaEmissao {
  const c = classificar('metal', 'MG', 'MG');
  return {
    referencia: 'RV-COLETA-77',
    tipo,
    emitente: parte('emitente', 'Metalurgica Serra Verde Ltda', 'MG'),
    destinatario: parte('destinatario', 'Recicladora Boa Vista SA', 'MG'),
    transportador: parte('transportador', 'Metalurgica Serra Verde Ltda', 'MG'),
    itens: [
      {
        descricao: 'Sucata de ferro & aco <prensada>',
        categoria: 'metal',
        ncm: c.ncm,
        cfop: c.cfop,
        unidadeComercial: c.unidadeComercial,
        origem: c.origem,
        codigoResiduoIbama: c.codigoResiduoIbama,
        classeNbr: c.classeNbr,
        estadoFisico: c.estadoFisico,
        acondicionamento: c.acondicionamento,
        tecnologia: c.tecnologia,
        unidadeMtr: c.unidadeMtr,
        quantidadeKg: 1200,
        valorUnitarioCentavos: 42,
        valorTotalCentavos: 50400,
      },
    ],
    valorProdutosCentavos: 50400,
    valorFreteCentavos: 8000,
    valorTotalCentavos: 58400,
    modalidadeFrete: '0',
    numero: 7,
    serie: 1,
    emitidoEm: new Date('2026-09-20T15:00:00-03:00'),
    pendencias: ['CFOP nao validado por contador'],
  };
}

const CHAVE = montarChaveAcesso({
  cUF: '31',
  aamm: '2609',
  cnpj: '12345678000195',
  mod: '55',
  serie: '1',
  nNF: '7',
  tpEmis: '1',
  cNF: '40021999',
});

describe('lerXmlNfe — lê de volta o que montarXmlNfe escreveu', () => {
  const xml = montarXmlNfe(entradaDe('nfe'), CHAVE);
  const d = lerXmlNfe(xml);

  it('recupera a chave do atributo Id', () => {
    expect(d.chave).toBe(CHAVE);
    expect(d.chave).toHaveLength(44);
  });

  it('recupera número, série e ambiente', () => {
    expect(d.numero).toBe('7');
    expect(d.serie).toBe('1');
    expect(d.ambiente).toBe('2');
  });

  it('recupera emitente e destinatário com endereço', () => {
    expect(d.emitente.nome).toBe('Metalurgica Serra Verde Ltda');
    expect(d.emitente.endereco.municipio).toBe('Belo Horizonte');
    expect(d.emitente.endereco.uf).toBe('MG');
    // dest/xNome carrega o literal de homologação, não o nome real
    expect(d.destinatario.nome).toContain('HOMOLOGACAO');
  });

  it('recupera os itens, desescapando o que o XML escapou', () => {
    expect(d.itens).toHaveLength(1);
    // '&' e '<' saíram escapados no XML e voltam como texto
    expect(d.itens[0].descricao).toBe('Sucata de ferro & aco <prensada>');
    expect(d.itens[0].cfop).toBe('5101');
  });

  it('recupera os totais', () => {
    expect(d.valorProdutos).toBe('504.00');
    expect(d.valorFrete).toBe('80.00');
    expect(d.valorTotal).toBe('584.00');
  });

  it('sabe que o documento não tem protocolo nem assinatura', () => {
    expect(d.protocolo).toBe('');
    expect(d.assinado).toBe(false);
  });
});

describe('gerarPdfDanfe', () => {
  it('produz um PDF de verdade', async () => {
    const pdf = await gerarPdfDanfe(montarXmlNfe(entradaDe('nfe'), CHAVE));
    expect(pdf.subarray(0, 5).toString('latin1')).toBe('%PDF-');
    expect(pdf.length).toBeGreaterThan(1000);
  });

  it('não quebra com XML vazio ou lixo', async () => {
    await expect(gerarPdfDanfe('')).resolves.toBeInstanceOf(Buffer);
    await expect(gerarPdfDanfe('<nada/>')).resolves.toBeInstanceOf(Buffer);
  });
});

describe('gerarPdfMtr', () => {
  it('produz um PDF de verdade a partir do manifesto', async () => {
    const manifesto = JSON.stringify(montarManifesto(entradaDe('mtr')));
    const pdf = await gerarPdfMtr(manifesto, 'SIMULACAO-123');
    expect(pdf.subarray(0, 5).toString('latin1')).toBe('%PDF-');
    expect(pdf.length).toBeGreaterThan(1000);
  });

  it('não quebra com JSON inválido', async () => {
    await expect(gerarPdfMtr('isto nao e json', null)).resolves.toBeInstanceOf(Buffer);
  });
});

describe('o impresso nunca sai sem a tarja', () => {
  // A tarja e o que impede alguem de confundir isto com documento valido, e
  // por isso ela e testada: nao basta o PDF existir.
  //
  // Os PDFs deste bloco sao gerados SEM COMPRESSAO (`comprimir: false`). Em
  // producao eles saem comprimidos; aqui nao, porque recortar stream Flate de
  // um buffer binario para conferir texto e fragil — o proprio dado
  // comprimido contem as sequencias que servem de fronteira ao recorte, e
  // duas tentativas de extrator acusaram ausencia de texto que estava
  // impresso. O caminho de desenho e o mesmo; muda so a codificacao do fluxo.
  //
  // Mesmo sem compressao o pdfkit nao grava texto legivel: emite os
  // caracteres em hexadecimal, em `[<hex> kern <hex>] TJ` quando ha ajuste de
  // espacamento e `<hex> Tj` quando nao ha. Os numeros de kerning ficam no
  // meio das palavras, entao e preciso guardar so os pedacos hexadecimais.
  const decodificarHex = (trecho: string) => {
    let frase = '';
    const hex = /<([0-9a-fA-F]+)>/g;
    let h: RegExpExecArray | null;
    while ((h = hex.exec(trecho)) !== null) {
      frase += Buffer.from(h[1], 'hex').toString('latin1');
    }
    return frase;
  };

  const textoDoPdf = (pdf: Buffer): string =>
    pdf
      .toString('latin1')
      .replace(
        /\[([^\]]*)\]\s*TJ|(<[0-9a-fA-F]+>)\s*Tj/g,
        (_, arranjo: string | undefined, solto: string | undefined) =>
          '\n' + decodificarHex(arranjo ?? solto ?? ''),
      );

  // Compara IGNORANDO espaço em branco dos dois lados, e não apenas
  // colapsando-o.
  //
  // Em texto justificado o pdfkit não escreve o espaço como caractere: ele
  // posiciona a próxima palavra. O parágrafo do rodapé do MTR sai da extração
  // como `EsteimpressoNAOfoiregistrado...`, tudo grudado. Colapsar espaço não
  // resolve porque não há espaço nenhum para colapsar.
  //
  // A asserção fica um pouco mais fraca — não prova o espaçamento — e isso é
  // aceitável: o que está sendo testado é que a frase de advertência foi
  // impressa, não como ela foi espaçada.
  const achatar = (t: string) => t.replace(/\s+/g, '');
  const contem = (pdf: Buffer, texto: string) =>
    achatar(textoDoPdf(pdf)).includes(achatar(texto));

  it('no DANFE', async () => {
    const pdf = await gerarPdfDanfe(montarXmlNfe(entradaDe('nfe'), CHAVE), {
      comprimir: false,
    });
    expect(contem(pdf, 'SEM VALOR FISCAL')).toBe(true);
    expect(contem(pdf, 'SEM PROTOCOLO DE AUTORIZACAO')).toBe(true);
    expect(contem(pdf, 'XML NAO ASSINADO DIGITALMENTE')).toBe(true);
  });

  it('no MTR', async () => {
    const manifesto = JSON.stringify(montarManifesto(entradaDe('mtr')));
    const pdf = await gerarPdfMtr(manifesto, 'SIMULACAO-123', { comprimir: false });
    expect(contem(pdf, 'SEM VALOR FISCAL')).toBe(true);
    expect(contem(pdf, 'nao substitui o manifesto oficial')).toBe(true);
  });

  it('o DANFE imprime a chave e o total que vieram do XML', async () => {
    const pdf = await gerarPdfDanfe(montarXmlNfe(entradaDe('nfe'), CHAVE), {
      comprimir: false,
    });
    // a chave sai agrupada de 4 em 4, como o DANFE manda
    expect(contem(pdf, CHAVE.slice(0, 4) + ' ' + CHAVE.slice(4, 8))).toBe(true);
    expect(contem(pdf, '584.00')).toBe(true);
  });
});
