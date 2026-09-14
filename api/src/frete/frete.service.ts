import { Injectable } from '@nestjs/common';
import { paraCentavos, paraReais } from '../comum/calculo-financeiro';

/**
 * ATENÇÃO AO QUE ESTES NÚMEROS SÃO.
 *
 * Tarifa base, custo por km, raio, custo por kg, piso, múltiplo e os fatores por
 * categoria são PARÂMETROS DE PRODUTO com valor inicial arbitrado. Não são
 * medições, não saíram de tabela de transportadora nem de pesquisa de mercado:
 * foram escolhidos para que o sistema tenha um ponto de partida coerente.
 *
 * O motivo é simples: não existe histórico de frete neste sistema para
 * calibrá-los. Nenhuma coleta foi transportada, nenhum valor real foi observado.
 * A coluna `coleta.frete_sugerido` foi criada justamente para isso — ela congela
 * o que o sistema sugeriu em cada card, ao lado do `preco_frete` que o vendedor
 * de fato escolheu, e é a diferença entre os dois, acumulada, que vai permitir
 * ajustar estes parâmetros com dado real mais adiante.
 *
 * Apresentá-los como medidos seria mentir. Enquanto não houver essa base, a
 * resposta desta rota é uma sugestão informada, não uma cotação.
 *
 * A fórmula também não usa distância real. Quando o card é criado ainda não há
 * comprador, portanto não há destino: `latDestino`/`lngDestino` não são gravados
 * em ponto nenhum do backend. O deslocamento entra como um raio fixo, e isso
 * está dito na memória de cálculo que vai na resposta.
 *
 *   bruto    = tarifaBase + (custoPorKm × raioKm) + (custoPorKg × pesoKg × fator)
 *   sugerido = arredondaPara5(max(bruto, piso))
 */

/** Parâmetros da fórmula, em reais. Ver a advertência no topo do arquivo. */
export const PARAMETROS_FRETE = {
  tarifaBase: 25.0,
  custoPorKm: 2.5,
  /** Raio fixo: na criação do card não há destino para medir distância. */
  raioKm: 15,
  custoPorKg: 0.08,
  piso: 30.0,
  multiplo: 5.0,
  /** Peso assumido por material quando o vendedor não informou nenhum. */
  pesoPadraoKg: 100,
} as const;

/**
 * Quanto cada categoria encarece o manuseio, por densidade e dificuldade.
 *
 * Vidro pesa muito por volume e quebra; metal e eletrônico exigem carga e
 * descarga cuidadosas; óleo precisa de recipiente estanque; orgânico vaza e
 * cheira. Plástico, papel e papelão são a referência 1,0.
 */
export const FATORES_CATEGORIA: Record<string, number> = {
  vidro: 1.3,
  metal: 1.2,
  eletronico: 1.2,
  oleo: 1.15,
  organico: 1.1,
  plastico: 1.0,
  papel: 1.0,
  papelao: 1.0,
  outro: 1.0,
};

/** Fator de quem não está na tabela. Ver `sugerir` para quando isso acontece. */
export const FATOR_PADRAO = 1.0;

export interface MaterialParaSugestao {
  categoria: string;
  quantidadeEstimadaKg?: number | null;
}

export interface EntradaSugestaoFrete {
  materiais: MaterialParaSugestao[];
  cepOrigem?: string | null;
}

export interface ItemMemoriaFrete {
  rotulo: string;
  /** De onde saiu o número, em texto, para a tela mostrar ao vendedor. */
  detalhe: string;
  /** Em reais. */
  valor: number;
}

export interface MemoriaFrete {
  itens: ItemMemoriaFrete[];
  pesoTotalKg: number;
  fatorAplicado: number;
  categoriaDoFator: string | null;
  fatoresConsiderados: {
    categoria: string;
    fator: number;
    pesoKg: number;
    pesoEstimado: boolean;
  }[];
  bruto: number;
  piso: number;
  multiplo: number;
  /** O que o piso e o arredondamento fizeram com o bruto, em texto. */
  arredondamento: string;
  parametros: typeof PARAMETROS_FRETE;
  /** A advertência do topo do arquivo, para a tela não ter como omiti-la. */
  origemDosParametros: string;
  /** Informado pelo vendedor e não usado na conta. Ver o DTO. */
  cepOrigem: string | null;
}

export interface SugestaoFreteResposta {
  /** Em reais, já no múltiplo de R$ 5,00. */
  valorSugerido: number;
  memoria: MemoriaFrete;
  estimouPeso: boolean;
  aviso?: string;
}

