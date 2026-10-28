/**
 * Code 128, subconjunto C — o código de barras que o DANFE imprime.
 *
 * POR QUE ESCRITO À MÃO EM VEZ DE UMA BIBLIOTECA
 *
 * O DANFE exige a chave de acesso em Code 128C (Ajuste SINIEF 07/05, e o
 * Manual de Orientação do Contribuinte repete). É um formato fechado, de
 * poucas dezenas de linhas, e a alternativa seria uma dependência nova só
 * para desenhar barras num PDF que já é gerado sob demanda.
 *
 * O subconjunto C codifica DÍGITOS AOS PARES: cada par vira um valor de 0 a
 * 99. A chave tem 44 dígitos, ou seja 22 pares — número par, então nunca
 * precisa de troca de subconjunto no meio. Essa é a razão de o layout da NF-e
 * ter escolhido 44 e não 43.
 *
 * ESTRUTURA DO SÍMBOLO
 *
 *   zona de silêncio | Start C (105) | 22 pares | dígito verificador | Stop
 *
 * O verificador é `(start + Σ posição × valor) % 103`, com a posição
 * começando em 1 no primeiro par.
 *
 * COMO CONFERIR QUE A TABELA ABAIXO ESTÁ CERTA
 *
 * Transcrever 107 padrões à mão é onde este tipo de código erra, e o erro sai
 * um código de barras que o leitor recusa — algo que ninguém descobre olhando
 * o PDF. Por isso a tabela tem invariantes verificáveis, e elas estão no
 * teste: todo padrão de 0 a 105 tem 6 elementos que somam 11 módulos; o Stop
 * tem 7 elementos que somam 13. Um dígito trocado quebra a soma em quase todo
 * caso, e o teste acusa antes de o PDF existir.
 */

/**
 * Larguras de barra e espaço, alternando barra-espaço-barra-espaço-...,
 * começando SEMPRE por barra. Índice = valor do símbolo.
 */
const PADROES: readonly string[] = [
  '212222', '222122', '222221', '121223', '121322', '131222', '122213',
  '122312', '132212', '221213', '221312', '231212', '112232', '122132',
  '122231', '113222', '123122', '123221', '223211', '221132', '221231',
  '213212', '223112', '312131', '311222', '321122', '321221', '312212',
  '322112', '322211', '212123', '212321', '232121', '111323', '131123',
  '131321', '112313', '132113', '132311', '211313', '231113', '231311',
  '112133', '112331', '132131', '113123', '113321', '133121', '313121',
  '211331', '231131', '213113', '213311', '213131', '311123', '311321',
  '331121', '312113', '312311', '332111', '314111', '221411', '431111',
  '111224', '111422', '121124', '121421', '141122', '141221', '112214',
  '112412', '122114', '122411', '142112', '142211', '241211', '221114',
  '413111', '241112', '134111', '111242', '121142', '121241', '114212',
  '124112', '124211', '411212', '421112', '421211', '212141', '214121',
  '412121', '111143', '111341', '131141', '114113', '114311', '411113',
  '411311', '113141', '114131', '311141', '411131',
  '211412', // 103 — Start A
  '211214', // 104 — Start B
  '211232', // 105 — Start C
  '2331112', // 106 — Stop (sete elementos, de propósito)
];

const START_C = 105;
const STOP = 106;

/** Exportada só para o teste conferir os invariantes da tabela. */
export const PADROES_CODE128 = PADROES;

/**
 * Os valores do símbolo, já com Start, dados e verificador — sem o Stop.
 * Separado do desenho para poder ser conferido no teste sem PDF nenhum.
 *
 * Devolve lista vazia quando o texto não é uma sequência de dígitos em
 * quantidade par: desenhar barras erradas é pior do que não desenhar, porque
 * um código de barras ilegível parece legível.
 */
export function valoresCode128C(digitos: string): number[] {
  const limpo = String(digitos ?? '').replace(/\D/g, '');
  if (limpo.length === 0 || limpo.length % 2 !== 0) return [];

  const valores: number[] = [START_C];
  let soma = START_C;

  for (let i = 0; i < limpo.length; i += 2) {
    const valor = Number(limpo.slice(i, i + 2));
    valores.push(valor);
    // A posição começa em 1 no primeiro par de dados, não no Start.
    soma += valor * (i / 2 + 1);
  }

  valores.push(soma % 103);
  return valores;
}

/** As larguras de cada barra e espaço, em módulos, já com o Stop. */
export function modulosCode128C(digitos: string): number[] {
  const valores = valoresCode128C(digitos);
  if (valores.length === 0) return [];

  const larguras: number[] = [];
  for (const valor of valores) {
    for (const c of PADROES[valor]) larguras.push(Number(c));
  }
  for (const c of PADROES[STOP]) larguras.push(Number(c));
  return larguras;
}

/**
 * Desenha o código dentro da largura pedida.
 *
 * A largura do módulo sai da divisão: o símbolo inteiro precisa caber na
 * caixa do DANFE, e esticar barra é o que estraga leitura. Não desenha nada
 * quando os dígitos não servem — ver `valoresCode128C`.
 */
export function desenharCode128C(
  doc: PDFKit.PDFDocument,
  digitos: string,
  x: number,
  y: number,
  largura: number,
  altura: number,
): boolean {
  const modulos = modulosCode128C(digitos);
  if (modulos.length === 0) return false;

  const total = modulos.reduce((a, b) => a + b, 0);
  const larguraModulo = largura / total;

  let cursor = x;
  let ehBarra = true; // o padrão sempre começa por barra
  doc.save().fillColor('#000');
  for (const m of modulos) {
    const w = m * larguraModulo;
    if (ehBarra) doc.rect(cursor, y, w, altura).fill();
    cursor += w;
    ehBarra = !ehBarra;
  }
  doc.restore();
  return true;
}
