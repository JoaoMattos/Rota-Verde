/**
 * Os dois impressos: o DANFE da NF-e e o manifesto do MTR.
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
 *   2. Custa pouco: poucos milissegundos de CPU e poucos KB de saída, contra
 *      2 MB de uma foto de evidência, que o banco já carrega hoje.
 *   3. Armazenar exigiria armazenamento de objetos, que é a issue #3.
 *
 * O LIMITE DESTA DECISÃO, e ele é real: o PDF é REGERADO a cada visualização.
 * Enquanto este arquivo não mudar, a segunda via é igual à primeira. No dia em
 * que mudar, documentos antigos passam a ser impressos com o layout novo — e
 * é exatamente o que esta reescrita acabou de fazer. Para documento fiscal
 * isso é aceitável só porque nenhum destes tem valor fiscal. A correção
 * definitiva está na issue #3: guardar XML, JSON e PDF.
 *
 * O LAYOUT SEGUE O FORMULÁRIO DE MERCADO — reescrito em 20/09/2026, depois de
 * o autor apontar que o impresso não parecia uma nota fiscal. Ele continha os
 * dados certos, em parágrafos. O DANFE de verdade é um FORMULÁRIO de caixas,
 * na ordem fixada pelo Ajuste SINIEF 07/05 e detalhada no Manual de
 * Orientação do Contribuinte: canhoto destacável, identificação do emitente
 * com o código de barras da chave, destinatário, cálculo do imposto,
 * transportador, dados do produto e dados adicionais. Quem confere nota
 * reconhece pela POSIÇÃO do campo, não pelo texto ao lado dele.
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
import { desenharCode128C } from './codigo-barras-128';
import {
  MARGEM,
  LARGURA_UTIL,
  ALTURA_PAGINA,
  caixa,
  campo,
  faixa,
  colunas,
  linhaDeCampos,
  marcaDagua,
  tracejado,
} from './danfe-layout';

/** O aviso que impede alguém de confundir isto com documento válido. */
export const TARJA =
  'SEM VALOR FISCAL — DOCUMENTO SIMULADO, NAO TRANSMITIDO AO ORGAO';

/** O texto curto da marca d'água. O longo não cabe na diagonal. */
const MARCA = 'SEM VALOR FISCAL';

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

// ------------------------------------------------------------------
// Formatação
//
// O XML usa ponto decimal; o formulário brasileiro usa vírgula. A conversão
// mora aqui, na borda da impressão — não há cálculo neste arquivo para ela
// atrapalhar.
// ------------------------------------------------------------------

/** '1234.5' -> '1.234,50'. Valor ausente vira '0,00', que é o que o campo pede. */
function moeda(valor: string, casas = 2): string {
  const n = Number(String(valor ?? '').trim());
  if (!Number.isFinite(n)) return (0).toLocaleString('pt-BR', {
    minimumFractionDigits: casas,
    maximumFractionDigits: casas,
  });
  return n.toLocaleString('pt-BR', {
    minimumFractionDigits: casas,
    maximumFractionDigits: casas,
  });
}

/** Quantidade tem 4 casas no layout da NF-e. */
function quantidade(valor: string): string {
  return moeda(valor, 4);
}

/** '2026-09-20T09:49:33-03:00' -> { data: '20/09/2026', hora: '09:49:33' }. */
function dataEHora(iso: string): { data: string; hora: string } {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})/.exec(String(iso ?? ''));
  if (!m) return { data: '', hora: '' };
  return { data: `${m[3]}/${m[2]}/${m[1]}`, hora: `${m[4]}:${m[5]}:${m[6]}` };
}

/** Chave de 44 dígitos em grupos de 4, como o DANFE imprime. */
function agruparChave(chave: string): string {
  return (chave || '').replace(/(\d{4})(?=\d)/g, '$1 ').trim();
}

/** '2' -> '000.000.002', que é como o número da nota é impresso. */
function numeroFormatado(numero: string): string {
  const n = String(numero ?? '').replace(/\D/g, '');
  if (!n) return '';
  return n.padStart(9, '0').replace(/(\d{3})(\d{3})(\d{3})/, '$1.$2.$3');
}

function serieFormatada(serie: string): string {
  const s = String(serie ?? '').replace(/\D/g, '');
  return s ? s.padStart(3, '0') : '';
}

