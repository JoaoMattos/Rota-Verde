import { EventEmitter } from 'events';
import {
  MINUTOS_GUARDADOS,
  MetricasService,
  percentil95,
} from './metricas.service';
import {
  criarMiddlewareMetricas,
  normalizarCaminho,
} from './metricas.middleware';

describe('percentil95', () => {
  it('lista vazia não tem percentil', () => {
    expect(percentil95([])).toBeNull();
  });

  it('pega o valor abaixo do qual ficam 95% das amostras', () => {
    const cem = Array.from({ length: 100 }, (_, i) => i + 1);
    expect(percentil95(cem)).toBe(95);
    expect(percentil95([5])).toBe(5);
  });

  it('não depende da ordem de entrada', () => {
    expect(percentil95([300, 10, 20])).toBe(300);
  });
});

describe('MetricasService', () => {
  beforeEach(() => {
    jest.useFakeTimers().setSystemTime(new Date('2026-10-15T12:00:30.000Z'));
  });
  afterEach(() => jest.useRealTimers());

  it('conta requisições e 5xx no minuto atual', () => {
    const m = new MetricasService();
    m.registrarRequisicao('GET /api/coletas', 200, 40);
    m.registrarRequisicao('GET /api/coletas', 500, 900);
    m.registrarRequisicao('POST /api/pagamentos', 201, 80);

    const r = m.resumoUltimaHora();
    expect(r.requisicoes).toBe(3);
    expect(r.erros5xx).toBe(1);
    expect(r.taxaErros).toBeCloseTo(1 / 3);
    expect(r.requisicoesPorMinuto).toHaveLength(MINUTOS_GUARDADOS);
    expect(r.requisicoesPorMinuto[MINUTOS_GUARDADOS - 1]).toBe(3);
  });

  it('4xx não é erro do servidor', () => {
    const m = new MetricasService();
    m.registrarRequisicao('GET /api/x', 404, 5);
    m.registrarRequisicao('GET /api/x', 401, 5);
    expect(m.resumoUltimaHora().erros5xx).toBe(0);
  });

  it('descarta o que saiu da janela de uma hora', () => {
    const m = new MetricasService();
    m.registrarRequisicao('GET /api/x', 200, 10);

    jest.setSystemTime(new Date('2026-10-15T13:05:00.000Z'));
    m.registrarRequisicao('GET /api/x', 200, 10);

    expect(m.resumoUltimaHora().requisicoes).toBe(1);
  });

  it('sem nenhuma requisição devolve zeros e p95 nulo, sem dividir por zero', () => {
    const r = new MetricasService().resumoUltimaHora();
    expect(r.requisicoes).toBe(0);
    expect(r.taxaErros).toBe(0);
    expect(r.p95Ms).toBeNull();
  });

  it('ordena as rotas pela mais lenta', () => {
    const m = new MetricasService();
    m.registrarRequisicao('GET /api/rapida', 200, 10);
    m.registrarRequisicao('GET /api/lenta', 200, 900);
    m.registrarRequisicao('GET /api/lenta', 500, 1000);

    const rotas = m.rotasMaisLentas();
    expect(rotas[0].rota).toBe('GET /api/lenta');
    expect(rotas[0].chamadas).toBe(2);
    expect(rotas[0].taxaErros).toBe(0.5);
    expect(rotas[1].rota).toBe('GET /api/rapida');
  });

  it('conta usuários distintos na janela e esquece os antigos', () => {
    const m = new MetricasService();
    m.registrarAtividade(1);
    m.registrarAtividade(1);
    m.registrarAtividade(2);
    expect(m.usuariosAtivos(5 * 60_000)).toBe(2);

    jest.setSystemTime(new Date('2026-10-15T12:10:30.000Z'));
    m.registrarAtividade(3);
    expect(m.usuariosAtivos(5 * 60_000)).toBe(1);
  });
});

describe('normalizarCaminho', () => {
  it('troca ids numéricos por :id e ignora a query string', () => {
    expect(normalizarCaminho('/api/coletas/42/status?x=1')).toBe(
      '/api/coletas/:id/status',
    );
    expect(normalizarCaminho('/api/documentos/7/danfe')).toBe(
      '/api/documentos/:id/danfe',
    );
  });
});

describe('criarMiddlewareMetricas', () => {
  const executar = (url: string, metodo = 'GET', status = 200) => {
    const metricas = { registrarRequisicao: jest.fn() } as any;
    const middleware = criarMiddlewareMetricas(metricas);
    const res: any = new EventEmitter();
    res.statusCode = status;
    const next = jest.fn();

    middleware({ originalUrl: url, method: metodo } as any, res, next);
    res.emit('finish');
    return { metricas, next };
  };

  it('mede a resposta quando ela termina e deixa a requisição seguir', () => {
    const { metricas, next } = executar('/api/coletas/3');
    expect(next).toHaveBeenCalled();
    expect(metricas.registrarRequisicao).toHaveBeenCalledWith(
      'GET /api/coletas/:id',
      200,
      expect.any(Number),
    );
  });

  it('não mede as rotas do próprio painel nem o preflight do CORS', () => {
    expect(
      executar('/api/admin/torre').metricas.registrarRequisicao,
    ).not.toHaveBeenCalled();
    expect(
      executar('/api/coletas', 'OPTIONS').metricas.registrarRequisicao,
    ).not.toHaveBeenCalled();
  });
});
