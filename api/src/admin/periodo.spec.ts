import {
  contarPorFaixa,
  dividirEmFaixas,
  faixasDoPeriodo,
  indiceDaFaixa,
  janelaDoPeriodo,
  periodoValido,
  reais,
  ultimasHoras,
  variacaoPercentual,
} from './periodo';

const AGORA = new Date('2026-10-15T12:00:00.000Z');

describe('janelaDoPeriodo', () => {
  it('30d vai de 30 dias atrás até agora', () => {
    const j = janelaDoPeriodo('30d', AGORA);
    expect(j.ate).toEqual(AGORA);
    expect(j.desde.toISOString()).toBe('2026-09-15T12:00:00.000Z');
  });

  it('a janela anterior tem o mesmo tamanho e termina onde a atual começa', () => {
    const j = janelaDoPeriodo('7d', AGORA);
    const tamanho = j.ate.getTime() - j.desde.getTime();
    expect(j.desde.getTime() - j.anteriorDesde.getTime()).toBe(tamanho);
  });

  it('periodo desconhecido volta ao padrão de 30 dias', () => {
    expect(periodoValido('90d')).toBe('30d');
    expect(periodoValido(undefined)).toBe('30d');
    expect(periodoValido('24h')).toBe('24h');
  });
});

describe('dividirEmFaixas', () => {
  it('cobre o intervalo inteiro sem buraco nem sobreposição', () => {
    const desde = new Date('2026-10-01T00:00:00.000Z');
    const ate = new Date('2026-10-08T00:00:00.000Z');
    const faixas = dividirEmFaixas(desde, ate, 7);

    expect(faixas).toHaveLength(7);
    expect(faixas[0].inicio).toEqual(desde);
    expect(faixas[6].fim).toEqual(ate);
    for (let i = 1; i < faixas.length; i++) {
      expect(faixas[i].inicio).toEqual(faixas[i - 1].fim);
    }
  });

  it('cada período tem o número de faixas que o gráfico espera', () => {
    const contar = (p: any) =>
      faixasDoPeriodo(p, janelaDoPeriodo(p, AGORA)).length;
    expect([contar('24h'), contar('7d'), contar('30d'), contar('12m')]).toEqual(
      [8, 7, 6, 12],
    );
  });
});

describe('indiceDaFaixa / contarPorFaixa', () => {
  const faixas = dividirEmFaixas(
    new Date('2026-10-01T00:00:00.000Z'),
    new Date('2026-10-03T00:00:00.000Z'),
    2,
  );

  it('a fronteira entre duas faixas pertence à SEGUNDA', () => {
    expect(indiceDaFaixa(new Date('2026-10-02T00:00:00.000Z'), faixas)).toBe(1);
  });

  it('o instante final pertence à última faixa', () => {
    expect(indiceDaFaixa(new Date('2026-10-03T00:00:00.000Z'), faixas)).toBe(1);
  });

  it('fora do intervalo devolve -1 e não é contado', () => {
    expect(indiceDaFaixa(new Date('2026-09-30T23:59:59.000Z'), faixas)).toBe(
      -1,
    );
    expect(
      contarPorFaixa(
        [
          new Date('2026-10-01T10:00:00.000Z'),
          new Date('2026-10-02T10:00:00.000Z'),
          new Date('2026-10-02T11:00:00.000Z'),
          new Date('2026-12-01T00:00:00.000Z'),
        ],
        faixas,
      ),
    ).toEqual([1, 2]);
  });
});

describe('ultimasHoras', () => {
  it('devolve N faixas de uma hora terminando agora', () => {
    const horas = ultimasHoras(12, AGORA);
    expect(horas).toHaveLength(12);
    expect(horas[11].fim).toEqual(AGORA);
    expect(horas[0].inicio.toISOString()).toBe('2026-10-15T00:00:00.000Z');
  });
});

describe('reais / variacaoPercentual', () => {
  it('arredonda para centavos e trata nulo e lixo como zero', () => {
    expect(reais('11.8049')).toBe(11.8);
    expect(reais(null)).toBe(0);
    expect(reais(undefined)).toBe(0);
    expect(reais('abc')).toBe(0);
  });

  it('variação sobre base zero é nula, não infinita', () => {
    expect(variacaoPercentual(100, 0)).toBeNull();
    expect(variacaoPercentual(110, 100)).toBe(10);
    expect(variacaoPercentual(90, 100)).toBe(-10);
  });
});
