/**
 * Lê um peso aproximado, em quilos, do texto livre que o vendedor digita no
 * card.
 *
 * POR QUE ISTO EXISTE, e por que é feio de propósito
 *
 * O cadastro de resíduo pede a quantidade como TEXTO LIVRE
 * (`Coleta.quantidadeEstimada`), com o placeholder "Ex: Aprox. 50kg, 2
 * sacolas". A coluna que deveria valer — `Material.quantidadeEstimadaKg` —
 * quase nunca é preenchida, porque nenhuma tela a pede.
 *
 * Até 20/09/2026 esse texto era ignorado na emissão, e o documento saía com
 * `qCom 0.0000`. Zero não é estimativa: é um valor impossível, e um documento
 * que declara massa zero é pior do que um que declara massa aproximada e diz
 * que é aproximada.
 *
 * A CORREÇÃO DE VERDADE não é esta função: é pedir a quantidade em quilos no
 * cadastro, num campo numérico. Enquanto isso não existir, isto é o menos
 * ruim — e toda leitura daqui vira pendência no documento, nunca um número
 * que se passa por medido.
 *
 * REGRAS, todas conservadoras:
 *
 *   - lê o PRIMEIRO número do texto, que é onde o humano põe a quantidade;
 *   - aceita vírgula decimal, que é como se escreve em português;
 *   - converte t/ton/tonelada e g/grama para quilo;
 *   - sem unidade, assume quilo — é a unidade do placeholder e a única em que
 *     o marketplace negocia;
 *   - recusa valor absurdo (<= 0 ou > 45.000 kg, que é o teto por resíduo do
 *     sistema nacional de MTR): chute grande é pior que chute nenhum.
 */

/** Teto por resíduo no MTR: 45 t. Acima disso o texto não é um peso. */
const MAXIMO_KG = 45000;

const FATOR: Array<{ re: RegExp; fator: number }> = [
  // A ordem importa: 'kg' precisa ser testado antes de 'g'.
  { re: /\b(t|ton|tons|tonelada|toneladas)\b/i, fator: 1000 },
  { re: /\b(kg|quilo|quilos|kilo|kilos|quilograma|quilogramas)\b/i, fator: 1 },
  { re: /\b(g|grama|gramas)\b/i, fator: 0.001 },
];

export function pesoAproximadoDoTexto(texto: unknown): number {
  const bruto = String(texto ?? '').trim();
  if (!bruto) return 0;

  // Primeiro número: "Aprox. 50kg, 2 sacolas" -> 50. O "2" das sacolas vem
  // depois e não é peso; ler o maior número do texto pegaria justamente o
  // errado em casos como "2 big bags de 500kg".
  const achado = /(\d+(?:[.,]\d+)?)/.exec(bruto);
  if (!achado) return 0;

  // O sinal é capturado de fora do grupo: `\d+` casa o "5" de "-5" e devolveria
  // um peso positivo para um texto que diz o contrário. Peso negativo não é
  // engano de digitação recuperável — é sinal de que o texto não é um peso.
  if (achado.index > 0 && bruto[achado.index - 1] === '-') return 0;

  const numero = Number(achado[1].replace(',', '.'));
  if (!Number.isFinite(numero) || numero <= 0) return 0;

  // A unidade é procurada DEPOIS do número, não no texto inteiro: em
  // "2 sacolas de 30 kg" o "kg" pertence ao 30, e o primeiro número é o 2.
  // Nesse caso o resultado (2 kg) está errado — e é por isso que toda leitura
  // daqui é declarada como aproximada e vira pendência.
  const depois = bruto.slice(achado.index + achado[1].length);
  const unidade = FATOR.find((u) => u.re.test(depois));
  const kg = numero * (unidade ? unidade.fator : 1);

  if (kg <= 0 || kg > MAXIMO_KG) return 0;

  // Duas casas: é a precisão de `Material.quantidadeEstimadaKg`
  // (DECIMAL(10,2)), e guardar mais do que a coluna aceita só criaria
  // divergência entre o documento e o banco.
  return Math.round(kg * 100) / 100;
}
