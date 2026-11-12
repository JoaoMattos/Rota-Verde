import { celulaCsv, montarCsv } from './csv';

describe('celulaCsv', () => {
  it('neutraliza texto que o Excel leria como fórmula', () => {
    // O user-agent e o e-mail do login vêm de quem controla o cliente.
    for (const perigoso of [
      '=1+1',
      '+SOMA(A1)',
      '-2+3',
      '@cmd',
      '\tx',
      '\rx',
    ]) {
      expect(celulaCsv(perigoso).replace(/^"/, '')).toMatch(/^'/);
    }
  });

  it('número negativo continua número, sem apóstrofo', () => {
    expect(celulaCsv(-5)).toBe('-5');
  });

  it('protege separador, aspas e quebra de linha', () => {
    expect(celulaCsv('a;b')).toBe('"a;b"');
    expect(celulaCsv('diz "oi"')).toBe('"diz ""oi"""');
    expect(celulaCsv('linha1\nlinha2')).toBe('"linha1\nlinha2"');
  });

  it('nulo vira célula vazia e data vira ISO', () => {
    expect(celulaCsv(null)).toBe('');
    expect(celulaCsv(undefined)).toBe('');
    expect(celulaCsv(new Date('2026-10-15T12:00:00.000Z'))).toBe(
      '2026-10-15T12:00:00.000Z',
    );
  });
});

describe('montarCsv', () => {
  it('começa com BOM, separa por ponto e vírgula e termina com quebra', () => {
    const csv = montarCsv(
      ['a', 'b'],
      [
        [1, 'x'],
        [2, null],
      ],
    );
    expect(csv.charCodeAt(0)).toBe(0xfeff);
    expect(csv.slice(1)).toBe('a;b\r\n1;x\r\n2;\r\n');
  });
});
