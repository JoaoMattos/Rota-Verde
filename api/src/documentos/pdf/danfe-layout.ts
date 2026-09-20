/**
 * As primitivas de desenho do DANFE: caixa, rótulo e valor.
 *
 * POR QUE ISTO EXISTE SEPARADO
 *
 * O DANFE não é texto corrido — é um FORMULÁRIO. Cada dado mora numa caixa
 * com um rótulo minúsculo em cima e o valor embaixo, e é essa moldura que faz
 * qualquer pessoa da contabilidade reconhecer o papel em um segundo. A versão
 * anterior imprimia os mesmos dados em parágrafos: continha a mesma
 * informação e não parecia uma nota fiscal.
 *
 * Com estas quatro funções o layout inteiro vira uma lista de coordenadas, e
 * a conferência passa a ser "a caixa fechou na largura útil?" em vez de
 * "cadê o campo?".
 */

/** Margem do papel. O DANFE usa margem estreita porque o formulário é denso. */
export const MARGEM = 20;
/** A4 retrato, em pontos. */
export const LARGURA_PAGINA = 595.28;
export const ALTURA_PAGINA = 841.89;
export const LARGURA_UTIL = LARGURA_PAGINA - MARGEM * 2;

const COR_LINHA = '#000';
const COR_ROTULO = '#333';
const COR_VALOR = '#000';

export interface OpcoesCampo {
  /** Alinhamento do VALOR. O rótulo é sempre à esquerda, como no formulário. */
  align?: 'left' | 'center' | 'right';
  tamanho?: number;
  negrito?: boolean;
  cor?: string;
  /** Quantas linhas o valor pode ocupar antes de ser cortado. */
  linhas?: number;
}

export function caixa(
  doc: PDFKit.PDFDocument,
  x: number,
  y: number,
  largura: number,
  altura: number,
): void {
  doc.save().lineWidth(0.5).strokeColor(COR_LINHA).rect(x, y, largura, altura).stroke().restore();
}

/**
 * Uma caixa com rótulo em cima e valor embaixo — a unidade do formulário.
 *
 * O rótulo em 4,5pt não é economia de espaço: é o tamanho do DANFE impresso
 * de verdade. O que se lê é o valor; o rótulo só precisa ser encontrável.
 */
export function campo(
  doc: PDFKit.PDFDocument,
  x: number,
  y: number,
  largura: number,
  altura: number,
  rotulo: string,
  valor: string,
  opcoes: OpcoesCampo = {},
): void {
  caixa(doc, x, y, largura, altura);

  const interno = largura - 4;
  doc.save();

  if (rotulo) {
    doc.fontSize(4.5).font('Helvetica').fillColor(COR_ROTULO)
      .text(rotulo.toUpperCase(), x + 2, y + 1.8, { width: interno, lineBreak: false });
  }

  const tamanho = opcoes.tamanho ?? 7;
  const topo = rotulo ? y + 7.5 : y + 3;
  doc.fontSize(tamanho)
    .font(opcoes.negrito ? 'Helvetica-Bold' : 'Helvetica')
    .fillColor(opcoes.cor ?? COR_VALOR)
    .text(valor ?? '', x + 2, topo, {
      width: interno,
      align: opcoes.align ?? 'left',
      height: Math.max(altura - (topo - y) - 1, tamanho),
      ellipsis: true,
      lineBreak: (opcoes.linhas ?? 1) > 1,
    });

  doc.restore();
}

/** A barra de título que separa os quadros do DANFE. */
export function faixa(
  doc: PDFKit.PDFDocument,
  x: number,
  y: number,
  largura: number,
  titulo: string,
  altura = 11,
): number {
  doc.save();
  doc.rect(x, y, largura, altura).fillAndStroke('#e8e8e8', COR_LINHA);
  doc.fontSize(6).font('Helvetica-Bold').fillColor('#000')
    .text(titulo.toUpperCase(), x + 3, y + 3, { width: largura - 6, lineBreak: false });
  doc.restore();
  return y + altura;
}

/**
 * A marca d'água de documento sem valor fiscal.
 *
 * NA DIAGONAL, ATRAVESSANDO A PÁGINA, e não numa tarja no topo. É assim que o
 * DANFE de homologação é impresso de verdade, e tem uma vantagem prática
 * sobre a tarja: não há como fotocopiar, recortar ou dobrar o papel de um
 * jeito que esconda o aviso. A tarja anterior ficava na primeira linha e
 * sumia num recorte.
 *
 * Desenhada ANTES do conteúdo, com opacidade baixa, para não atrapalhar a
 * leitura dos campos.
 */
export function marcaDagua(doc: PDFKit.PDFDocument, texto: string): void {
  doc.save();
  doc.rotate(-45, { origin: [LARGURA_PAGINA / 2, ALTURA_PAGINA / 2] });
  doc.fontSize(34).font('Helvetica-Bold').fillColor('#c0392b').fillOpacity(0.14)
    .text(texto, 0, ALTURA_PAGINA / 2 - 24, { width: LARGURA_PAGINA, align: 'center' });
  doc.restore();
}

/** A linha tracejada que separa o canhoto do corpo da nota. */
export function tracejado(doc: PDFKit.PDFDocument, y: number): void {
  doc.save().lineWidth(0.5).strokeColor('#555').dash(3, { space: 2 })
    .moveTo(MARGEM, y).lineTo(MARGEM + LARGURA_UTIL, y).stroke().undash().restore();
}

/**
 * Distribui `total` em colunas conforme os pesos, devolvendo a largura de
 * cada uma — e a última absorve a sobra do arredondamento, para a linha
 * fechar exatamente na largura útil em vez de deixar um fio de folga.
 */
export function colunas(total: number, pesos: number[]): number[] {
  const soma = pesos.reduce((a, b) => a + b, 0);
  const larguras = pesos.map((p) => (p / soma) * total);
  const acumulado = larguras.slice(0, -1).reduce((a, b) => a + b, 0);
  larguras[larguras.length - 1] = total - acumulado;
  return larguras;
}

/** Desenha uma linha de campos da esquerda para a direita. */
export function linhaDeCampos(
  doc: PDFKit.PDFDocument,
  x: number,
  y: number,
  altura: number,
  campos: Array<{ largura: number; rotulo: string; valor: string; opcoes?: OpcoesCampo }>,
): number {
  let cursor = x;
  for (const c of campos) {
    campo(doc, cursor, y, c.largura, altura, c.rotulo, c.valor, c.opcoes);
    cursor += c.largura;
  }
  return y + altura;
}
