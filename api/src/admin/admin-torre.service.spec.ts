import { AdminTorreService, mesclarEventos } from './admin-torre.service';
import { MetricasService } from '../metricas/metricas.service';

const AGORA = new Date('2026-10-15T12:00:00.000Z');

const evento = (em: string, tipo = 'X') => ({
  em,
  tipo,
  texto: tipo,
  severidade: 'normal' as const,
  coletaId: null,
});

describe('mesclarEventos', () => {
  it('ordena do mais recente para o mais antigo, misturando as origens', () => {
    const r = mesclarEventos(
      [
        [
          evento('2026-10-15T10:00:00.000Z', 'A'),
          evento('2026-10-15T08:00:00.000Z', 'A'),
        ],
        [
          evento('2026-10-15T09:00:00.000Z', 'B'),
          evento('2026-10-15T11:00:00.000Z', 'B'),
        ],
      ],
      10,
    );
    expect(r.map((e) => e.em.slice(11, 13))).toEqual(['11', '10', '09', '08']);
  });

  it('corta no limite, ficando com os mais novos', () => {
    const r = mesclarEventos(
      [
        [
          evento('2026-10-15T01:00:00.000Z'),
          evento('2026-10-15T03:00:00.000Z'),
          evento('2026-10-15T02:00:00.000Z'),
        ],
      ],
      2,
    );
    expect(r.map((e) => e.em.slice(11, 13))).toEqual(['03', '02']);
  });

  it('listas vazias não quebram', () => {
    expect(mesclarEventos([[], []], 5)).toEqual([]);
  });
});

describe('AdminTorreService.visao', () => {
  function montar() {
    const prisma: any = {
      coleta: {
        groupBy: jest.fn(async () => [
          { status: 'disponivel', _count: { _all: 412 } },
          { status: 'negociando', _count: { _all: 138 } },
          { status: 'agendada', _count: { _all: 164 } },
          { status: 'em_transito', _count: { _all: 71 } },
        ]),
        findMany: jest.fn(async ({ where }: any) => {
          if (where?.canceladaEm) {
            return [
              { id: 2224, canceladaEm: new Date('2026-10-15T11:31:47.000Z') },
            ];
          }
          if (where?.criadoEm) {
            return [
              { criadoEm: new Date('2026-10-15T11:10:00.000Z') },
              { criadoEm: new Date('2026-10-15T11:40:00.000Z') },
            ];
          }
          if (where?.status) {
            return [
              {
                id: 1,
                status: 'disponivel',
                latOrigem: -19.9,
                lngOrigem: -43.9,
              },
            ];
          }
          return [{ id: 2232, criadoEm: new Date('2026-10-15T11:20:00.000Z') }];
        }),
      },
      pagamentoEvento: {
        findMany: jest.fn(async ({ where }: any) =>
          where?.para
            ? [{ criadoEm: new Date('2026-10-15T11:30:00.000Z') }]
            : [
                {
                  criadoEm: new Date('2026-10-15T11:35:02.000Z'),
                  de: 'aguardando',
                  para: 'recusado',
                  detalhe: 'cartão recusado',
                  pagamento: { coletaId: 2236 },
                },
              ],
        ),
      },
      documentoEvento: {
        findMany: jest.fn(async () => [
          {
            criadoEm: new Date('2026-10-15T11:33:20.000Z'),
            de: 'pendente',
            para: 'falhou',
            documento: { coletaId: 2218, tipo: 'mtr' },
          },
        ]),
      },
      usuario: {
        findMany: jest.fn(async () => [
          { id: 402, criadoEm: new Date('2026-10-15T10:57:00.000Z') },
        ]),
      },
      logAuditoria: {
        findMany: jest.fn(async () => [
          { criadoEm: new Date('2026-10-15T11:34:10.000Z'), entidadeId: 318 },
          { criadoEm: new Date('2026-10-15T11:20:00.000Z'), entidadeId: null },
        ]),
      },
    };
    const metricas = new MetricasService();
    return {
      prisma,
      metricas,
      servico: new AdminTorreService(prisma, metricas),
    };
  }

  it('os contadores somam os status certos', async () => {
    const { servico } = montar();
    const r = await servico.visao(AGORA);

    // ativos = disponível + negociando + agendada; em trânsito é à parte.
    expect(r.contadores.pedidosAtivos).toBe(412 + 138 + 164);
    expect(r.contadores.emTransito).toBe(71);
    expect(r.porStatus).toEqual({
      disponivel: 412,
      negociando: 138,
      agendada: 164,
      em_transito: 71,
    });
  });

  it('usuários online vêm da atividade registrada pela JwtStrategy', async () => {
    const { servico, metricas } = montar();
    metricas.registrarAtividade(1);
    metricas.registrarAtividade(2);
    const r = await servico.visao(AGORA);
    expect(r.contadores.usuariosOnline).toBe(2);
  });

  it('o mapa entrega só o que o desenho precisa', async () => {
    const r = await montar().servico.visao(AGORA);
    expect(r.mapa).toEqual([
      { id: 1, status: 'disponivel', lat: -19.9, lng: -43.9 },
    ]);
  });

  it('as séries por hora têm 12 pontos e contam no ponto certo', async () => {
    const r = await montar().servico.visao(AGORA);

    expect(r.series.novosPedidosPorHora).toHaveLength(12);
    expect(r.series.novosPedidosPorHora[11]).toBe(2);
    expect(r.series.pagamentosPorHora).toHaveLength(12);
    expect(r.series.pagamentosPorHora[11]).toBe(1);
    expect(r.series.requisicoesPorMinuto).toHaveLength(60);
  });

  it('o feed mistura as origens, marca alertas e vem do mais novo ao mais antigo', async () => {
    const { eventos } = await montar().servico.visao(AGORA);

    const horarios = eventos.map((e) => e.em);
    expect(horarios).toEqual([...horarios].sort().reverse());

    const porTipo = (t: string) => eventos.filter((e) => e.tipo === t);
    expect(porTipo('PAGAMENTO')[0].severidade).toBe('alerta'); // recusado
    expect(porTipo('DOCUMENTO')[0].severidade).toBe('alerta'); // falhou
    expect(porTipo('DOCUMENTO')[0].texto).toContain('MTR #2218');
    expect(porTipo('LOGIN_FALHO')).toHaveLength(2);
    expect(porTipo('LOGIN_FALHO')[1].texto).toContain('desconhecido');
    expect(porTipo('NOVA_COLETA')[0].severidade).toBe('normal');
  });

  it('o feed não expõe e-mail nem nome: só o número da conta', async () => {
    const { eventos } = await montar().servico.visao(AGORA);
    const texto = JSON.stringify(eventos);
    expect(texto).not.toMatch(/@/);
  });
});