/** CNPJ e CPF com pontuação; qualquer outra coisa sai como veio. */
function documentoFormatado(valor: string): string {
  const d = String(valor ?? '').replace(/\D/g, '');
  if (d.length === 14) return d.replace(/(\d{2})(\d{3})(\d{3})(\d{4})(\d{2})/, '$1.$2.$3/$4-$5');
  if (d.length === 11) return d.replace(/(\d{3})(\d{3})(\d{3})(\d{2})/, '$1.$2.$3-$4');
  return String(valor ?? '');
}

function cepFormatado(cep: string): string {
  const c = String(cep ?? '').replace(/\D/g, '');
  return c.length === 8 ? c.replace(/(\d{5})(\d{3})/, '$1-$2') : String(cep ?? '');
}

function logradouroEmLinha(e: DadosDanfe['emitente']['endereco']): string {
  return [e.logradouro, e.numero].filter(Boolean).join(', ');
}

const MODALIDADE_FRETE: Record<string, string> = {
  '0': '0-EMITENTE',
  '1': '1-DESTINAT.',
  '2': '2-TERCEIROS',
  '3': '3-PROP.REMET.',
  '4': '4-PROP.DEST.',
  '9': '9-SEM FRETE',
};

// ==================================================================
// DANFE
// ==================================================================

