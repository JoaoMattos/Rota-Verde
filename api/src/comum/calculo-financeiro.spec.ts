import {
  calcularFechamento,
  paraCentavos,
  paraReais,
} from './calculo-financeiro';

/**
 * Os números de R$ 500 de material com R$ 80 de frete foram conferidos e
 * aprovados pelo autor em 13/09/2026. Se algum deles mudar, foi a regra de
 * negócio que mudou — e a mudança precisa ser combinada, não corrigida aqui.
 */
describe('calcularFechamento — os números aprovados', () => {
  const P = 500;
  const F = 80;

  it('retirada: sem frete, comprador 505,00 e vendedor 495,00', () => {
    const f = calcularFechamento(P, F, 'retirada');

    expect(paraReais(f.totalComprador)).toBe(505.0);
    expect(paraReais(f.liquidoVendedor)).toBe(495.0);
    expect(paraReais(f.liquidoTransportadora)).toBe(0);

    // Quem retira não paga frete, ainda que o card tenha preço de frete.
    expect(f.freteCobrado).toBe(0);
    expect(f.comissaoTransporte).toBe(0);
  });

  it('entrega pelo vendedor: comprador 585,00 e vendedor 575,00', () => {
    const f = calcularFechamento(P, F, 'entrega_gerador');

    expect(paraReais(f.totalComprador)).toBe(585.0);
    expect(paraReais(f.liquidoVendedor)).toBe(575.0);
    expect(paraReais(f.liquidoTransportadora)).toBe(0);

    // O frete fica INTEIRO com o vendedor, que fez a viagem com meios
    // próprios. A plataforma não cobra o 1% de transporte aqui porque não
    // intermediou transporte nenhum — regra corrigida pelo autor em
    // 20/09/2026. Antes o vendedor recebia 574,20.
    expect(paraReais(f.freteAbsorvidoVendedor)).toBe(80.0);
    expect(paraReais(f.fretePagoTerceiro)).toBe(0);
    expect(f.comissaoTransporte).toBe(0);
  });

  it('a entrega pelo vendedor paga menos comissao que a terceirizada', () => {
    const proprio = calcularFechamento(P, F, 'entrega_gerador');
    const terceiro = calcularFechamento(P, F, 'terceirizada');

    // O comprador paga o mesmo nas duas; o que muda é quanto a plataforma
    // retém. Se este teste inverter, a regra de 20/09 se perdeu.
    expect(proprio.totalComprador).toBe(terceiro.totalComprador);
    expect(proprio.totalPlataforma).toBeLessThan(terceiro.totalPlataforma);
    expect(paraReais(terceiro.totalPlataforma - proprio.totalPlataforma)).toBe(0.8);
  });

  it('terceirizada: comprador 585,00, vendedor 495,00, transportadora 79,20', () => {
    const f = calcularFechamento(P, F, 'terceirizada');

    expect(paraReais(f.totalComprador)).toBe(585.0);
    expect(paraReais(f.liquidoVendedor)).toBe(495.0);
    expect(paraReais(f.liquidoTransportadora)).toBe(79.2);

    expect(paraReais(f.fretePagoTerceiro)).toBe(80.0);
    expect(paraReais(f.freteAbsorvidoVendedor)).toBe(0);
  });
});

describe('calcularFechamento — a comissão', () => {
  it('o 1% do comprador incide só sobre o material, nunca sobre o frete', () => {
    const semFrete = calcularFechamento(500, 0, 'retirada');
    const comFrete = calcularFechamento(500, 80, 'terceirizada');

    // O frete muda o total, mas não a comissão de compra.
    expect(comFrete.comissaoComprador).toBe(semFrete.comissaoComprador);
  });

  it('a plataforma fica com 1% + 1% do material e 1% do frete', () => {
    const f = calcularFechamento(500, 80, 'terceirizada');
    expect(paraReais(f.totalPlataforma)).toBe(5.0 + 5.0 + 0.8);
  });

  it('só a terceirizada gera comissão de transporte', () => {
    expect(calcularFechamento(500, 80, 'retirada').comissaoTransporte).toBe(0);
    expect(calcularFechamento(500, 80, 'entrega_gerador').comissaoTransporte).toBe(0);
    expect(calcularFechamento(500, 80, 'terceirizada').comissaoTransporte).toBe(80);
  });

  it('a retirada não gera comissão de transporte', () => {
    const f = calcularFechamento(500, 80, 'retirada');
    expect(f.totalPlataforma).toBe(paraCentavos(10));
  });

  it('o dinheiro fecha: o que sai do comprador é o que entra nos três', () => {
    for (const tipo of ['retirada', 'entrega_gerador', 'terceirizada'] as const) {
      const f = calcularFechamento(437.77, 63.33, tipo);
      expect(f.totalComprador).toBe(
        f.liquidoVendedor + f.liquidoTransportadora + f.totalPlataforma,
      );
    }
  });
});

describe('calcularFechamento — as bordas', () => {
  it('card antigo sem preço de frete não cobra frete de ninguém', () => {
    const f = calcularFechamento(500, null, 'terceirizada');
    expect(f.freteCobrado).toBe(0);
    expect(paraReais(f.totalComprador)).toBe(505.0);
  });

  it('valor negativo ou inválido vira zero em vez de contaminar a conta', () => {
    expect(paraCentavos(-10)).toBe(0);
    expect(paraCentavos('abacaxi')).toBe(0);
    expect(paraCentavos(undefined)).toBe(0);
  });

  it('o arredondamento não perde centavo em valor quebrado', () => {
    // 1% de 333,33 é 3,3333 — precisa virar 3,33 e a soma continuar fechando.
    const f = calcularFechamento(333.33, 0, 'retirada');
    expect(paraReais(f.comissaoComprador)).toBe(3.33);
    expect(f.totalComprador).toBe(f.liquidoVendedor + f.totalPlataforma);
  });

  it('aceita Decimal do Prisma, que chega como objeto com toString', () => {
    const decimalFalso = { toString: () => '500.00' } as unknown;
    const f = calcularFechamento(decimalFalso, 80, 'terceirizada');
    expect(paraReais(f.totalComprador)).toBe(585.0);
  });
});
