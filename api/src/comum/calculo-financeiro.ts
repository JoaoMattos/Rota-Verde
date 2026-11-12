/**
 * A aritmética do dinheiro da operação de compra.
 *
 * Mora aqui, e só aqui, porque três lugares precisam da mesma conta: a tela que
 * avisa o comprador quanto vai custar (definirLogistica), a cobrança
 * (pagamentos) e o registro de comissão (Transacao). Quando essa conta estava
 * repetida, bastava alterar um dos lados para o sistema cobrar um valor e
 * registrar outro.
 *
 * TUDO EM CENTAVOS INTEIROS. Fazer conta de dinheiro em ponto flutuante já está
 * registrado na documentação como fragilidade deste código; esta entrega não
 * amplia a fragilidade — converte para reais só na borda.
 *
 * Regra vigente, decidida em 13/09/2026 e conferida com o autor:
 *
 *   P = preço do material   F = preço do frete definido pelo vendedor
 *
 *   retirada          comprador P + 1%P        vendedor P - 1%P
 *   entrega_gerador   comprador P + 1%P + F    vendedor P - 1%P + F
 *   terceirizada      comprador P + 1%P + F    vendedor P - 1%P    transportadora F - 1%F
 *
 * A comissão de 1% do comprador incide só sobre P, nunca sobre o frete.
 *
 * O 1% do transporte incide SÓ na terceirizada, e sai de quem presta o
 * serviço: a transportadora. Corrigido pelo autor em 20/09/2026. Até então
 * também incidia na entrega pelo vendedor, o que estava errado quanto ao fato
 * gerador — a plataforma cobra por intermediar transporte, e ali não há
 * transporte intermediado. Empresa com frota própria só reaproveita um
 * caminhão que já ia rodar.
 */

export type TipoLogisticaFinanceiro =
  | 'retirada'
  | 'entrega_gerador'
  | 'terceirizada';

/** 1% sobre a compra, 1% sobre a venda, 1% sobre o transporte. */
export const TAXA_COMPRA = 0.01;
export const TAXA_VENDA = 0.01;
export const TAXA_TRANSPORTE = 0.01;

export interface FechamentoFinanceiro {
  /** Preço do material, em centavos. */
  valorMaterial: number;
  /** Frete efetivamente cobrado do comprador. Zero na retirada. */
  freteCobrado: number;
  /** Frete pago a terceiro. Só na modalidade terceirizada. */
  fretePagoTerceiro: number;
  /** Frete que o vendedor bancou entregando com meios próprios. */
  freteAbsorvidoVendedor: number;

  comissaoComprador: number;
  comissaoVendedor: number;
  comissaoTransporte: number;
  totalPlataforma: number;

  /** O que o comprador paga. É o valor da cobrança. */
  totalComprador: number;
  /** O que o vendedor recebe. */
  liquidoVendedor: number;
  /** O que a transportadora recebe. Zero quando não há terceiro. */
  liquidoTransportadora: number;

  tipoLogistica: TipoLogisticaFinanceiro;
}

/** Converte reais (number ou Decimal do Prisma) para centavos inteiros. */
export function paraCentavos(valor: unknown): number {
  const n = Number(valor ?? 0);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Math.round(n * 100);
}

/** Converte centavos inteiros para reais, com duas casas. */
export function paraReais(centavos: number): number {
  return Math.round(centavos) / 100;
}

/**
 * O 1% de uma base em centavos, arredondado ao centavo mais próximo.
 *
 * Arredondar aqui, e não no fim, garante que a soma das partes bata com o total
 * cobrado: se a comissão fosse arredondada só na gravação, o comprador poderia
 * pagar um centavo a mais ou a menos do que a soma das linhas do extrato.
 */
function fatia(baseCentavos: number, taxa: number): number {
  return Math.round(baseCentavos * taxa);
}