export async function gerarPdfDanfe(
  xml: string,
  opcoes?: OpcoesPdf,
): Promise<Buffer> {
  const d = lerXmlNfe(xml);
  const doc = novoDocumento('DANFE', opcoes);

  // Antes de tudo, por baixo de tudo.
  marcaDagua(doc, MARCA);

  const emissao = dataEHora(d.emitidoEm);
  const X = MARGEM;
  const W = LARGURA_UTIL;
  let y = MARGEM;

  // ---------------------------------------------------------------
  // 1. CANHOTO — o recibo que fica com quem entregou
  //
  // Primeiro quadro do formulário, acima da linha tracejada. Existe para ser
  // destacado e assinado; a ausência dele é o que mais denuncia um DANFE
  // improvisado.
  // ---------------------------------------------------------------
  const wCanhotoNota = 120;
  const wCanhoto = W - wCanhotoNota;

  campo(
    doc, X, y, wCanhoto, 22, '',
    `RECEBEMOS DE ${d.emitente.nome || '—'} OS PRODUTOS CONSTANTES DA NOTA FISCAL INDICADA AO LADO`,
    { tamanho: 5.5, linhas: 2 },
  );
  linhaDeCampos(doc, X, y + 22, 22, [
    { largura: 90, rotulo: 'Data de recebimento', valor: '' },
    { largura: wCanhoto - 90, rotulo: 'Identificacao e assinatura do recebedor', valor: '' },
  ]);

  // A caixa da direita atravessa as duas linhas, como no formulário.
  caixa(doc, X + wCanhoto, y, wCanhotoNota, 44);
  doc.fontSize(7).font('Helvetica-Bold').fillColor('#000')
    .text('NF-e', X + wCanhoto + 2, y + 6, { width: wCanhotoNota - 4, align: 'center' });
  doc.fontSize(8)
    .text(`Nº ${numeroFormatado(d.numero) || '—'}`, X + wCanhoto + 2, y + 18, { width: wCanhotoNota - 4, align: 'center' });
  doc.fontSize(7).font('Helvetica')
    .text(`SERIE ${serieFormatada(d.serie) || '—'}`, X + wCanhoto + 2, y + 30, { width: wCanhotoNota - 4, align: 'center' });

  y += 44 + 5;
  tracejado(doc, y);
  y += 5;

  // ---------------------------------------------------------------
  // 2. CABEÇALHO — emitente, identificação do DANFE e chave de acesso
  // ---------------------------------------------------------------
  const ALTURA_CABECALHO = 84;
  const [wEmit, wDanfe, wChave] = colunas(W, [225, 115, 215]);

  // 2a. Emitente
  caixa(doc, X, y, wEmit, ALTURA_CABECALHO);
  doc.fontSize(4.5).font('Helvetica').fillColor('#333')
    .text('IDENTIFICACAO DO EMITENTE', X + 3, y + 2, { width: wEmit - 6, lineBreak: false });
  doc.fontSize(9).font('Helvetica-Bold').fillColor('#000')
    .text(d.emitente.nome || '(sem nome)', X + 3, y + 11, { width: wEmit - 6, height: 22, ellipsis: true });
  doc.fontSize(6.5).font('Helvetica').fillColor('#000')
    .text(
      [
        logradouroEmLinha(d.emitente.endereco),
        d.emitente.endereco.bairro,
        [d.emitente.endereco.municipio, d.emitente.endereco.uf].filter(Boolean).join(' - '),
        [
          d.emitente.endereco.cep ? 'CEP ' + cepFormatado(d.emitente.endereco.cep) : '',
          d.emitente.endereco.fone ? 'Fone ' + d.emitente.endereco.fone : '',
        ].filter(Boolean).join('   '),
      ].filter(Boolean).join('\n') || '(endereco nao cadastrado)',
      X + 3, y + 34, { width: wEmit - 6, height: ALTURA_CABECALHO - 37 },
    );

  // 2b. Bloco DANFE
  const xDanfe = X + wEmit;
  caixa(doc, xDanfe, y, wDanfe, ALTURA_CABECALHO);
  doc.fontSize(14).font('Helvetica-Bold').fillColor('#000')
    .text('DANFE', xDanfe + 2, y + 4, { width: wDanfe - 4, align: 'center' });
  doc.fontSize(5).font('Helvetica')
    .text('Documento Auxiliar da\nNota Fiscal Eletronica', xDanfe + 2, y + 20, { width: wDanfe - 4, align: 'center' });

  // A caixinha de entrada/saída: o layout manda marcar qual das duas.
  const entradaSaida = d.tipoOperacao === '0' ? '0' : '1';
  doc.fontSize(5).font('Helvetica')
    .text('0 - ENTRADA', xDanfe + 6, y + 34, { width: wDanfe - 32, lineBreak: false })
    .text('1 - SAIDA', xDanfe + 6, y + 41, { width: wDanfe - 32, lineBreak: false });
  caixa(doc, xDanfe + wDanfe - 22, y + 33, 14, 14);
  doc.fontSize(8).font('Helvetica-Bold')
    .text(entradaSaida, xDanfe + wDanfe - 22, y + 36, { width: 14, align: 'center' });

  doc.fontSize(8).font('Helvetica-Bold')
    .text(`Nº ${numeroFormatado(d.numero) || '—'}`, xDanfe + 2, y + 52, { width: wDanfe - 4, align: 'center' })
    .text(`SERIE ${serieFormatada(d.serie) || '—'}`, xDanfe + 2, y + 62, { width: wDanfe - 4, align: 'center' });
  doc.fontSize(6).font('Helvetica')
    .text('FOLHA 1/1', xDanfe + 2, y + 73, { width: wDanfe - 4, align: 'center' });

  // 2c. Código de barras e chave de acesso
  const xChave = xDanfe + wDanfe;
  const ALTURA_BARRAS = 42;
  caixa(doc, xChave, y, wChave, ALTURA_BARRAS);
  const desenhou = desenharCode128C(doc, d.chave, xChave + 6, y + 6, wChave - 12, ALTURA_BARRAS - 12);
  if (!desenhou) {
    doc.fontSize(6).font('Helvetica').fillColor('#c0392b')
      .text('(sem chave de acesso para codificar)', xChave + 4, y + ALTURA_BARRAS / 2 - 4, {
        width: wChave - 8, align: 'center',
      });
  }

  campo(
    doc, xChave, y + ALTURA_BARRAS, wChave, 24,
    'Chave de acesso',
    agruparChave(d.chave) || '(sem chave)',
    { tamanho: 6.5, negrito: true, align: 'center', linhas: 2 },
  );
  campo(
    doc, xChave, y + ALTURA_BARRAS + 24, wChave, ALTURA_CABECALHO - ALTURA_BARRAS - 24, '',
    'Consulta de autenticidade no portal nacional da NF-e www.nfe.fazenda.gov.br/portal',
    { tamanho: 4.5, align: 'center', linhas: 2 },
  );

  y += ALTURA_CABECALHO;

  // ---------------------------------------------------------------
  // 3. Natureza da operação, protocolo e inscrições
  //
  // O protocolo é o campo que denuncia o que este documento é. Sem ele o
  // DANFE não serve para acompanhar mercadoria (Ajuste SINIEF 07/05,
  // cláusula nona) — e dizer isso dentro da caixa, em vermelho, é mais
  // honesto do que deixá-la em branco.
  // ---------------------------------------------------------------
  const [wNat, wProt] = colunas(W, [360, 195]);
  campo(doc, X, y, wNat, 22, 'Natureza da operacao', d.naturezaOperacao || '—', { tamanho: 6.5 });
  campo(
    doc, X + wNat, y, wProt, 22, 'Protocolo de autorizacao de uso',
    d.protocolo || 'SEM PROTOCOLO - NAO AUTORIZADA',
    { tamanho: 6, cor: d.protocolo ? '#000' : '#c0392b', negrito: !d.protocolo },
  );
  y += 22;

  const ins = colunas(W, [1, 1, 1]);
  linhaDeCampos(doc, X, y, 22, [
    {
      largura: ins[0], rotulo: 'Inscricao estadual',
      valor: d.emitente.inscricaoEstadual || 'NAO CADASTRADA',
      opcoes: { tamanho: 6.5, cor: d.emitente.inscricaoEstadual ? '#000' : '#c0392b' },
    },
    { largura: ins[1], rotulo: 'Inscr. estadual do subst. tributario', valor: '', opcoes: { tamanho: 6.5 } },
    {
      largura: ins[2], rotulo: 'CNPJ / CPF',
      valor: documentoFormatado(d.emitente.documento) || 'NAO INFORMADO',
      opcoes: { tamanho: 6.5, cor: d.emitente.documento ? '#000' : '#c0392b' },
    },
  ]);
  y += 22;

  // ---------------------------------------------------------------
  // 4. DESTINATÁRIO / REMETENTE
  // ---------------------------------------------------------------
  y = faixa(doc, X, y, W, 'Destinatario / Remetente');

  const dest = d.destinatario;
  const l1 = colunas(W, [330, 125, 100]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: l1[0], rotulo: 'Nome / Razao social', valor: dest.nome || '—', opcoes: { tamanho: 6.5 } },
    { largura: l1[1], rotulo: 'CNPJ / CPF', valor: documentoFormatado(dest.documento) || '—', opcoes: { tamanho: 6.5 } },
    { largura: l1[2], rotulo: 'Data da emissao', valor: emissao.data || '—', opcoes: { tamanho: 6.5, align: 'center' } },
  ]);
  y += 22;

  const l2 = colunas(W, [230, 130, 95, 100]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: l2[0], rotulo: 'Endereco', valor: logradouroEmLinha(dest.endereco) || '—', opcoes: { tamanho: 6.5 } },
    { largura: l2[1], rotulo: 'Bairro / Distrito', valor: dest.endereco.bairro || '—', opcoes: { tamanho: 6.5 } },
    { largura: l2[2], rotulo: 'CEP', valor: cepFormatado(dest.endereco.cep) || '—', opcoes: { tamanho: 6.5 } },
    { largura: l2[3], rotulo: 'Data da saida/entrada', valor: emissao.data || '—', opcoes: { tamanho: 6.5, align: 'center' } },
  ]);
  y += 22;

  const l3 = colunas(W, [185, 95, 30, 145, 100]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: l3[0], rotulo: 'Municipio', valor: dest.endereco.municipio || '—', opcoes: { tamanho: 6.5 } },
    { largura: l3[1], rotulo: 'Fone / Fax', valor: dest.endereco.fone || '—', opcoes: { tamanho: 6.5 } },
    { largura: l3[2], rotulo: 'UF', valor: dest.endereco.uf || '—', opcoes: { tamanho: 6.5, align: 'center' } },
    {
      largura: l3[3], rotulo: 'Inscricao estadual',
      valor: dest.inscricaoEstadual || 'NAO CADASTRADA',
      opcoes: { tamanho: 6.5, cor: dest.inscricaoEstadual ? '#000' : '#c0392b' },
    },
    { largura: l3[4], rotulo: 'Hora da saida', valor: emissao.hora || '—', opcoes: { tamanho: 6.5, align: 'center' } },
  ]);
  y += 22;

  // ---------------------------------------------------------------
  // 5. CÁLCULO DO IMPOSTO
  //
  // Os onze campos são obrigatórios no formulário mesmo quando zerados — e
  // aqui eles SÃO zerados, porque a operação sai com ICMS diferido (CST 51)
  // ou com CST 90 sem apuração. Deixar as caixas em branco esconderia isso;
  // imprimir "0,00" declara o que a nota de fato diz.
  // ---------------------------------------------------------------
  y = faixa(doc, X, y, W, 'Calculo do imposto');

  const i1 = colunas(W, [1, 1, 1, 1, 1]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: i1[0], rotulo: 'Base de calculo do ICMS', valor: moeda(d.baseIcms), opcoes: { align: 'right' } },
    { largura: i1[1], rotulo: 'Valor do ICMS', valor: moeda(d.valorIcms), opcoes: { align: 'right' } },
    { largura: i1[2], rotulo: 'Base de calc. ICMS S.T.', valor: moeda(d.baseIcmsSt), opcoes: { align: 'right' } },
    { largura: i1[3], rotulo: 'Valor do ICMS substituicao', valor: moeda(d.valorIcmsSt), opcoes: { align: 'right' } },
    { largura: i1[4], rotulo: 'Valor total dos produtos', valor: moeda(d.valorProdutos), opcoes: { align: 'right' } },
  ]);
  y += 22;

  const i2 = colunas(W, [1, 1, 1, 1, 1, 1]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: i2[0], rotulo: 'Valor do frete', valor: moeda(d.valorFrete), opcoes: { align: 'right' } },
    { largura: i2[1], rotulo: 'Valor do seguro', valor: moeda(d.valorSeguro), opcoes: { align: 'right' } },
    { largura: i2[2], rotulo: 'Desconto', valor: moeda(d.desconto), opcoes: { align: 'right' } },
    { largura: i2[3], rotulo: 'Outras despesas', valor: moeda(d.outrasDespesas), opcoes: { align: 'right' } },
    { largura: i2[4], rotulo: 'Valor total do IPI', valor: moeda(d.valorIpi), opcoes: { align: 'right' } },
    {
      largura: i2[5], rotulo: 'Valor total da nota', valor: moeda(d.valorTotal),
      opcoes: { align: 'right', negrito: true, tamanho: 8 },
    },
  ]);
  y += 22;

  // ---------------------------------------------------------------
  // 6. TRANSPORTADOR / VOLUMES TRANSPORTADOS
  //
  // O XML desta operação só carrega a modalidade do frete: não há
  // transportadora identificada, placa nem volume. Os campos ficam no lugar,
  // vazios — que é o que o formulário faz quando o dado não existe — em vez
  // de o quadro sumir e o impresso deixar de ser um DANFE.
  // ---------------------------------------------------------------
  y = faixa(doc, X, y, W, 'Transportador / Volumes transportados');

  const t1 = colunas(W, [190, 75, 75, 75, 25, 115]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: t1[0], rotulo: 'Razao social', valor: '', opcoes: { tamanho: 6.5 } },
    {
      largura: t1[1], rotulo: 'Frete por conta',
      valor: MODALIDADE_FRETE[d.modalidadeFrete] || d.modalidadeFrete || '—',
      opcoes: { tamanho: 5.5 },
    },
    { largura: t1[2], rotulo: 'Codigo ANTT', valor: '' },
    { largura: t1[3], rotulo: 'Placa do veiculo', valor: '' },
    { largura: t1[4], rotulo: 'UF', valor: '' },
    { largura: t1[5], rotulo: 'CNPJ / CPF', valor: '' },
  ]);
  y += 22;

  const t2 = colunas(W, [230, 170, 25, 130]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: t2[0], rotulo: 'Endereco', valor: '' },
    { largura: t2[1], rotulo: 'Municipio', valor: '' },
    { largura: t2[2], rotulo: 'UF', valor: '' },
    { largura: t2[3], rotulo: 'Inscricao estadual', valor: '' },
  ]);
  y += 22;

  const t3 = colunas(W, [80, 110, 110, 110, 72, 72]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: t3[0], rotulo: 'Quantidade', valor: '', opcoes: { align: 'right' } },
    { largura: t3[1], rotulo: 'Especie', valor: '' },
    { largura: t3[2], rotulo: 'Marca', valor: '' },
    { largura: t3[3], rotulo: 'Numeracao', valor: '' },
    { largura: t3[4], rotulo: 'Peso bruto', valor: '', opcoes: { align: 'right' } },
    { largura: t3[5], rotulo: 'Peso liquido', valor: '', opcoes: { align: 'right' } },
  ]);
  y += 22;

  // ---------------------------------------------------------------
  // 7. DADOS DO PRODUTO / SERVIÇOS
  // ---------------------------------------------------------------
  y = faixa(doc, X, y, W, 'Dados do produto / servicos');

  const larguras = colunas(W, [50, 140, 42, 26, 30, 22, 44, 50, 50, 40, 34, 27]);
  const TITULOS = [
    'CODIGO', 'DESCRICAO DO PRODUTO / SERVICO', 'NCM/SH', 'CST', 'CFOP',
    'UN', 'QUANT.', 'V. UNIT.', 'V. TOTAL', 'B. CALC. ICMS', 'V. ICMS', 'ALIQ. ICMS',
  ];
  const ALINHAMENTO: Array<'left' | 'center' | 'right'> = [
    'left', 'left', 'center', 'center', 'center',
    'center', 'right', 'right', 'right', 'right', 'right', 'right',
  ];

  const ALTURA_TITULO = 14;
  caixa(doc, X, y, W, ALTURA_TITULO);
  let cursor = X;
  doc.fontSize(4.5).font('Helvetica-Bold').fillColor('#000');
  TITULOS.forEach((t, i) => {
    doc.text(t, cursor + 2, y + 4, {
      width: larguras[i] - 4, align: 'center', height: 9, ellipsis: true,
    });
    if (i > 0) {
      doc.save().lineWidth(0.5).strokeColor('#000')
        .moveTo(cursor, y).lineTo(cursor, y + ALTURA_TITULO).stroke().restore();
    }
    cursor += larguras[i];
  });
  y += ALTURA_TITULO;

  // O corpo da tabela vai até onde o quadro de dados adicionais começa.
  const ALTURA_ADICIONAIS = 118;
  const FIM_TABELA = ALTURA_PAGINA - MARGEM - ALTURA_ADICIONAIS - 11;
  const topoTabela = y;

  for (const it of d.itens) {
    const celulas = [
      it.codigo, it.descricao, it.ncm, it.cst, it.cfop, it.unidade,
      quantidade(it.quantidade), moeda(it.valorUnitario), moeda(it.valorTotal),
      moeda(it.baseIcms), moeda(it.valorIcms), moeda(it.aliquotaIcms),
    ];
    doc.fontSize(6).font('Helvetica');
    const altura = Math.max(
      10,
      ...celulas.map((c, i) => doc.heightOfString(String(c || '-'), { width: larguras[i] - 4 })),
    ) + 3;

    // Sem paginação: o impresso é de uma página, e uma nota deste sistema tem
    // um item. Se um dia tiver mais, o corte precisa ser DECLARADO — um DANFE
    // que perde item em silêncio é pior do que nenhum.
    if (y + altura > FIM_TABELA) {
      doc.fontSize(6).font('Helvetica-Bold').fillColor('#c0392b')
        .text('(itens restantes nao couberam nesta pagina)', X + 2, y + 2, { width: W - 4 });
      y += 10;
      break;
    }

    cursor = X;
    celulas.forEach((c, i) => {
      doc.fillColor('#000').fontSize(6).font('Helvetica')
        .text(String(c || '-'), cursor + 2, y + 2, { width: larguras[i] - 4, align: ALINHAMENTO[i] });
      cursor += larguras[i];
    });
    y += altura;
  }

  if (d.itens.length === 0) {
    doc.fontSize(6).font('Helvetica').fillColor('#c0392b')
      .text('(nenhum item)', X + 2, y + 2, { width: W - 4 });
  }

  // A moldura fecha na altura reservada, não na do conteúdo: é o que dá ao
  // formulário o corpo retangular que se espera de uma nota.
  caixa(doc, X, topoTabela, W, FIM_TABELA - topoTabela);
  cursor = X;
  for (let i = 0; i < larguras.length; i++) {
    if (i > 0) {
      doc.save().lineWidth(0.5).strokeColor('#000')
        .moveTo(cursor, topoTabela).lineTo(cursor, FIM_TABELA).stroke().restore();
    }
    cursor += larguras[i];
  }

  // ---------------------------------------------------------------
  // 8. DADOS ADICIONAIS
  //
  // É aqui que moram as pendências da emissão e o aviso de simulação. O
  // formulário reserva este quadro justamente para o que não coube nos
  // campos, e é onde quem confere procura.
  // ---------------------------------------------------------------
  y = faixa(doc, X, FIM_TABELA, W, 'Dados adicionais');

  const [wInfo, wFisco] = colunas(W, [370, 185]);
  caixa(doc, X, y, wInfo, ALTURA_ADICIONAIS);
  doc.fontSize(4.5).font('Helvetica').fillColor('#333')
    .text('INFORMACOES COMPLEMENTARES', X + 3, y + 2, { width: wInfo - 6, lineBreak: false });

  doc.fontSize(5.5).font('Helvetica-Bold').fillColor('#c0392b')
    .text(TARJA, X + 3, y + 9, { width: wInfo - 6 });

  const topoTexto = doc.y + 1;
  doc.fontSize(5).font('Helvetica').fillColor('#333')
    .text(
      [
        d.assinado ? '' : 'XML NAO ASSINADO DIGITALMENTE (sem certificado ICP-Brasil).',
        d.protocolo ? '' : 'SEM PROTOCOLO DE AUTORIZACAO: este impresso nao acompanha o transito da mercadoria.',
        d.informacoesComplementares || '',
      ].filter(Boolean).join(' '),
      X + 3, topoTexto,
      {
        width: wInfo - 6,
        height: Math.max(10, ALTURA_ADICIONAIS - (topoTexto - y) - 3),
        align: 'justify',
        ellipsis: true,
      },
    );

  campo(
    doc, X + wInfo, y, wFisco, ALTURA_ADICIONAIS, 'Reservado ao fisco',
    d.ambiente === '2'
      ? 'AMBIENTE DE HOMOLOGACAO (tpAmb=2)'
      : 'AMBIENTE DE PRODUCAO (tpAmb=1)',
    { tamanho: 5.5, linhas: 2 },
  );

  return paraBuffer(doc);
}

