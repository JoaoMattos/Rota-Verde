/**
 * Os dois PDFs: o DANFE da NF-e e o impresso do MTR.
 *
 * GERADO SOB DEMANDA E NÃO GUARDADO — decidido com o autor em 20/09/2026,
 * depois de medir. O PDF nasce aqui no momento do download, vai para o
 * navegador e morre. Não é gravado no banco, nem em disco do servidor, nem
 * em cache.
 *
 * O que sustenta a decisão:
 *
 *   1. O documento legal é o XML. O DANFE é literalmente "Documento Auxiliar"
 *      e não tem valor próprio; a guarda de cinco anos é do XML, que já está
 *      no banco. Guardar o PDF seria guardar um derivado do que já se guarda.
 *   2. Custa pouco: 0,7 ms de CPU medidos, ~21 ms de espera na instância
 *      atual, 3 KB de saída. Contra 2 MB de uma foto de evidência, que o
 *      banco já carrega hoje.
 *   3. Armazenar exigiria armazenamento de objetos, que é a issue #3.
 *
 * O LIMITE DESTA DECISÃO, e ele é real: o PDF é REGERADO a cada visualização.
 * Enquanto este arquivo não mudar, a segunda via é igual à primeira. No dia em
 * que mudar, documentos antigos passam a ser impressos com o layout novo.
 * Para documento fiscal isso é aceitável só porque nenhum destes tem valor
 * fiscal. A correção definitiva está na issue #3: guardar XML, JSON e PDF.
 *
 * Nada aqui calcula dinheiro. Todos os valores vêm prontos do XML, que foi
 * montado a partir de `calculo-financeiro.ts`, em centavos inteiros.
 */

// `import ... from` nao serve aqui: o projeto tem allowSyntheticDefaultImports
// mas NAO tem esModuleInterop, entao o TypeScript aceita a sintaxe e emite
// `pdfkit_1.default`, que e undefined para um modulo CommonJS sem __esModule.
// O tsc passava e so quebrava em tempo de execucao. `import = require` emite o
// require direto e funciona nos dois mundos.
import PDFDocument = require('pdfkit');
import { lerXmlNfe, type DadosDanfe } from './ler-xml-nfe';

/** A faixa que impede alguém de confundir isto com documento válido. */
const TARJA = 'SEM VALOR FISCAL — DOCUMENTO SIMULADO, NAO TRANSMITIDO AO ORGAO';

const MARGEM = 30;
const LARGURA_UTIL = 595.28 - MARGEM * 2;

/**
 * Opcoes internas. Hoje so uma, e ela existe para o TESTE.
 *
 * O pdfkit comprime o fluxo de conteudo com Flate por padrao, e recortar
 * esses streams de um buffer binario para conferir o texto e notoriamente
 * fragil: o proprio dado comprimido contem, por acaso, as sequencias que
 * qualquer recorte usa como fronteira. Duas tentativas de extrator caíram
 * nisso e acusaram ausencia de texto que estava impresso.
 *
 * Com `comprimir: false` o texto fica legivel no PDF e a conferencia passa a
 * ser direta. O caminho de desenho e EXATAMENTE o mesmo; o que muda e so a
 * codificacao do fluxo. Em producao continua comprimido.
 */
export interface OpcoesPdf {
  comprimir?: boolean;
}

function novoDocumento(titulo: string, opcoes?: OpcoesPdf) {
  return new PDFDocument({
    size: 'A4',
    margin: MARGEM,
    info: { Title: titulo },
    compress: opcoes?.comprimir !== false,
  });
}

function paraBuffer(doc: PDFKit.PDFDocument): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const pedacos: Buffer[] = [];
    doc.on('data', (p: Buffer) => pedacos.push(p));
    doc.on('end', () => resolve(Buffer.concat(pedacos)));
    doc.on('error', reject);
    doc.end();
  });
}

function cabecalho(doc: PDFKit.PDFDocument, titulo: string, subtitulo: string) {
  doc.fontSize(13).font('Helvetica-Bold').fillColor('#111').text(titulo, { align: 'center' });
  doc.fontSize(8).font('Helvetica').fillColor('#555').text(subtitulo, { align: 'center' });
  doc.moveDown(0.3);

  // Tarja em caixa, não texto solto: precisa sobreviver a uma impressão em
  // preto e branco e a uma olhada de três segundos.
  const y = doc.y;
  doc.rect(MARGEM, y, LARGURA_UTIL, 18).fillAndStroke('#fdecec', '#c0392b');
  doc.fillColor('#c0392b').fontSize(9).font('Helvetica-Bold')
    .text(TARJA, MARGEM, y + 5, { width: LARGURA_UTIL, align: 'center' });
  doc.y = y + 24;
  doc.x = MARGEM;
  doc.fillColor('#111').font('Helvetica');
}

