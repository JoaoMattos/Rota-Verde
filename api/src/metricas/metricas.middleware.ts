import type { NextFunction, Request, Response } from 'express';
import { MetricasService } from './metricas.service';

/**
 * Troca o que varia por trecho de caminho estável: `/api/coletas/42/status`
 * vira `/api/coletas/:id/status`. Sem isto cada id seria uma "rota" e a tabela
 * de lentidão viraria uma lista de chamadas avulsas.
 */
export function normalizarCaminho(caminho: string): string {
  return caminho
    .split('?')[0]
    .split('/')
    .map((parte) => (/^\d+$/.test(parte) ? ':id' : parte))
    .join('/');
}

/**
 * Middleware que alimenta as medidas da API.
 *
 * Fica no `main.ts` (`app.use`) e não num módulo com `forRoutes`: a sintaxe de
 * "todas as rotas" mudou entre as versões do Nest/Express, e um middleware que
 * deixa de casar não dá erro nenhum — só deixa de medir.
 *
 * As próprias rotas `/api/admin` ficam de fora: o painel consulta a API de
 * 10 em 10 segundos e, contado, passaria a ser a maior parte do que ele mede.
 */
export function criarMiddlewareMetricas(metricas: MetricasService) {
  return (req: Request, res: Response, next: NextFunction) => {
    const inicio = process.hrtime.bigint();

    res.on('finish', () => {
      const caminho = req.originalUrl || req.url || '';
      if (caminho.startsWith('/api/admin')) return;
      if (req.method === 'OPTIONS') return;

      const duracaoMs = Number(process.hrtime.bigint() - inicio) / 1_000_000;
      const rota = `${req.method} ${normalizarCaminho(caminho)}`;
      metricas.registrarRequisicao(rota, res.statusCode, duracaoMs);
    });

    next();
  };
}
