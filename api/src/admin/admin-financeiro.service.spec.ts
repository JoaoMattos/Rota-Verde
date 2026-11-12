import { AdminFinanceiroService } from './admin-financeiro.service';

const AGORA = new Date('2026-10-15T12:00:00.000Z');

/**
 * Dublê de Prisma que RESPONDE PELO FILTRO, e não pela ordem das chamadas.
 *
 * O serviço dispara dez consultas em `Promise.all`; um dublê que devolve "a
 * primeira, a segunda…" quebraria no dia em que alguém reordenasse a lista
 * sem mudar nada de comportamento.
 */
function montarPrisma(opcoes: {
  transacoesPeriodo: any[];
  somaAtual: { totalPlataforma: any; valorCompra: any };
  somaAnterior: { totalPlataforma: any; valorCompra: any };
  situacoes?: Array<{ situacao: string; n: number }>;
  eventos?: any[];
}) {
  const soma = (s: any, qtd = 0) => ({
    _sum: { valorTotal: s },
    _count: { _all: qtd },
  });

  return {
    transacao: {
      aggregate: jest.fn(async ({ where }: any) => ({
        _sum: where.criadoEm.lt ? opcoes.somaAnterior : opcoes.somaAtual,
      })),
      findMany: jest.fn(async () => opcoes.transacoesPeriodo),
    },
    pagamento: {
      groupBy: jest.fn(async ({ by }: any) =>
        by[0] === 'situacao'
          ? (opcoes.situacoes ?? []).map((s) => ({
              situacao: s.situacao,
              _count: { _all: s.n },
            }))
          : [
              { meio: 'pix', _count: { _all: 7 } },
              { meio: 'debito', _count: { _all: 1 } },
            ],
      ),
      aggregate: jest.fn(async ({ where }: any) => {
        switch (where.situacao) {
          case 'em_custodia':
            return soma('63410.50', 163);
          case 'liberado':
            return soma('397240', 1288);
          case 'estornado':
            return soma('9580', 33);
          case 'aguardando':
            return soma('2184', 6);
        }
        return soma(null, 0);
      }),
    },
    pagamentoEvento: { findMany: jest.fn(async () => opcoes.eventos ?? []) },
  };
}