function secao(doc: PDFKit.PDFDocument, rotulo: string) {
  doc.moveDown(0.4);
  doc.fontSize(7).fillColor('#666').font('Helvetica-Bold').text(rotulo.toUpperCase());
  doc.fillColor('#111').font('Helvetica');
}

function linha(doc: PDFKit.PDFDocument, texto: string, tamanho = 9) {
  doc.fontSize(tamanho).text(texto, { width: LARGURA_UTIL });
}

/** Chave de 44 dígitos em grupos de 4, como o DANFE imprime. */
function agruparChave(chave: string): string {
  return (chave || '').replace(/(\d{4})(?=\d)/g, '$1 ').trim();
}

function enderecoEmLinha(e: DadosDanfe['emitente']['endereco']): string {
  const partes = [
    [e.logradouro, e.numero].filter(Boolean).join(', '),
    e.bairro,
    [e.municipio, e.uf].filter(Boolean).join('/'),
    e.cep ? 'CEP ' + e.cep : '',
  ].filter(Boolean);
  return partes.length ? partes.join(' — ') : '(endereço não cadastrado)';
}

export async function gerarPdfDanfe(
  xml: string,
  opcoes?: OpcoesPdf,
): Promise<Buffer> {
  const d = lerXmlNfe(xml);
  const doc = novoDocumento('DANFE simulado', opcoes);

  cabecalho(
    doc,
    'DANFE — Documento Auxiliar da Nota Fiscal Eletronica',
    d.ambiente === '2' ? 'Ambiente de homologacao (tpAmb=2)' : 'Ambiente de producao',
  );

  secao(doc, 'Chave de acesso');
  doc.fontSize(10).font('Courier').text(agruparChave(d.chave) || '(sem chave)');
  doc.font('Helvetica');

  linha(doc, `Nota ${d.numero || '—'}   Serie ${d.serie || '—'}   Emitida em ${d.emitidoEm || '—'}`, 8);
  linha(doc, `Natureza da operacao: ${d.naturezaOperacao || '—'}`, 8);

  // O que falta é tão importante quanto o que tem: sem protocolo o DANFE não
  // serve para acompanhar mercadoria (Ajuste SINIEF 07/05, cláusula nona).
  secao(doc, 'Autorizacao');
  doc.fontSize(8).fillColor('#c0392b');
  linha(doc, d.protocolo
    ? `Protocolo: ${d.protocolo}`
    : 'SEM PROTOCOLO DE AUTORIZACAO. Este impresso nao serve para acompanhar o transito da mercadoria.', 8);
  linha(doc, d.assinado
    ? 'XML assinado digitalmente.'
    : 'XML NAO ASSINADO DIGITALMENTE (sem certificado ICP-Brasil).', 8);
  doc.fillColor('#111');

  for (const [rotulo, parte] of [['Emitente', d.emitente], ['Destinatario', d.destinatario]] as const) {
    secao(doc, rotulo);
    linha(doc, `${parte.nome || '(sem nome)'}`, 10);
    linha(doc, `Documento: ${parte.documento || '(não informado)'}   IE: ${parte.inscricaoEstadual || 'não cadastrada'}`, 8);
    linha(doc, enderecoEmLinha(parte.endereco), 8);
  }

  secao(doc, 'Produtos e servicos');
  const x = [MARGEM, MARGEM + 70, MARGEM + 250, MARGEM + 300, MARGEM + 340, MARGEM + 375, MARGEM + 440];
  const larg = [66, 176, 46, 36, 31, 61, 95];
  const titulos = ['CODIGO', 'DESCRICAO', 'NCM', 'CFOP', 'UN', 'QUANT.', 'VALOR'];
  let y = doc.y + 2;
  doc.fontSize(7).font('Helvetica-Bold');
  titulos.forEach((t, i) => doc.text(t, x[i], y, { width: larg[i] }));
  y += 10;
  doc.moveTo(MARGEM, y - 2).lineTo(MARGEM + LARGURA_UTIL, y - 2).stroke('#ccc');
  doc.font('Helvetica').fontSize(8);

  if (d.itens.length === 0) {
    doc.text('(nenhum item)', MARGEM, y);
    y += 12;
  }
  for (const it of d.itens) {
    const celulas = [it.codigo, it.descricao, it.ncm, it.cfop, it.unidade, it.quantidade, it.valorTotal];
    const altura = Math.max(
      ...celulas.map((c, i) => doc.heightOfString(String(c || '—'), { width: larg[i] })),
    );
    celulas.forEach((c, i) => doc.text(String(c || '—'), x[i], y, { width: larg[i] }));
    y += altura + 4;
  }

  doc.y = y + 4;
  doc.x = MARGEM;
  secao(doc, 'Totais');
  linha(doc, `Produtos: R$ ${d.valorProdutos || '0,00'}    Frete: R$ ${d.valorFrete || '0,00'}    TOTAL: R$ ${d.valorTotal || '0,00'}`, 10);

  secao(doc, 'Transporte');
  const MODALIDADE: Record<string, string> = {
    '0': '0 — por conta do emitente',
    '1': '1 — por conta do destinatario',
    '2': '2 — por conta de terceiros',
    '9': '9 — sem transporte',
  };
  linha(doc, `Modalidade do frete: ${MODALIDADE[d.modalidadeFrete] || d.modalidadeFrete || '—'}`, 9);

  if (d.informacoesComplementares) {
    secao(doc, 'Informacoes complementares');
    doc.fontSize(7).fillColor('#444')
      .text(d.informacoesComplementares, { width: LARGURA_UTIL, align: 'justify' });
    doc.fillColor('#111');
  }

  return paraBuffer(doc);
}

