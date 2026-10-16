import { AdminSaudeService } from './admin-saude.service';
import { MetricasService } from '../metricas/metricas.service';

const AGORA = new Date('2026-10-15T12:00:00.000Z');

function montarPrisma(
  opcoes: { bancoFora?: boolean; showNegado?: boolean } = {},
) {
  const consulta = jest.fn(async (...args: any[]) => {
    if (opcoes.bancoFora) throw new Error('ECONNREFUSED');
    const texto = JSON.stringify(args[0]);
    if (texto.includes('Threads_connected')) {
      if (opcoes.showNegado) throw new Error('SHOW command denied');
      return [{ Value: '14' }];
    }
    if (texto.includes('max_connections')) return [{ Value: '25' }];
    if (texto.includes('information_schema')) {
      return [
        { tabela: 'MENSAGEM', bytes: BigInt(5_000_000), linhas: BigInt(1200) },
        { tabela: 'coleta', bytes: '3000000', linhas: 800 },
        { tabela: 'usuario', bytes: 40_000, linhas: 300 },
      ];
    }
    return [{ 1: 1 }];
  });

  return {
    $queryRaw: consulta,
    pagamento: {
      groupBy: jest.fn(async () => [
        { situacao: 'liberado', _count: { _all: 61 } },
      ]),
      findFirst: jest.fn(async () => ({
        provedor: 'simulado',
        simulado: true,
        aviso: 'SIMULAÇÃO',
      })),
    },
    documento: {
      groupBy: jest.fn(async () => [
        { situacao: 'emitido', _count: { _all: 55 } },
        { situacao: 'falhou', _count: { _all: 3 } },
      ]),
      findFirst: jest.fn(async () => ({
        provedor: 'simulado',
        simulado: true,
        aviso: 'SIMULAÇÃO',
        ambiente: 'simulado',
      })),
    },
  };
}

describe('AdminSaudeService.verificar', () => {
  it('mede o banco: latência, tamanho, maiores tabelas e conexões', async () => {
    const servico = new AdminSaudeService(
      montarPrisma() as any,
      new MetricasService(),
    );
    const r = await servico.verificar(AGORA);

    expect(r.banco.estado).toBe('ok');
    expect(r.banco.tamanhoBytes).toBe(5_000_000 + 3_000_000 + 40_000);
    expect(r.banco.maioresTabelas[0]).toEqual({
      tabela: 'mensagem',
      bytes: 5_000_000,
      linhas: 1200,
    });
    expect(r.banco.conexoes).toEqual({ abertas: 14, maximo: 25 });
  });

  it('banco fora do ar NÃO derruba a tela: o bloco vira erro e o resto segue', async () => {
    const servico = new AdminSaudeService(
      montarPrisma({ bancoFora: true }) as any,
      new MetricasService(),
    );
    const r = await servico.verificar(AGORA);

    expect(r.banco.estado).toBe('erro');
    expect(r.banco.latenciaMs).toBeNull();
    expect(r.api.estado).toBe('ok');
  });

  it('hospedagem que nega SHOW STATUS só perde o número de conexões', async () => {
    const servico = new AdminSaudeService(
      montarPrisma({ showNegado: true }) as any,
      new MetricasService(),
    );
    const r = await servico.verificar(AGORA);

    expect(r.banco.estado).toBe('ok');
    expect(r.banco.conexoes).toBeNull();
    expect(r.banco.tamanhoBytes).toBeGreaterThan(0);
  });

  it('o armazenamento destaca as tabelas onde o projeto grava base64', async () => {
    const servico = new AdminSaudeService(
      montarPrisma() as any,
      new MetricasService(),
    );
    const { armazenamento } = await servico.verificar(AGORA);

    expect(armazenamento.tabelasComBase64.map((t) => t.tabela)).toEqual([
      'mensagem',
      'coleta',
    ]);
    expect(armazenamento.bytesComBase64).toBe(8_000_000);
  });

  it('os provedores se anunciam como simulados, a partir do dado gravado', async () => {
    const servico = new AdminSaudeService(
      montarPrisma() as any,
      new MetricasService(),
    );
    const { provedores } = await servico.verificar(AGORA);

    expect(provedores.pagamento?.estado).toBe('simulado');
    expect(provedores.documento?.estado).toBe('simulado');
  });

  it('conta documentos e pagamentos das últimas 24 horas por situação', async () => {
    const servico = new AdminSaudeService(
      montarPrisma() as any,
      new MetricasService(),
    );
    const r = await servico.verificar(AGORA);

    expect(r.documentos24h).toEqual({ emitido: 55, falhou: 3 });
    expect(r.pagamentos24h).toEqual({ liberado: 61 });
  });

  it('erro 5xx acima de 2% na última hora põe a API em atenção', async () => {
    const metricas = new MetricasService();
    for (let i = 0; i < 90; i++)
      metricas.registrarRequisicao('GET /api/x', 200, 20);
    for (let i = 0; i < 10; i++)
      metricas.registrarRequisicao('GET /api/x', 500, 20);

    const r = await new AdminSaudeService(
      montarPrisma() as any,
      metricas,
    ).verificar(AGORA);
    expect(r.api.estado).toBe('atencao');
    expect(r.api.erros5xxNaHora).toBe(10);
  });

  it('não expõe segredo nenhum: nem variáveis de ambiente, nem string de conexão', async () => {
    const antes = process.env.DATABASE_URL;
    process.env.DATABASE_URL = 'mysql://usuario:SEGREDO@host/banco';
    try {
      const servico = new AdminSaudeService(
        montarPrisma() as any,
        new MetricasService(),
      );
      const texto = JSON.stringify(await servico.verificar(AGORA));
      expect(texto).not.toContain('SEGREDO');
      expect(texto).not.toContain('mysql://');
    } finally {
      if (antes === undefined) delete process.env.DATABASE_URL;
      else process.env.DATABASE_URL = antes;
    }
  });
});