// ==================================================================
// MTR
//
// Mesmo tratamento de formulário, pelo mesmo motivo: o manifesto do MTR-MG é
// um impresso de quadros, e quem o confere no pátio procura pela posição.
// ==================================================================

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

  const doc = novoDocumento('MTR', opcoes);
  marcaDagua(doc, MARCA);

  const X = MARGEM;
  const W = LARGURA_UTIL;
  let y = MARGEM;

  const [wTitulo, wCodigo] = colunas(W, [380, 175]);
  caixa(doc, X, y, wTitulo, 46);
  doc.fontSize(11).font('Helvetica-Bold').fillColor('#000')
    .text('MTR — MANIFESTO DE TRANSPORTE DE RESIDUOS', X + 4, y + 7, { width: wTitulo - 8 });
  doc.fontSize(6).font('Helvetica').fillColor('#333')
    .text('Sistema MTR-MG (FEAM/SEMAD) — DN COPAM 232/2019', X + 4, y + 23, { width: wTitulo - 8 });
  doc.fontSize(5.5).font('Helvetica-Bold').fillColor('#c0392b')
    .text(TARJA, X + 4, y + 33, { width: wTitulo - 8 });

  caixa(doc, X + wTitulo, y, wCodigo, 46);
  doc.fontSize(4.5).font('Helvetica').fillColor('#333')
    .text('NUMERO DO MANIFESTO', X + wTitulo + 3, y + 2, { width: wCodigo - 6, lineBreak: false });
  const digitos = String(codigoBarras ?? '').replace(/\D/g, '');
  if (digitos) {
    // O Code 128C exige quantidade par de dígitos; um zero à esquerda não
    // muda o número e evita ter de trocar de subconjunto no meio.
    desenharCode128C(
      doc,
      digitos.length % 2 === 0 ? digitos : '0' + digitos,
      X + wTitulo + 6, y + 9, wCodigo - 12, 20,
    );
  }
  doc.fontSize(8).font('Helvetica-Bold').fillColor('#000')
    .text(codigoBarras || '(nao emitido)', X + wTitulo + 2, y + 32, { width: wCodigo - 4, align: 'center' });
  y += 46;

  const c = colunas(W, [1, 1, 1]);
  linhaDeCampos(doc, X, y, 22, [
    { largura: c[0], rotulo: 'Referencia interna', valor: manifesto.seuCodigoReferencia || '—', opcoes: { tamanho: 6.5 } },
    { largura: c[1], rotulo: 'Data de emissao', valor: manifesto.dataEmissao || '—', opcoes: { tamanho: 6.5 } },
    { largura: c[2], rotulo: 'Data do transporte', valor: manifesto.dataTransporte || '—', opcoes: { tamanho: 6.5 } },
  ]);
  y += 22;

  const partes: Array<[string, string, string, string]> = [
    ['Gerador', manifesto.manifGeradorCnpj, manifesto.manifGeradorUnidade,
      `${manifesto.manifGeradorNomeResponsavel || '(responsavel nao cadastrado)'} — ${manifesto.manifGeradorCargoResponsavel || 'cargo nao cadastrado'}`],
    ['Transportador', manifesto.manifTransportadorCnpj, manifesto.manifTransportadorNome, ''],
    ['Destinador', manifesto.manifDestinadorCnpj, manifesto.manifDestinadorUnidade, ''],
  ];

  for (const [titulo, cnpj, unidade, responsavel] of partes) {
    y = faixa(doc, X, y, W, titulo);
    const p = colunas(W, [150, 250, 155]);
    linhaDeCampos(doc, X, y, 22, [
      {
        largura: p[0], rotulo: 'CNPJ', valor: cnpj || 'NAO CADASTRADO',
        opcoes: { tamanho: 6.5, cor: cnpj ? '#000' : '#c0392b' },
      },
      { largura: p[1], rotulo: 'Unidade / Razao social', valor: unidade || '—', opcoes: { tamanho: 6.5 } },
      { largura: p[2], rotulo: 'Responsavel', valor: responsavel || '—', opcoes: { tamanho: 5.5, linhas: 2 } },
    ]);
    y += 22;
  }

  y = faixa(doc, X, y, W, 'Residuos manifestados');
  const lr = colunas(W, [70, 50, 70, 50, 105, 105, 105]);
  const TIT = ['CODIGO', 'CLASSE', 'QUANTIDADE', 'UNIDADE', 'ESTADO FISICO', 'ACONDICIONAMENTO', 'TECNOLOGIA'];

  caixa(doc, X, y, W, 12);
  let cur = X;
  doc.fontSize(4.5).font('Helvetica-Bold').fillColor('#000');
  TIT.forEach((t, i) => {
    doc.text(t, cur + 2, y + 4, { width: lr[i] - 4, align: 'center', lineBreak: false });
    if (i > 0) doc.save().lineWidth(0.5).strokeColor('#000').moveTo(cur, y).lineTo(cur, y + 12).stroke().restore();
    cur += lr[i];
  });
  y += 12;

  const topo = y;
  const FIM = topo + Math.max(60, residuos.length * 14 + 10);
  for (const r of residuos) {
    const cel = [r.codigoResiduo, r.classe, r.quantidade, r.unidade, r.estadoFisico, r.acondicionamento, r.tecnologia];
    cur = X;
    doc.fontSize(6).font('Helvetica').fillColor('#000');
    cel.forEach((v, i) => {
      doc.text(String(v ?? '-'), cur + 2, y + 2, {
        width: lr[i] - 4, align: i === 2 || i === 3 ? 'center' : 'left',
      });
      cur += lr[i];
    });
    y += 14;
  }
  if (residuos.length === 0) {
    doc.fontSize(6).font('Helvetica').fillColor('#c0392b')
      .text('(nenhum residuo)', X + 2, y + 2, { width: W - 4 });
  }

  caixa(doc, X, topo, W, FIM - topo);
  cur = X;
  for (let i = 0; i < lr.length; i++) {
    if (i > 0) doc.save().lineWidth(0.5).strokeColor('#000').moveTo(cur, topo).lineTo(cur, FIM).stroke().restore();
    cur += lr[i];
  }
  y = FIM;

  y = faixa(doc, X, y, W, 'Observacoes');
  caixa(doc, X, y, W, 46);
  doc.fontSize(5.5).font('Helvetica').fillColor('#333').text(
    'Este impresso NAO foi registrado no sistema MTR-MG da FEAM e nao substitui o manifesto oficial. ' +
      'Pela DN COPAM 232/2019, art. 6, o MTR e documento de porte obrigatorio no veiculo durante o ' +
      'transporte; este papel nao cumpre essa exigencia.',
    X + 3, y + 4,
    { width: W - 6, align: 'justify' },
  );

  return paraBuffer(doc);
}
