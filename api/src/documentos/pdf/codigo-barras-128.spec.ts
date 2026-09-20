import {
  PADROES_CODE128,
  valoresCode128C,
  modulosCode128C,
} from './codigo-barras-128';

/**
 * A TABELA É O RISCO DESTE MÓDULO.
 *
 * São 107 padrões transcritos à mão. Um dígito trocado produz um código de
 * barras que o leitor recusa — e ninguém descobre isso olhando o PDF, porque
 * barras erradas parecem barras certas. Por isso o primeiro bloco de testes
 * não prova nada sobre o DANFE: ele prova que a tabela obedece às regras
 * estruturais do Code 128, que é onde o erro de transcrição aparece.
 */
describe('tabela do Code 128 — os invariantes que pegam erro de transcrição', () => {
  it('tem exatamente 107 padrões (0 a 106)', () => {
    expect(PADROES_CODE128).toHaveLength(107);
  });

  it('todo padrão de 0 a 105 tem 6 elementos que somam 11 módulos', () => {
    // Esta é a regra que dá nome ao formato: "128" é a quantidade de
    // símbolos, mas o "11" é a largura fixa de cada caractere. Um dígito
    // trocado quase sempre quebra a soma.
    for (let valor = 0; valor <= 105; valor++) {
      const padrao = PADROES_CODE128[valor];
      expect(`${valor}:${padrao.length}`).toBe(`${valor}:6`);
      const soma = [...padrao].reduce((a, c) => a + Number(c), 0);
      expect(`${valor}:${soma}`).toBe(`${valor}:11`);
    }
  });

  it('o Stop tem 7 elementos que somam 13 módulos', () => {
    const stop = PADROES_CODE128[106];
    expect(stop).toHaveLength(7);
    expect([...stop].reduce((a, c) => a + Number(c), 0)).toBe(13);
  });

  it('nenhum elemento passa de 4 módulos', () => {
    for (const padrao of PADROES_CODE128) {
      for (const c of padrao) {
        expect(Number(c)).toBeGreaterThanOrEqual(1);
        expect(Number(c)).toBeLessThanOrEqual(4);
      }
    }
  });

  it('os padrões conhecidos de Start C e Stop batem com a norma', () => {
    expect(PADROES_CODE128[105]).toBe('211232');
    expect(PADROES_CODE128[106]).toBe('2331112');
  });
});

describe('valoresCode128C — Start, dados e verificador', () => {
  it('codifica os dígitos aos pares, depois do Start C', () => {
    // '1234' -> Start C, 12, 34, verificador
    const v = valoresCode128C('1234');
    expect(v.slice(0, 3)).toEqual([105, 12, 34]);
    expect(v).toHaveLength(4);
  });

  it('calcula o verificador pela soma ponderada', () => {
    // (105 + 12*1 + 34*2) % 103 = (105 + 12 + 68) % 103 = 185 % 103 = 82
    expect(valoresCode128C('1234')[3]).toBe(82);
  });

  it('aceita a chave de 44 dígitos sem precisar trocar de subconjunto', () => {
    const chave = '3126090000000000550010000002199774678200';
    const v = valoresCode128C(chave + '1234');
    // Start + 22 pares + verificador
    expect(v).toHaveLength(1 + 22 + 1);
    expect(v[0]).toBe(105);
    expect(v[v.length - 1]).toBeGreaterThanOrEqual(0);
    expect(v[v.length - 1]).toBeLessThan(103);
  });

  it('recusa em vez de desenhar errado', () => {
    // Barras erradas parecem barras certas: melhor não desenhar.
    expect(valoresCode128C('123')).toEqual([]); // ímpar
    expect(valoresCode128C('')).toEqual([]);
    expect(valoresCode128C('abc')).toEqual([]);
    expect(valoresCode128C(null as any)).toEqual([]);
  });

  it('ignora separadores, porque a chave costuma vir agrupada', () => {
    expect(valoresCode128C('12 34')).toEqual(valoresCode128C('1234'));
  });
});

describe('modulosCode128C — o desenho', () => {
  it('a largura total é a soma dos caracteres mais o Stop', () => {
    const chave = '31260900000000005500100000021997746782';
    const modulos = modulosCode128C(chave);
    const total = modulos.reduce((a, b) => a + b, 0);
    // Start + 19 pares + verificador = 21 caracteres de 11 módulos, + Stop 13
    const caracteres = 1 + chave.length / 2 + 1;
    expect(total).toBe(caracteres * 11 + 13);
  });

  it('começa por barra e termina pela barra dupla do Stop', () => {
    const modulos = modulosCode128C('1234');
    // Start C = 211232: primeiro elemento (barra) tem 2 módulos
    expect(modulos[0]).toBe(2);
    // Stop = 2331112: último elemento é a barra final de 2 módulos
    expect(modulos[modulos.length - 1]).toBe(2);
  });

  it('não devolve nada quando os dígitos não servem', () => {
    expect(modulosCode128C('123')).toEqual([]);
  });
});
