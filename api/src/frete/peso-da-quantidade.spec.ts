import { pesoDaQuantidade } from './peso-da-quantidade';

/**
 * O texto de "Quantidade aproximada" é livre. Estes casos fixam o que vira
 * peso e, tão importante quanto, o que não vira: um número sem unidade lido
 * como quilo erraria o frete por mil sem ninguém perceber.
 */
describe('pesoDaQuantidade — o que vira peso', () => {
  it.each([
    ['1kg', 1],
    ['Aprox. 150kg', 150],
    ['150 KG', 150],
    ['150 kgs', 150],
    ['50 quilos', 50],
    ['2 Quilogramas', 2],
    ['30 kilos', 30],
    ['aprox.1kg', 1],
    ['1kg.', 1],
  ])('"%s" é %s kg', (texto, kg) => {
    expect(pesoDaQuantidade(texto)).toBe(kg);
  });

  it.each([
    ['1.500 kg', 1500],
    ['1.500,5 kg', 1500.5],
    ['2,5 kg', 2.5],
    ['1.5kg', 1.5],
  ])('lê o número à brasileira: "%s" é %s kg', (texto, kg) => {
    expect(pesoDaQuantidade(texto)).toBe(kg);
  });

  it.each([
    ['1 tonelada', 1000],
    ['2 toneladas', 2000],
    ['1,5 t', 1500],
    ['3 ton', 3000],
    ['500 g', 0.5],
    ['250 gramas', 0.25],
    ['100 gr', 0.1],
  ])('converte a unidade: "%s" é %s kg', (texto, kg) => {
    expect(pesoDaQuantidade(texto)).toBe(kg);
  });

  it('soma pesos de cargas diferentes', () => {
    expect(pesoDaQuantidade('papel 10 kg e vidro 20 kg')).toBe(30);
    expect(pesoDaQuantidade('1 t de papelão, 500 kg de plástico')).toBe(1500);
  });

  it.each([
    ['50 a 100 kg', 100],
    ['50kg a 100kg', 100],
    ['50kg-100kg', 100],
    ['entre 50kg e 100kg', 100],
    ['80 kg até 120 kg', 120],
    ['60kg ou 50kg', 60],
  ])('faixa fica com o maior número: "%s" é %s kg', (texto, kg) => {
    expect(pesoDaQuantidade(texto)).toBe(kg);
  });

  it('peso por unidade não é multiplicado: "5 sacos de 10 kg" é 10 kg', () => {
    // Limite conhecido e aceito: contar sacos pediria entender a frase. O
    // vendedor que quiser precisão tem o campo de peso por material.
    expect(pesoDaQuantidade('5 sacos de 10 kg')).toBe(10);
  });
});

describe('pesoDaQuantidade — o que não vira peso', () => {
  it.each([
    ['2 sacolas'],
    ['50'],
    ['5 tambores'],
    ['10 galões'],
    ['3 toneladinhas'],
    ['uma caçamba'],
    ['0 kg'],
    ['0,0001 g'],
    [''],
    ['   '],
  ])('"%s" fica sem peso', (texto) => {
    expect(pesoDaQuantidade(texto)).toBeNull();
  });

  it('o que não é texto fica sem peso', () => {
    for (const valor of [null, undefined, 50, {}, ['1kg']]) {
      expect(pesoDaQuantidade(valor)).toBeNull();
    }
  });
});
