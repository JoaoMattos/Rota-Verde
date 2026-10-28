/**
 * Janelas de tempo do painel de administração.
 *
 * Tudo aqui é função pura de propósito: o painel inteiro depende de saber
 * "de quando até quando" e "em quantas faixas dividir", e errar isso muda
 * todos os números sem que nenhuma consulta falhe.
 */

export type Periodo = '24h' | '7d' | '30d' | '12m';

export const PERIODOS: readonly Periodo[] = ['24h', '7d', '30d', '12m'];
export const PERIODO_PADRAO: Periodo = '30d';

const HORA_MS = 3_600_000;
const DIA_MS = 24 * HORA_MS;

const DURACAO_MS: Record<Periodo, number> = {
  '24h': DIA_MS,
  '7d': 7 * DIA_MS,
  '30d': 30 * DIA_MS,
  // Doze meses como 365 dias: o painel compara períodos de mesmo tamanho, e
  // alinhar com o calendário faria o "período anterior" ter outra duração.
  '12m': 365 * DIA_MS,
};

/** Em quantas faixas o gráfico de receita divide cada período. */
const FAIXAS_POR_PERIODO: Record<Periodo, number> = {
  '24h': 8,
  '7d': 7,
  '30d': 6,
  '12m': 12,
};

export interface Janela {
  desde: Date;
  ate: Date;
  /** Início de uma janela do mesmo tamanho imediatamente anterior. */
  anteriorDesde: Date;
}

export interface Faixa {
  inicio: Date;
  fim: Date;
}

export function periodoValido(valor: unknown): Periodo {
  return PERIODOS.includes(valor as Periodo)
    ? (valor as Periodo)
    : PERIODO_PADRAO;
}

export function janelaDoPeriodo(
  periodo: Periodo,
  agora: Date = new Date(),
): Janela {
  const duracao = DURACAO_MS[periodo];
  const desde = new Date(agora.getTime() - duracao);
  return {
    desde,
    ate: agora,
    anteriorDesde: new Date(desde.getTime() - duracao),
  };
}

export function faixasDoPeriodo(periodo: Periodo, janela: Janela): Faixa[] {
  return dividirEmFaixas(janela.desde, janela.ate, FAIXAS_POR_PERIODO[periodo]);
}

/** Divide [desde, ate] em `n` faixas de mesmo tamanho. */
export function dividirEmFaixas(desde: Date, ate: Date, n: number): Faixa[] {
  const total = ate.getTime() - desde.getTime();
  const faixas: Faixa[] = [];
  for (let i = 0; i < n; i++) {
    faixas.push({
      inicio: new Date(desde.getTime() + (total * i) / n),
      fim: new Date(desde.getTime() + (total * (i + 1)) / n),
    });
  }
  return faixas;
}

/**
 * Índice da faixa que contém a data, ou -1 se estiver fora.
 * A última faixa inclui o instante final; as demais são [inicio, fim).
 */
export function indiceDaFaixa(data: Date, faixas: Faixa[]): number {
  const t = data.getTime();
  for (let i = 0; i < faixas.length; i++) {
    const ultima = i === faixas.length - 1;
    if (t >= faixas[i].inicio.getTime()) {
      if (
        t < faixas[i].fim.getTime() ||
        (ultima && t <= faixas[i].fim.getTime())
      ) {
        return i;
      }
    }
  }
  return -1;
}

/** Conta quantas datas caem em cada faixa. */
export function contarPorFaixa(datas: Date[], faixas: Faixa[]): number[] {
  const contagem = faixas.map(() => 0);
  for (const d of datas) {
    const i = indiceDaFaixa(d, faixas);
    if (i >= 0) contagem[i] += 1;
  }
  return contagem;
}

/** Faixas de uma hora terminando agora, da mais antiga para a atual. */
export function ultimasHoras(
  quantidade: number,
  agora: Date = new Date(),
): Faixa[] {
  return dividirEmFaixas(
    new Date(agora.getTime() - quantidade * HORA_MS),
    agora,
    quantidade,
  );
}

/** Arredonda para centavos. Decimal do Prisma entra por `Number(...)`. */
export function reais(valor: unknown): number {
  if (valor === null || valor === undefined) return 0;
  const n = Number(valor);
  return Number.isFinite(n) ? Math.round(n * 100) / 100 : 0;
}

/** Variação percentual de `atual` sobre `anterior`; nula sem base de comparação. */
export function variacaoPercentual(
  atual: number,
  anterior: number,
): number | null {
  if (!anterior) return null;
  return Math.round(((atual - anterior) / anterior) * 1000) / 10;
}