const ORIGEM_DOS_PARAMETROS =
  'Tarifa base, custo por km, raio, custo por kg, piso e fatores por categoria ' +
  'são parâmetros de produto com valor inicial arbitrado, não medições de ' +
  'mercado: o sistema ainda não tem histórico de frete para calibrá-los. O valor ' +
  'sugerido de cada card fica guardado exatamente para permitir essa calibração.';

/**
 * Formata reais à mão em vez de usar `Intl.NumberFormat`.
 *
 * O formatador de moeda do ICU insere espaço não separável entre o símbolo e o
 * número, e o resultado muda conforme o ICU instalado no ambiente — a memória
 * de cálculo passaria a depender de onde a API está rodando.
 */
function emReais(valor: number): string {
  return `R$ ${valor.toFixed(2).replace('.', ',')}`;
}

/** Número com vírgula decimal e sem zeros à toa: 1,3 · 15 · 250,5. */
function emNumero(valor: number): string {
  return String(valor).replace('.', ',');
}

/**
 * Aplica o piso e arredonda para o múltiplo de R$ 5,00 mais próximo. Em centavos.
 *
 * Fica exposto porque com os parâmetros de hoje o piso nunca pega — só a tarifa
 * base com o deslocamento já dá R$ 62,50 — e a única forma honesta de provar que
 * ele funciona é testar a função direto, com um bruto que caia abaixo dele. O
 * piso continua no cálculo porque é parâmetro que sobrevive à recalibração: se a
 * tarifa base cair, é ele que impede uma viagem sair por quase nada.
 *
 * O arredondamento é para o mais próximo, não para cima. Empate sobe (R$ 142,50
 * vira R$ 145,00), que é o comportamento de `Math.round`. Nenhum arredondamento
 * fura o piso porque o próprio piso é múltiplo de R$ 5,00.
 */
export function aplicarPisoEMultiplo(brutoCentavos: number): number {
  const pisoCentavos = paraCentavos(PARAMETROS_FRETE.piso);
  const multiploCentavos = paraCentavos(PARAMETROS_FRETE.multiplo);
  const comPiso = Math.max(brutoCentavos, pisoCentavos);
  return Math.round(comPiso / multiploCentavos) * multiploCentavos;
}

