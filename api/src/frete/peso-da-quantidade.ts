/**
 * Lê o peso, em kg, escrito no texto livre de "Quantidade aproximada".
 *
 * O cadastro do resíduo tem dois lugares para o peso: o "Peso por material",
 * opcional e numérico, e a "Quantidade aproximada", obrigatória e em texto
 * livre ("Aprox. 50kg", "2 sacolas"). Quem escreve "1kg" na quantidade e deixa
 * o peso por material em branco já disse quanto pesa — e a sugestão de frete,
 * que só olhava o campo numérico, assumia 100 kg e avisava que faltava o peso
 * (bug nº 16, 25/10/2026).
 *
 * Só vale número seguido de unidade de peso: g, kg, t e as palavras por
 * extenso. Número solto ("50") ou outra unidade ("2 sacolas", "3 tambores")
 * não vira peso: adivinhar a unidade erraria por mil para um lado ou para o
 * outro, e aí é melhor o aviso de que o peso foi estimado.
 *
 * Mais de um peso no texto soma ("papel 10 kg e vidro 20 kg" = 30 kg). Faixa
 * ("50 a 100 kg", "50kg-100kg", "entre 50 e 100 kg") fica com o maior número,
 * que é o lado seguro para o frete.
 *
 * Devolve `null` quando não acha peso nenhum, ou quando o que achou dá zero.
 */
export function pesoDaQuantidade(texto: unknown): number | null {
  if (typeof texto !== 'string' || !texto.trim()) return null;

  // Sem acento e em minúsculas: "Quilos", "toneladas" e "tonelada" caem no
  // mesmo padrão.
  const normalizado = texto
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();

  // A unidade não pode estar colada a outra letra: "5 tambores" não é 5 t,
  // "10 galoes" não é 10 g.
  const padrao =
    /(\d+(?:[.,]\d+)*)\s*(quilogramas?|kilogramas?|quilos?|kilos?|kgs?|toneladas?|tons?|t|gramas?|gr|g)(?![a-z0-9])/g;

  const pesos: { kg: number; inicio: number; fim: number }[] = [];
  for (const achado of normalizado.matchAll(padrao)) {
    const numero = numeroEmPortugues(achado[1]);
    if (!Number.isFinite(numero)) continue;
    const inicio = achado.index ?? 0;
    pesos.push({
      kg: numero * fatorDaUnidade(achado[2]),
      inicio,
      fim: inicio + achado[0].length,
    });
  }

  let total = 0;
  let anterior: { kg: number; inicio: number; fim: number } | null = null;
  for (const peso of pesos) {
    if (anterior && ehFaixa(normalizado, anterior, peso)) {
      // A faixa já entrou na soma pelo primeiro número; fica o maior dos dois.
      total += Math.max(peso.kg - anterior.kg, 0);
      anterior = { ...peso, kg: Math.max(peso.kg, anterior.kg) };
      continue;
    }
    total += peso.kg;
    anterior = peso;
  }

  // Três casas: grama vira quilo sem deixar 0,30000000000000004 na memória
  // de cálculo.
  const arredondado = Math.round(total * 1000) / 1000;
  return arredondado > 0 ? arredondado : null;
}

/**
 * "1.500" e "1.500,5" têm ponto de milhar; "1,5" tem vírgula decimal; "1.5",
 * sem grupo de três depois do ponto, é decimal escrito à moda inglesa.
 */
function numeroEmPortugues(texto: string): number {
  if (texto.includes(',')) {
    return Number(texto.replace(/\./g, '').replace(',', '.'));
  }
  if (/^\d{1,3}(\.\d{3})+$/.test(texto)) return Number(texto.replace(/\./g, ''));
  return Number(texto);
}

function fatorDaUnidade(unidade: string): number {
  if (/^(t|tons?|toneladas?)$/.test(unidade)) return 1000;
  if (/^(g|gr|gramas?)$/.test(unidade)) return 0.001;
  return 1;
}

/**
 * Dois pesos seguidos formam faixa quando só um "a", "até", "ou" ou traço os
 * separa — ou um "e" depois de "entre". O "e" sozinho é soma: "papel 10 kg e
 * vidro 20 kg" fala de duas cargas.
 */
function ehFaixa(
  texto: string,
  anterior: { inicio: number; fim: number },
  atual: { inicio: number },
): boolean {
  const entre = texto.slice(anterior.fim, atual.inicio);
  if (/^\s*(a|ate|ou|-|–|~)\s*$/.test(entre)) return true;
  return /^\s*e\s*$/.test(entre) && /entre\s*$/.test(texto.slice(0, anterior.inicio));
}
