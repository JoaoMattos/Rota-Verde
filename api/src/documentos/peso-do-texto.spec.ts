import { pesoAproximadoDoTexto } from './peso-do-texto';

/**
 * Os casos vieram do banco de dev: são os textos que os usuários de fato
 * digitaram no card ("2", "1kg", "55", "8"), mais o placeholder que a tela
 * sugere. Teste de parser de texto humano só vale com texto humano.
 */
describe('pesoAproximadoDoTexto — o que os usuários realmente digitaram', () => {
  it.each([
    ['2', 2],
    ['1kg', 1],
    ['55', 55],
    ['8', 8],
    ['Aprox. 50kg, 2 sacolas', 50],
    ['50 kg', 50],
    ['1,5 kg', 1.5],
    ['1.5kg', 1.5],
    ['2 toneladas', 2000],
    ['2t', 2000],
    ['500 g', 0.5],
    ['500g', 0.5],
  ])('lê %p como %p kg', (texto, esperado) => {
    expect(pesoAproximadoDoTexto(texto)).toBe(esperado);
  });
});

describe('pesoAproximadoDoTexto — recusa em vez de chutar', () => {
  it.each([
    ['', 'vazio'],
    ['   ', 'só espaço'],
    ['bastante', 'sem número'],
    ['sacolas', 'sem número'],
    ['0', 'zero'],
    ['0 kg', 'zero com unidade'],
    ['-5', 'negativo não casa como número positivo'],
    ['999999 kg', 'acima do teto de 45 t'],
    ['100 toneladas', 'acima do teto de 45 t'],
  ])('devolve 0 para %p (%s)', (texto) => {
    expect(pesoAproximadoDoTexto(texto)).toBe(0);
  });

  it('não quebra com nulo, indefinido ou objeto', () => {
    expect(pesoAproximadoDoTexto(null)).toBe(0);
    expect(pesoAproximadoDoTexto(undefined)).toBe(0);
    expect(pesoAproximadoDoTexto({} as any)).toBe(0);
  });
});

describe('pesoAproximadoDoTexto — os limites que ele NÃO resolve', () => {
  // Estes casos estão aqui para ficar REGISTRADO que a leitura erra, e por
  // quê. É o motivo de toda leitura desta função virar pendência no
  // documento em vez de número confiável.

  it('erra quando o primeiro número não é o peso', () => {
    // O "kg" pertence ao 30, mas o primeiro número é o 2.
    expect(pesoAproximadoDoTexto('2 sacolas de 30 kg')).toBe(2);
  });

  it('erra quando há multiplicação implícita', () => {
    // O certo seriam 1000 kg; ele lê o 2.
    expect(pesoAproximadoDoTexto('2 big bags de 500kg')).toBe(2);
  });

  it('o teto corta valor plausível em operação grande', () => {
    // 50 t é carga real de carreta, e mesmo assim é recusada: o limite do MTR
    // é por resíduo, e passar disso exige mais de um manifesto.
    expect(pesoAproximadoDoTexto('50 toneladas')).toBe(0);
  });
});
