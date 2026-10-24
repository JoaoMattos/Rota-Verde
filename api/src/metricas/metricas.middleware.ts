import type { NextFunction, Request, Response } from 'express';
import { MetricasService } from './metricas.service';
import { RegistroRequisicoesService } from './registro-requisicoes.service';
import { entidadeDaRota, mensagemDeErro } from './rota-entidade';
import type { PedidosService } from '../pedidos/pedidos.service';
import { descreverRota } from '../pedidos/fluxo';
import { origemDaRequisicao } from '../auditoria/auditoria.service';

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
 * Middleware que alimenta as medidas da API (memória) e o registro de
 * chamadas (tabela `log_requisicao`).
 *
 * Fica no `main.ts` (`app.use`) e não num módulo com `forRoutes`: a sintaxe de
 * "todas as rotas" mudou entre as versões do Nest/Express, e um middleware que
 * deixa de casar não dá erro nenhum — só deixa de medir.
 *
 * As rotas `/api/admin` ficam fora das MEDIDAS: o painel consulta a API de
 * 10 em 10 segundos e, contado, passaria a ser a maior parte do que ele mede.
 * No REGISTRO, a decisão é do `RegistroRequisicoesService.deveGravar`: ações
 * do administrador que mudam algo são gravadas; as consultas do painel, não;
 * e a consulta repetida idêntica entra uma vez a cada 5 minutos.
 *
 * Quem fez: `req.user` é preenchido pela JwtStrategy dentro do guard, que roda
 * DEPOIS deste middleware — mas no mesmo objeto de requisição, então no
 * evento `finish` ele já está lá.
 *
 * Mensagem de erro: o corpo da resposta não fica acessível no `finish`, por
 * isso `res.send` é embrulhado para guardar o corpo quando a situação é de
 * erro. O corpo de sucesso nunca é guardado.
 */
export function criarMiddlewareMetricas(
  metricas: MetricasService,
  registro?: RegistroRequisicoesService,
  pedidos?: PedidosService,
) {
  return (req: Request, res: Response, next: NextFunction) => {
    const inicio = process.hrtime.bigint();
    let corpoDeErro: unknown;

    if (registro && typeof res.send === 'function') {
      const enviar = res.send.bind(res);
      res.send = ((corpo?: unknown) => {
        if (res.statusCode >= 400 && corpoDeErro === undefined) {
          corpoDeErro = corpo;
        }
        return enviar(corpo);
      }) as typeof res.send;
    }

    res.on('finish', () => {
      const caminho = (req.originalUrl || req.url || '').split('?')[0];
      if (req.method === 'OPTIONS') return;

      const duracaoMs = Number(process.hrtime.bigint() - inicio) / 1_000_000;
      const rotaNormalizada = normalizarCaminho(caminho);

      if (!caminho.startsWith('/api/admin')) {
        metricas.registrarRequisicao(
          `${req.method} ${rotaNormalizada}`,
          res.statusCode,
          duracaoMs,
        );
      }

      const usuario = (req as Request & { user?: { id?: number } }).user;
      const origem = origemDaRequisicao(req);
      // "A mesma consulta" para a amostragem do polling: a mesma pessoa (ou,
      // sem login, o mesmo IP) pedindo o mesmo endereço, query incluída —
      // filtro diferente é consulta diferente.
      const repeticao = `${typeof usuario?.id === 'number' ? usuario.id : origem.ip ?? '?'}|${req.originalUrl || req.url || ''}`;

      if (
        registro &&
        registro.deveGravar(req.method, rotaNormalizada, res.statusCode, duracaoMs, repeticao)
      ) {
        const { entidade, entidadeId } = entidadeDaRota(caminho);
        void registro.registrar({
          metodo: req.method,
          rota: rotaNormalizada,
          caminho,
          status: res.statusCode,
          duracaoMs,
          usuarioId: typeof usuario?.id === 'number' ? usuario.id : null,
          entidade,
          entidadeId,
          erro: res.statusCode >= 400 ? mensagemDeErro(corpoDeErro) : null,
          ip: origem.ip,
          userAgent: origem.userAgent,
        });
      }

      // Toda escrita que deu certo numa coleta, negociação, pagamento ou
      // frete pode ter feito o pedido andar. Um ponto só, depois da resposta:
      // os fluxos de compra não precisam saber que o pedido existe, e
      // nenhuma rota nova fica de fora do rastreio.
      if (
        pedidos &&
        req.method !== 'GET' &&
        res.statusCode < 400 &&
        !caminho.startsWith('/api/admin')
      ) {
        const { entidade, entidadeId } = entidadeDaRota(caminho);
        void pedidos.aposRequisicao(
          entidade,
          entidadeId,
          descreverRota(req.method, rotaNormalizada),
        );
      }
    });

    next();
  };
}
