import { Injectable } from '@nestjs/common';

const MINUTO_MS = 60_000;
/** Quantos minutos de histórico ficam na memória. */
export const MINUTOS_GUARDADOS = 60;
/** Amostras de duração guardadas por minuto e por rota (anel). */
const AMOSTRAS_POR_BALDE = 200;

interface Balde {
  /** Minuto (epoch / 60 000) a que o balde pertence. */
  minuto: number;
  requisicoes: number;
  erros5xx: number;
  duracoes: number[];
}

interface EstatisticaRota {
  chamadas: number;
  erros5xx: number;
  duracoes: number[];
}

export interface ResumoMetricas {
  requisicoes: number;
  erros5xx: number;
  /** Fração (0 a 1) de respostas 5xx. */
  taxaErros: number;
  p95Ms: number | null;
  /** Requisições de cada um dos últimos 60 minutos, do mais antigo ao atual. */
  requisicoesPorMinuto: number[];
  erros5xxPorMinuto: number[];
}

export interface RotaLenta {
  rota: string;
  chamadas: number;
  p95Ms: number;
  taxaErros: number;
}

export function percentil95(valores: number[]): number | null {
  if (valores.length === 0) return null;
  const ordenados = [...valores].sort((a, b) => a - b);
  const indice = Math.min(
    ordenados.length - 1,
    Math.max(0, Math.ceil(0.95 * ordenados.length) - 1),
  );
  return ordenados[indice];
}

/**
 * Medidas da API, em memória.
 *
 * O que isto É e o que NÃO é, para ninguém tomar uma coisa pela outra:
 *
 *   - é por INSTÂNCIA. A Render roda uma instância no plano atual, mas se
 *     passarem a ser duas, cada uma conta as suas — e a tela de saúde mostra
 *     a da que respondeu;
 *   - ZERA A CADA DEPLOY e a cada vez que a Render hiberna o serviço gratuito;
 *   - guarda uma hora, em baldes de um minuto. Não é série histórica.
 *
 * Existe porque a API não expunha NADA de si mesma — o registro de
 * 13/09/2026 em Pendências e Decisões dizia exatamente isso. Para histórico
 * de verdade o caminho é um serviço de métricas externo; este é o mínimo que
 * deixa a tela de saúde honesta sem custo nem cadastro.
 */
@Injectable()
export class MetricasService {
  readonly iniciadoEm = new Date();

  private baldes: Balde[] = [];
  private rotas = new Map<string, EstatisticaRota>();
  private atividade = new Map<number, number>();

  /** Registra uma resposta já enviada. Chamado pelo middleware. */
  registrarRequisicao(rota: string, status: number, duracaoMs: number): void {
    const balde = this.baldeAtual();
    balde.requisicoes += 1;
    if (status >= 500) balde.erros5xx += 1;
    this.empurrar(balde.duracoes, duracaoMs);

    let est = this.rotas.get(rota);
    if (!est) {
      est = { chamadas: 0, erros5xx: 0, duracoes: [] };
      this.rotas.set(rota, est);
    }
    est.chamadas += 1;
    if (status >= 500) est.erros5xx += 1;
    this.empurrar(est.duracoes, duracaoMs);
  }

  /** Marca que o usuário fez uma requisição autenticada agora. */
  registrarAtividade(usuarioId: number): void {
    this.atividade.set(usuarioId, Date.now());
  }

  /** Quantos usuários distintos agiram dentro da janela. */
  usuariosAtivos(janelaMs: number): number {
    const limite = Date.now() - janelaMs;
    let total = 0;
    for (const [id, quando] of this.atividade) {
      if (quando >= limite) total += 1;
      else this.atividade.delete(id);
    }
    return total;
  }

  resumoUltimaHora(): ResumoMetricas {
    const minutoAtual = Math.floor(Date.now() / MINUTO_MS);
    const requisicoesPorMinuto: number[] = [];
    const erros5xxPorMinuto: number[] = [];
    const duracoes: number[] = [];
    let requisicoes = 0;
    let erros5xx = 0;

    for (let i = MINUTOS_GUARDADOS - 1; i >= 0; i--) {
      const balde = this.baldes.find((b) => b.minuto === minutoAtual - i);
      requisicoesPorMinuto.push(balde?.requisicoes ?? 0);
      erros5xxPorMinuto.push(balde?.erros5xx ?? 0);
      if (balde) {
        requisicoes += balde.requisicoes;
        erros5xx += balde.erros5xx;
        duracoes.push(...balde.duracoes);
      }
    }

    return {
      requisicoes,
      erros5xx,
      taxaErros: requisicoes > 0 ? erros5xx / requisicoes : 0,
      p95Ms: percentil95(duracoes),
      requisicoesPorMinuto,
      erros5xxPorMinuto,
    };
  }

  /** As rotas de maior p95, para a tabela de lentidão. */
  rotasMaisLentas(limite = 8): RotaLenta[] {
    const linhas: RotaLenta[] = [];
    for (const [rota, est] of this.rotas) {
      const p95 = percentil95(est.duracoes);
      if (p95 === null) continue;
      linhas.push({
        rota,
        chamadas: est.chamadas,
        p95Ms: p95,
        taxaErros: est.chamadas > 0 ? est.erros5xx / est.chamadas : 0,
      });
    }
    return linhas.sort((a, b) => b.p95Ms - a.p95Ms).slice(0, limite);
  }

  private baldeAtual(): Balde {
    const minuto = Math.floor(Date.now() / MINUTO_MS);
    const ultimo = this.baldes[this.baldes.length - 1];
    if (ultimo && ultimo.minuto === minuto) return ultimo;

    const novo: Balde = { minuto, requisicoes: 0, erros5xx: 0, duracoes: [] };
    this.baldes.push(novo);
    // Descarta o que saiu da janela de uma hora.
    const corte = minuto - MINUTOS_GUARDADOS;
    this.baldes = this.baldes.filter((b) => b.minuto > corte);
    return novo;
  }

  private empurrar(lista: number[], valor: number): void {
    lista.push(valor);
    if (lista.length > AMOSTRAS_POR_BALDE) lista.shift();
  }
}