@Injectable()
export class FreteService {
  /**
   * Sugere o frete de um card a partir dos materiais.
   *
   * Função pura: não lê nem escreve no banco, não tem efeito colateral. É por
   * isso que o serviço é exportado pelo módulo — quem cria a coleta chama este
   * método direto para gravar `freteSugerido`, sem dar uma volta por HTTP.
   */
  sugerir(entrada: EntradaSugestaoFrete): SugestaoFreteResposta {
    const materiais = Array.isArray(entrada?.materiais) ? entrada.materiais : [];

    let pesoTotalKg = 0;
    let semPeso = 0;
    let fatorAplicado: number | null = null;
    let categoriaDoFator: string | null = null;
    const fatoresConsiderados: MemoriaFrete['fatoresConsiderados'] = [];

    for (const material of materiais) {
      const categoria = String(material?.categoria ?? 'outro');

      // Categoria fora da tabela cai no fator neutro em vez de derrubar a
      // sugestão. Pela rota HTTP o DTO já barra o valor inválido; a rede de
      // segurança é para a chamada direta, feita na criação da coleta.
      const fator = FATORES_CATEGORIA[categoria] ?? FATOR_PADRAO;

      const informado = Number(material?.quantidadeEstimadaKg);
      const temPeso = Number.isFinite(informado) && informado > 0;
      if (!temPeso) semPeso += 1;
      const pesoKg = temPeso ? informado : PARAMETROS_FRETE.pesoPadraoKg;

      pesoTotalKg += pesoKg;
      fatoresConsiderados.push({
        categoria,
        fator,
        pesoKg,
        pesoEstimado: !temPeso,
      });

      // Vale o MAIOR fator da carga, nunca a média: o caminhão que leva papel e
      // vidro junto precisa dar conta do vidro. A média diluiria a dificuldade
      // do pior material e o frete sairia abaixo do que a viagem custa.
      if (fatorAplicado === null || fator > fatorAplicado) {
        fatorAplicado = fator;
        categoriaDoFator = categoria;
      }
    }

    // Pergunta sem material nenhum é uma pergunta sem peso informado, e recebe o
    // mesmo tratamento: peso padrão e aviso. Pela rota HTTP o DTO não deixa
    // chegar aqui vazio.
    if (materiais.length === 0) {
      pesoTotalKg = PARAMETROS_FRETE.pesoPadraoKg;
      semPeso = 1;
    }

    const fator = fatorAplicado ?? FATOR_PADRAO;
    const estimouPeso = semPeso > 0;

    const tarifaBaseCentavos = paraCentavos(PARAMETROS_FRETE.tarifaBase);
    const deslocamentoCentavos =
      paraCentavos(PARAMETROS_FRETE.custoPorKm) * PARAMETROS_FRETE.raioKm;

    // O custo por quilo cabe em centavos inteiros (8 centavos). Se um dia a
    // calibração pedir fração de centavo por quilo, o parâmetro tem que virar
    // milésimos — não voltar a ser float.
    const manuseioCentavos = Math.round(
      paraCentavos(PARAMETROS_FRETE.custoPorKg) * pesoTotalKg * fator,
    );

    const brutoCentavos =
      tarifaBaseCentavos + deslocamentoCentavos + manuseioCentavos;
    const sugeridoCentavos = aplicarPisoEMultiplo(brutoCentavos);

    const pisoPegou = brutoCentavos < paraCentavos(PARAMETROS_FRETE.piso);
    const arredondamento = pisoPegou
      ? `${emReais(paraReais(brutoCentavos))} ficou abaixo do piso de ` +
        `${emReais(PARAMETROS_FRETE.piso)}; o piso foi aplicado e o resultado ` +
        `arredondado para o múltiplo de ${emReais(PARAMETROS_FRETE.multiplo)} ` +
        `mais próximo: ${emReais(paraReais(sugeridoCentavos))}.`
      : `${emReais(paraReais(brutoCentavos))} arredondado para o múltiplo de ` +
        `${emReais(PARAMETROS_FRETE.multiplo)} mais próximo: ` +
        `${emReais(paraReais(sugeridoCentavos))}.`;

    const detalhePeso = estimouPeso
      ? `${emNumero(pesoTotalKg)} kg (com peso estimado)`
      : `${emNumero(pesoTotalKg)} kg`;

    const memoria: MemoriaFrete = {
      itens: [
        {
          rotulo: 'Tarifa base',
          detalhe: 'valor fixo por acionamento, independente da carga',
          valor: paraReais(tarifaBaseCentavos),
        },
        {
          rotulo: 'Deslocamento',
          detalhe:
            `${emReais(PARAMETROS_FRETE.custoPorKm)} por km × ` +
            `${emNumero(PARAMETROS_FRETE.raioKm)} km de raio fixo ` +
            '(o card ainda não tem comprador, logo não tem destino)',
          valor: paraReais(deslocamentoCentavos),
        },
        {
          rotulo: 'Manuseio por peso',
          detalhe:
            `${emReais(PARAMETROS_FRETE.custoPorKg)} por kg × ${detalhePeso} × ` +
            `fator ${emNumero(fator)}` +
            (categoriaDoFator ? ` (maior fator da carga: ${categoriaDoFator})` : ''),
          valor: paraReais(manuseioCentavos),
        },
      ],
      pesoTotalKg,
      fatorAplicado: fator,
      categoriaDoFator,
      fatoresConsiderados,
      bruto: paraReais(brutoCentavos),
      piso: PARAMETROS_FRETE.piso,
      multiplo: PARAMETROS_FRETE.multiplo,
      arredondamento,
      // Cópia, não a constante: a resposta sai do serviço e vira JSON de rota,
      // e quem receber não pode alterar o parâmetro das próximas sugestões.
      parametros: { ...PARAMETROS_FRETE },
      origemDosParametros: ORIGEM_DOS_PARAMETROS,
      cepOrigem: entrada?.cepOrigem ?? null,
    };

    const resposta: SugestaoFreteResposta = {
      valorSugerido: paraReais(sugeridoCentavos),
      memoria,
      estimouPeso,
    };

    if (estimouPeso) {
      const quantos =
        semPeso === 1
          ? '1 material está sem peso informado'
          : `${semPeso} materiais estão sem peso informado`;
      resposta.aviso =
        `${quantos}. A sugestão assumiu ` +
        `${emNumero(PARAMETROS_FRETE.pesoPadraoKg)} kg para cada um deles, ` +
        'então este valor é uma estimativa: informe a quantidade em quilos para ' +
        'aproximá-lo da realidade.';
    }

    return resposta;
  }
}