describe('AdminFinanceiroService.resumo', () => {
  const transacoes = [
    // última faixa de um dia (hoje)
    {
      criadoEm: new Date('2026-10-15T10:00:00.000Z'),
      comissaoComprador: '11.80',
      comissaoVendedor: '11.80',
      comissaoTransporte: null,
      totalPlataforma: '23.60',
    },
    // dois dias antes, com frete terceirizado
    {
      criadoEm: new Date('2026-10-13T15:00:00.000Z'),
      comissaoComprador: '32.00',
      comissaoVendedor: '32.00',
      comissaoTransporte: '4.10',
      totalPlataforma: '68.10',
    },
  ];

  const montar = (extra: any = {}) => {
    const prisma = montarPrisma({
      transacoesPeriodo: transacoes,
      somaAtual: { totalPlataforma: '91.70', valorCompra: '4380' },
      somaAnterior: { totalPlataforma: '50', valorCompra: '4000' },
      situacoes: [
        { situacao: 'liberado', n: 5 },
        { situacao: 'em_custodia', n: 2 },
      ],
      ...extra,
    });
    return { prisma, servico: new AdminFinanceiroService(prisma as any) };
  };

  it('receita, volume e a variação sobre o período anterior', async () => {
    const r = await montar().servico.resumo('7d', AGORA);

    expect(r.indicadores.receita).toEqual({ valor: 91.7, variacao: 83.4 });
    expect(r.indicadores.volume).toEqual({ valor: 4380, variacao: 9.5 });
    // 91,70 / 4380 = 2,09%
    expect(r.indicadores.taxa).toBe(2.1);
  });

  it('custódia, liberado, estornado e Pix a expirar vêm das consultas certas', async () => {
    const { indicadores } = await montar().servico.resumo('7d', AGORA);

    expect(indicadores.emCustodia).toEqual({ valor: 63410.5, quantidade: 163 });
    expect(indicadores.liberado).toEqual({ valor: 397240, quantidade: 1288 });
    expect(indicadores.estornado).toEqual({ valor: 9580, quantidade: 33 });
    expect(indicadores.pixAExpirar).toEqual({ valor: 2184, quantidade: 6 });
  });

  it('custódia NÃO obedece ao período: é o estoque de agora', async () => {
    const { prisma, servico } = montar();
    await servico.resumo('24h', AGORA);

    const chamada = prisma.pagamento.aggregate.mock.calls
      .map((c: any) => c[0].where)
      .find((w: any) => w.situacao === 'em_custodia');
    expect(chamada).toEqual({ situacao: 'em_custodia' });
  });

  it('distribui a receita nas faixas e soma as origens da comissão', async () => {
    const r = await montar().servico.resumo('7d', AGORA);

    expect(r.serie).toHaveLength(7);
    expect(r.serie[6].total).toBe(23.6);
    // 13/10 15:00 está a 5 dias e 3 horas do início (08/10 12:00): sexta faixa.
    expect(r.serie[5].total).toBe(68.1);
    expect(r.serie[5].transporte).toBe(4.1);
    // As faixas sem venda existem e valem zero: o gráfico não pode ter buraco.
    expect(r.serie[0].total).toBe(0);

    expect(r.origemReceita).toEqual({
      comprador: 43.8,
      vendedor: 43.8,
      transporte: 4.1,
    });
  });

  it('o funil e os meios trazem TODAS as chaves, mesmo com zero', async () => {
    const r = await montar().servico.resumo('7d', AGORA);

    expect(Object.keys(r.funil)).toEqual([
      'aguardando',
      'em_custodia',
      'liberado',
      'recusado',
      'expirado',
      'estornado',
      'cancelado',
    ]);
    expect(r.funil.liberado).toBe(5);
    expect(r.funil.recusado).toBe(0);
    expect(r.meios).toEqual({ pix: 7, credito: 0, debito: 1 });
  });

  it('sem nenhuma venda, tudo é zero e a variação e a taxa ficam nulas', async () => {
    const { servico } = montar({
      transacoesPeriodo: [],
      somaAtual: { totalPlataforma: null, valorCompra: null },
      somaAnterior: { totalPlataforma: null, valorCompra: null },
    });
    const r = await servico.resumo('30d', AGORA);

    expect(r.indicadores.receita).toEqual({ valor: 0, variacao: null });
    expect(r.indicadores.taxa).toBeNull();
    expect(r.serie.every((f) => f.total === 0)).toBe(true);
  });

  it('o livro-razão traz transição, ator, valor do pagamento e a marca de simulado', async () => {
    const { servico } = montar({
      eventos: [
        {
          id: 91,
          criadoEm: new Date('2026-10-15T11:35:02.000Z'),
          de: 'em_custodia',
          para: 'liberado',
          ator: 'sistema',
          detalhe: 'entrega confirmada',
          simulado: true,
          pagamento: { coletaId: 2231, valorTotal: '1191.80', simulado: true },
        },
        {
          id: 90,
          criadoEm: new Date('2026-10-15T11:00:00.000Z'),
          de: null,
          para: 'aguardando',
          ator: 'comprador',
          detalhe: null,
          simulado: true,
          pagamento: null,
        },
      ],
    });
    const r = await servico.resumo('7d', AGORA);

    expect(r.livroRazao[0]).toEqual({
      id: 91,
      em: '2026-10-15T11:35:02.000Z',
      coletaId: 2231,
      de: 'em_custodia',
      para: 'liberado',
      ator: 'sistema',
      valor: 1191.8,
      detalhe: 'entrega confirmada',
      simulado: true,
    });
    // Evento cujo pagamento sumiu não derruba a tela.
    expect(r.livroRazao[1].coletaId).toBeNull();
    expect(r.livroRazao[1].valor).toBe(0);
  });
});