/**
 * Calcula o fechamento de uma operação.
 *
 * @param precoMaterial preço acordado do resíduo, em reais
 * @param precoFrete    frete definido pelo vendedor na criação do card, em reais
 * @param tipoLogistica modalidade escolhida pelo comprador
 */
export function calcularFechamento(
  precoMaterial: unknown,
  precoFrete: unknown,
  tipoLogistica: TipoLogisticaFinanceiro,
): FechamentoFinanceiro {
  const P = paraCentavos(precoMaterial);
  const F = paraCentavos(precoFrete);

  // Na retirada o comprador vai buscar: não há frete, nem cobrança nem comissão.
  const temFrete = tipoLogistica !== 'retirada' && F > 0;
  const freteCobrado = temFrete ? F : 0;

  const fretePagoTerceiro = tipoLogistica === 'terceirizada' ? freteCobrado : 0;
  const freteAbsorvidoVendedor =
    tipoLogistica === 'entrega_gerador' ? freteCobrado : 0;

  const comissaoComprador = fatia(P, TAXA_COMPRA);
  const comissaoVendedor = fatia(P, TAXA_VENDA);

  // O 1% do transporte incide SÓ quando o frete é de terceiro.
  //
  // Regra corrigida pelo autor em 20/09/2026, depois de usar o sistema. Antes
  // ela também incidia na entrega pelo vendedor, sob o raciocínio de que ali
  // "quem transporta é o próprio vendedor". O raciocínio estava errado quanto
  // ao fato gerador: a plataforma cobra por intermediar um serviço de
  // transporte, e na entrega pelo vendedor não há serviço intermediado
  // nenhum. Empresa com frota própria — um CD, por exemplo — está só
  // reaproveitando um caminhão que já ia rodar, e cobrar 1% disso é cobrar
  // por um serviço que a plataforma não prestou.
  const comissaoTransporte =
    fretePagoTerceiro > 0 ? fatia(fretePagoTerceiro, TAXA_TRANSPORTE) : 0;

  const totalComprador = P + comissaoComprador + freteCobrado;

  // O vendedor sempre recebe o material menos o 1% da venda. Quando é ele quem
  // entrega, soma o frete INTEIRO que o comprador pagou: o frete é dele, e a
  // plataforma não tira fatia de transporte que ela não intermediou.
  const liquidoVendedor = P - comissaoVendedor + freteAbsorvidoVendedor;

  const liquidoTransportadora =
    fretePagoTerceiro > 0 ? fretePagoTerceiro - comissaoTransporte : 0;

  return {
    valorMaterial: P,
    freteCobrado,
    fretePagoTerceiro,
    freteAbsorvidoVendedor,
    comissaoComprador,
    comissaoVendedor,
    comissaoTransporte,
    totalPlataforma: comissaoComprador + comissaoVendedor + comissaoTransporte,
    totalComprador,
    liquidoVendedor,
    liquidoTransportadora,
    tipoLogistica,
  };
}

/** O mesmo fechamento, com todos os valores em reais, para respostas HTTP. */
export function fechamentoEmReais(f: FechamentoFinanceiro) {
  return {
    valorMaterial: paraReais(f.valorMaterial),
    freteCobrado: paraReais(f.freteCobrado),
    fretePagoTerceiro: paraReais(f.fretePagoTerceiro),
    freteAbsorvidoVendedor: paraReais(f.freteAbsorvidoVendedor),
    comissaoComprador: paraReais(f.comissaoComprador),
    comissaoVendedor: paraReais(f.comissaoVendedor),
    comissaoTransporte: paraReais(f.comissaoTransporte),
    totalPlataforma: paraReais(f.totalPlataforma),
    totalComprador: paraReais(f.totalComprador),
    liquidoVendedor: paraReais(f.liquidoVendedor),
    liquidoTransportadora: paraReais(f.liquidoTransportadora),
    tipoLogistica: f.tipoLogistica,
  };
}