export async function gerarPdfMtr(
  json: string,
  codigoBarras?: string | null,
  opcoes?: OpcoesPdf,
): Promise<Buffer> {
  let dados: any = {};
  try {
    dados = JSON.parse(String(json ?? '{}'));
  } catch {
    dados = {};
  }
  const manifesto = dados?.manifestoJSONDtos?.[0] ?? {};
  const residuos: any[] = Array.isArray(manifesto.residuos) ? manifesto.residuos : [];

  const doc = novoDocumento('MTR simulado', opcoes);

  cabecalho(
    doc,
    'MTR — Manifesto de Transporte de Residuos',
    'Modelo do sistema MTR-MG (FEAM/SEMAD) — DN COPAM 232/2019',
  );

  secao(doc, 'Identificacao');
  linha(doc, `Codigo: ${codigoBarras || '(nao emitido)'}`, 9);
  linha(doc, `Referencia interna: ${manifesto.seuCodigoReferencia || '—'}`, 8);
  linha(doc, `Emissao: ${manifesto.dataEmissao || '—'}    Transporte: ${manifesto.dataTransporte || '—'}`, 8);

  secao(doc, 'Gerador');
  linha(doc, `CNPJ: ${manifesto.manifGeradorCnpj || '(não cadastrado)'}   Unidade: ${manifesto.manifGeradorUnidade || '—'}`, 8);
  linha(doc, `Responsavel: ${manifesto.manifGeradorNomeResponsavel || '(não cadastrado)'} — ${manifesto.manifGeradorCargoResponsavel || 'cargo não cadastrado'}`, 8);

  secao(doc, 'Transportador');
  linha(doc, `${manifesto.manifTransportadorNome || '(não definido)'}   CNPJ: ${manifesto.manifTransportadorCnpj || '(não cadastrado)'}`, 8);

  secao(doc, 'Destinador');
  linha(doc, `CNPJ: ${manifesto.manifDestinadorCnpj || '(não cadastrado)'}   Unidade: ${manifesto.manifDestinadorUnidade || '—'}`, 8);

  secao(doc, 'Residuos');
  const x = [MARGEM, MARGEM + 55, MARGEM + 100, MARGEM + 165, MARGEM + 225, MARGEM + 315, MARGEM + 415];
  const larg = [52, 42, 62, 57, 87, 97, 120];
  const titulos = ['CODIGO', 'CLASSE', 'QUANT.', 'UNID.', 'ESTADO FISICO', 'ACONDICION.', 'TECNOLOGIA'];
  let y = doc.y + 2;
  doc.fontSize(7).font('Helvetica-Bold');
  titulos.forEach((t, i) => doc.text(t, x[i], y, { width: larg[i] }));
  y += 10;
  doc.moveTo(MARGEM, y - 2).lineTo(MARGEM + LARGURA_UTIL, y - 2).stroke('#ccc');
  doc.font('Helvetica').fontSize(8);

  if (residuos.length === 0) {
    doc.text('(nenhum residuo)', MARGEM, y);
    y += 12;
  }
  for (const r of residuos) {
    const celulas = [r.codigoResiduo, r.classe, r.quantidade, r.unidade, r.estadoFisico, r.acondicionamento, r.tecnologia];
    const altura = Math.max(...celulas.map((c, i) => doc.heightOfString(String(c ?? '—'), { width: larg[i] })));
    celulas.forEach((c, i) => doc.text(String(c ?? '—'), x[i], y, { width: larg[i] }));
    y += altura + 4;
  }

  doc.y = y + 8;
  doc.x = MARGEM;
  doc.fontSize(7).fillColor('#444').text(
    'Este impresso NAO foi registrado no sistema MTR-MG da FEAM e nao substitui o manifesto oficial. ' +
      'Pela DN COPAM 232/2019, art. 6, o MTR e documento de porte obrigatorio no veiculo durante o ' +
      'transporte; este papel nao cumpre essa exigencia.',
    { width: LARGURA_UTIL, align: 'justify' },
  );

  return paraBuffer(doc);
}
