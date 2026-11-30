/**
 * Quem faz o transporte de uma janela de coleta.
 *
 * Decisão do autor (30/11/2026), para o código, o TCC e a documentação: no
 * cadastro do resíduo o vendedor diz, por janela, se o transporte é de uma
 * transportadora (terceiro), do comprador ou dele mesmo. NÃO existe coluna
 * para isso — e de propósito: cada modo é só uma combinação de
 * `Disponibilidade.tiposLogistica`, a lista que a janela já guarda e que o
 * fluxo de compra e a conta do dinheiro (`calculo-financeiro.ts`) já sabem ler.
 * Uma coluna nova seria uma segunda fonte da mesma verdade e exigiria migração
 * num banco mantido à mão.
 *
 *   terceiro   ['terceirizada']              o frete entra no total e, depois
 *                                            do pagamento, abre a solicitação
 *                                            para as transportadoras
 *   comprador  ['retirada', 'terceirizada']  no checkout: "Você tem transporte
 *                                            próprio?" Sim = retirada (sem
 *                                            frete); Não = terceirizada
 *   vendedor   ['entrega_gerador']           o frete entra no total e vai para
 *                                            o vendedor; sem solicitação a
 *                                            terceiro
 *
 * As janelas cadastradas antes desta regra podem ter qualquer outra
 * combinação. Elas continuam valendo como estão; para MOSTRAR o modo, vale o
 * mais próximo (`modoMaisProximo`). A mesma regra existe na web
 * (`frontend/js/components/common.jsx`) e no app
 * (`mobile/lib/features/mapa/data/modo_de_transporte.dart`).
 */

export type ModoTransporte = 'terceiro' | 'comprador' | 'vendedor';

/** Na ordem em que as telas listam e em que o empate é desfeito. */
export const MODOS_TRANSPORTE: readonly ModoTransporte[] = [
  'terceiro',
  'comprador',
  'vendedor',
];

/** As listas exatas que cada modo grava em `tiposLogistica`. */
export const TIPOS_DO_MODO: Readonly<Record<ModoTransporte, readonly string[]>> =
  {
    terceiro: ['terceirizada'],
    comprador: ['retirada', 'terceirizada'],
    vendedor: ['entrega_gerador'],
  };

function conjunto(tipos: readonly unknown[] | null | undefined): Set<string> {
  return new Set(
    (Array.isArray(tipos) ? tipos : []).filter(
      (t): t is string => typeof t === 'string',
    ),
  );
}

/**
 * O modo cuja lista é EXATAMENTE a da janela, ou `null` quando a janela tem
 * uma combinação antiga. É o que decide se a regra nova vale com rigor (a
 * modalidade da compra tem de pertencer à janela) ou se a janela segue a regra
 * antiga.
 */
export function modoExato(
  tipos: readonly unknown[] | null | undefined,
): ModoTransporte | null {
  const da = conjunto(tipos);
  for (const modo of MODOS_TRANSPORTE) {
    const doModo = TIPOS_DO_MODO[modo];
    if (doModo.length === da.size && doModo.every((t) => da.has(t))) {
      return modo;
    }
  }
  return null;
}

/**
 * O modo mais parecido com a combinação da janela: o de maior semelhança de
 * Jaccard (|A ∩ B| / |A ∪ B|) entre as duas listas. Empate fica com o
 * primeiro de `MODOS_TRANSPORTE`. Janela sem modalidade nenhuma não tem modo.
 *
 * Exemplos: as três modalidades → comprador (2/3); só retirada → comprador
 * (1/2); retirada + entrega → vendedor (1/2 contra 1/3); entrega +
 * terceirizada → terceiro (empate de 1/2 com vendedor, desfeito pela ordem).
 *
 * A comparação é feita em frações inteiras (produto cruzado), sem divisão em
 * ponto flutuante: o app e a web repetem a mesma conta, e as três precisam
 * desempatar igual.
 */
export function modoMaisProximo(
  tipos: readonly unknown[] | null | undefined,
): ModoTransporte | null {
  const da = conjunto(tipos);
  if (da.size === 0) return null;

  let melhor: ModoTransporte | null = null;
  let melhorInter = 0;
  let melhorUniao = 1;
  for (const modo of MODOS_TRANSPORTE) {
    const doModo = new Set(TIPOS_DO_MODO[modo]);
    let inter = 0;
    for (const t of da) if (doModo.has(t)) inter++;
    const uniao = da.size + doModo.size - inter;
    // inter/uniao > melhorInter/melhorUniao, sem dividir.
    if (inter > 0 && inter * melhorUniao > melhorInter * uniao) {
      melhor = modo;
      melhorInter = inter;
      melhorUniao = uniao;
    }
  }
  return melhor;
}

/**
 * Os modos das janelas de um card, sem repetição e na ordem de
 * `MODOS_TRANSPORTE`. É o que o card mostra em "Quem faz o transporte".
 */
export function modosDasJanelas(
  janelas: Array<{ tiposLogistica?: unknown }> | null | undefined,
  lerTipos: (valor: unknown) => string[],
): ModoTransporte[] {
  const achados = new Set<ModoTransporte>();
  for (const janela of Array.isArray(janelas) ? janelas : []) {
    const modo = modoMaisProximo(lerTipos(janela?.tiposLogistica));
    if (modo) achados.add(modo);
  }
  return MODOS_TRANSPORTE.filter((m) => achados.has(m));
}
