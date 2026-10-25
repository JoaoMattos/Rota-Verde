import {
  aplicarPisoEMultiplo,
  FATORES_CATEGORIA,
  FreteService,
  PARAMETROS_FRETE,
} from './frete.service';
import { CATEGORIAS_FRETE } from './dto/sugestao-frete.dto';

/**
 * Os números conferidos aqui são consequência aritmética dos parâmetros do
 * serviço, que são arbitrados e vão ser recalibrados com dado real mais adiante.
 * Quando um parâmetro mudar, estes valores mudam junto — e é para isso que o
 * teste existe: para que a mudança apareça, em vez de passar despercebida.
 *
 * Base fixa de toda conta: tarifa base R$ 25,00 + deslocamento R$ 2,50 × 15 km
 * = R$ 62,50, antes do manuseio por peso.
 */
const servico = new FreteService();

describe('sugerir — o fator de cada categoria', () => {
  // Com 1.000 kg o fator separa as categorias em valores distintos. Com os
  // 100 kg do padrão, o arredondamento de R$ 5,00 junta quase todas no mesmo
  // número e o teste não provaria nada.
  const casos: [string, number, number][] = [
    // categoria, fator esperado, valor sugerido com 1.000 kg
    ['plastico', 1.0, 145.0],
    ['papel', 1.0, 145.0],
    ['papelao', 1.0, 145.0],
    ['outro', 1.0, 145.0],
    ['organico', 1.1, 150.0],
    ['oleo', 1.15, 155.0],
    ['metal', 1.2, 160.0],
    ['eletronico', 1.2, 160.0],
    ['vidro', 1.3, 165.0],
  ];

  it.each(casos)(
    '%s aplica fator %s e sugere R$ %s para 1.000 kg',
    (categoria, fator, esperado) => {
      const r = servico.sugerir({
        materiais: [{ categoria, quantidadeEstimadaKg: 1000 }],
      });

      expect(r.memoria.fatorAplicado).toBe(fator);
      expect(r.memoria.categoriaDoFator).toBe(categoria);
      expect(r.valorSugerido).toBe(esperado);
      expect(r.estimouPeso).toBe(false);
      expect(r.aviso).toBeUndefined();
    },
  );

  it('toda categoria aceita no cadastro tem fator declarado', () => {
    // A lista do DTO e a tabela de fatores são escritas em arquivos diferentes.
    // Se uma ganhar categoria que a outra não tem, o material cairia no fator
    // neutro sem ninguém perceber.
    expect(Object.keys(FATORES_CATEGORIA).sort()).toEqual(
      [...CATEGORIAS_FRETE].sort(),
    );
  });

  it('categoria desconhecida cai no fator neutro em vez de quebrar', () => {
    // Pela rota HTTP o DTO barra; a rede de segurança é para a chamada direta
    // feita na criação da coleta.
    const r = servico.sugerir({
      materiais: [{ categoria: 'entulho', quantidadeEstimadaKg: 1000 }],
    });

    expect(r.memoria.fatorAplicado).toBe(1.0);
    expect(r.valorSugerido).toBe(145.0);
  });
});

describe('sugerir — peso ausente', () => {
  it('assume 100 kg, marca estimouPeso e avisa em português claro', () => {
    const r = servico.sugerir({ materiais: [{ categoria: 'plastico' }] });

    expect(r.memoria.pesoTotalKg).toBe(100);
    expect(r.estimouPeso).toBe(true);
    expect(r.aviso).toContain('sem peso informado');
    expect(r.aviso).toContain('100 kg');
    expect(r.aviso).toContain('estimativa');

    // 62,50 + (0,08 × 100 × 1,0) = 70,50, que arredonda para 70,00.
    expect(r.memoria.bruto).toBe(70.5);
    expect(r.valorSugerido).toBe(70.0);
  });

  it('peso informado igual ao padrão dá o mesmo valor, mas sem aviso', () => {
    const semPeso = servico.sugerir({ materiais: [{ categoria: 'plastico' }] });
    const comPeso = servico.sugerir({
      materiais: [{ categoria: 'plastico', quantidadeEstimadaKg: 100 }],
    });

    expect(comPeso.valorSugerido).toBe(semPeso.valorSugerido);
    expect(comPeso.estimouPeso).toBe(false);
    expect(comPeso.aviso).toBeUndefined();
  });

  it('basta um material sem peso para a resposta avisar', () => {
    const r = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 200 },
        { categoria: 'vidro' },
      ],
    });

    // 200 informados + 100 assumidos.
    expect(r.memoria.pesoTotalKg).toBe(300);
    expect(r.estimouPeso).toBe(true);
    expect(r.aviso).toContain('1 material está sem peso informado');

    // 62,50 + (0,08 × 300 × 1,3) = 93,70, que arredonda para 95,00.
    expect(r.memoria.bruto).toBe(93.7);
    expect(r.valorSugerido).toBe(95.0);

    // A memória diz qual material foi estimado, não só que algum foi.
    expect(r.memoria.fatoresConsiderados).toEqual([
      { categoria: 'papel', fator: 1.0, pesoKg: 200, pesoEstimado: false },
      { categoria: 'vidro', fator: 1.3, pesoKg: 100, pesoEstimado: true },
    ]);
  });

  it('peso zero, negativo ou não numérico conta como ausente', () => {
    for (const valor of [0, -5, NaN, null, undefined]) {
      const r = servico.sugerir({
        materiais: [{ categoria: 'plastico', quantidadeEstimadaKg: valor as any }],
      });

      expect(r.estimouPeso).toBe(true);
      expect(r.memoria.pesoTotalKg).toBe(100);
    }
  });
});

describe('sugerir — vários materiais', () => {
  it('soma os pesos e aplica o maior fator da carga', () => {
    const r = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 200 },
        { categoria: 'vidro', quantidadeEstimadaKg: 50 },
      ],
    });

    expect(r.memoria.pesoTotalKg).toBe(250);
    expect(r.memoria.fatorAplicado).toBe(1.3);
    expect(r.memoria.categoriaDoFator).toBe('vidro');

    // 62,50 + (0,08 × 250 × 1,3) = 88,50, que arredonda para 90,00.
    expect(r.memoria.bruto).toBe(88.5);
    expect(r.valorSugerido).toBe(90.0);
  });

  it('o maior fator cobra mais do que a média cobraria', () => {
    // A média dos fatores de papel e vidro é 1,15, que daria R$ 85,00. O frete
    // precisa pagar a viagem do pior material da carga, não a do material
    // médio: quem leva vidro junto leva o cuidado do vidro na viagem inteira.
    const misto = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 200 },
        { categoria: 'vidro', quantidadeEstimadaKg: 50 },
      ],
    });
    const comoSeFosseMedia = servico.sugerir({
      materiais: [{ categoria: 'oleo', quantidadeEstimadaKg: 250 }], // fator 1,15
    });

    expect(misto.valorSugerido).toBeGreaterThan(comoSeFosseMedia.valorSugerido);
    expect(comoSeFosseMedia.valorSugerido).toBe(85.0);
  });

  it('a ordem dos materiais não muda o resultado', () => {
    const a = servico.sugerir({
      materiais: [
        { categoria: 'vidro', quantidadeEstimadaKg: 50 },
        { categoria: 'papel', quantidadeEstimadaKg: 200 },
      ],
    });
    const b = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 200 },
        { categoria: 'vidro', quantidadeEstimadaKg: 50 },
      ],
    });

    expect(a.valorSugerido).toBe(b.valorSugerido);
    expect(a.memoria.fatorAplicado).toBe(b.memoria.fatorAplicado);
  });

  it('lista vazia recebe o mesmo tratamento de peso ausente', () => {
    // Pela rota HTTP o DTO não deixa chegar vazio; a chamada direta pode.
    const r = servico.sugerir({ materiais: [] });

    expect(r.memoria.pesoTotalKg).toBe(100);
    expect(r.estimouPeso).toBe(true);
    expect(r.valorSugerido).toBe(70.0);
  });
});

describe('sugerir — peso escrito na quantidade aproximada (bug nº 16)', () => {
  it('o caso relatado: papelão sem peso e "1kg" na quantidade usa 1 kg, sem aviso', () => {
    // Antes: 100 kg assumidos, R$ 70,00 e o aviso de peso faltando.
    const r = servico.sugerir({
      materiais: [{ categoria: 'papelao' }],
      quantidadeEstimada: '1kg',
    });

    expect(r.memoria.pesoTotalKg).toBe(1);
    expect(r.memoria.pesoDaQuantidadeKg).toBe(1);
    expect(r.estimouPeso).toBe(false);
    expect(r.aviso).toBeUndefined();
    expect(r.memoria.fatoresConsiderados).toEqual([
      { categoria: 'papelao', fator: 1.0, pesoKg: 1, pesoEstimado: false },
    ]);

    // 62,50 + (0,08 × 1 × 1,0) = 62,58, que arredonda para 65,00.
    expect(r.memoria.bruto).toBe(62.58);
    expect(r.valorSugerido).toBe(65.0);
    expect(r.memoria.itens[2].detalhe).toContain('1 kg (da quantidade aproximada)');
  });

  it('o peso por material vale mais que a quantidade aproximada', () => {
    const r = servico.sugerir({
      materiais: [{ categoria: 'papel', quantidadeEstimadaKg: 200 }],
      quantidadeEstimada: '1 tonelada',
    });

    expect(r.memoria.pesoTotalKg).toBe(200);
    // Lido e devolvido, mas fora da conta: ninguém ficou sem peso.
    expect(r.memoria.pesoDaQuantidadeKg).toBe(1000);
    expect(r.memoria.itens[2].detalhe).not.toContain('quantidade aproximada');
    expect(r.valorSugerido).toBe(80.0);
  });

  it('quem ficou sem peso divide o que sobra do total da quantidade', () => {
    const r = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 10 },
        { categoria: 'vidro' },
      ],
      quantidadeEstimada: 'Aprox. 30 kg',
    });

    expect(r.memoria.pesoTotalKg).toBe(30);
    expect(r.estimouPeso).toBe(false);
    expect(r.memoria.fatoresConsiderados).toEqual([
      { categoria: 'papel', fator: 1.0, pesoKg: 10, pesoEstimado: false },
      { categoria: 'vidro', fator: 1.3, pesoKg: 20, pesoEstimado: false },
    ]);
    // 62,50 + (0,08 × 30 × 1,3) = 65,62, que arredonda para 65,00.
    expect(r.memoria.bruto).toBe(65.62);
    expect(r.valorSugerido).toBe(65.0);
  });

  it('dois sem peso dividem o total por igual', () => {
    const r = servico.sugerir({
      materiais: [{ categoria: 'papel' }, { categoria: 'vidro' }],
      quantidadeEstimada: '1,5 t',
    });

    expect(r.memoria.pesoTotalKg).toBe(1500);
    expect(r.memoria.fatoresConsiderados.map((f) => f.pesoKg)).toEqual([750, 750]);
    // 62,50 + (0,08 × 1.500 × 1,3) = 218,50, que arredonda para 220,00.
    expect(r.valorSugerido).toBe(220.0);
  });

  it('quantidade menor que a soma informada não encolhe o que foi informado', () => {
    const r = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 50 },
        { categoria: 'vidro' },
      ],
      quantidadeEstimada: '10 kg',
    });

    expect(r.memoria.pesoTotalKg).toBe(50);
    expect(r.estimouPeso).toBe(false);
    expect(r.memoria.fatoresConsiderados[1].pesoKg).toBe(0);
  });

  it('quantidade sem peso mantém os 100 kg e o aviso diz por que o texto não serviu', () => {
    const r = servico.sugerir({
      materiais: [{ categoria: 'papelao' }],
      quantidadeEstimada: '2 sacolas',
    });

    expect(r.memoria.pesoTotalKg).toBe(100);
    expect(r.memoria.pesoDaQuantidadeKg).toBeNull();
    expect(r.estimouPeso).toBe(true);
    expect(r.aviso).toContain('1 material está sem peso informado');
    expect(r.aviso).toContain('(“2 sacolas”) não traz o peso');
    expect(r.aviso).toContain('100 kg para ele');
    expect(r.aviso).toContain('escreva a quantidade em quilos');
    expect(r.valorSugerido).toBe(70.0);
  });

  it('o aviso corta quantidade longa', () => {
    const longa = 'material separado em várias caixas grandes no galpão dos fundos';
    const r = servico.sugerir({
      materiais: [{ categoria: 'papel' }],
      quantidadeEstimada: longa,
    });

    expect(r.aviso).toContain(`“${longa.slice(0, 40)}…”`);
    expect(r.aviso).not.toContain(longa);
  });

  it('sem quantidade, o aviso fala de cada material sem peso', () => {
    const r = servico.sugerir({
      materiais: [{ categoria: 'papel' }, { categoria: 'vidro' }],
    });

    expect(r.aviso).toContain('2 materiais estão sem peso informado');
    expect(r.aviso).toContain('100 kg para cada um deles');
    expect(r.aviso).not.toContain('quantidade aproximada (');
  });

  it('lista vazia com quantidade usa a quantidade', () => {
    const r = servico.sugerir({ materiais: [], quantidadeEstimada: '20 kg' });

    expect(r.memoria.pesoTotalKg).toBe(20);
    expect(r.estimouPeso).toBe(false);
  });
});

describe('aplicarPisoEMultiplo — piso e arredondamento', () => {
  it('arredonda para o múltiplo de R$ 5,00 mais próximo, para baixo e para cima', () => {
    expect(aplicarPisoEMultiplo(7050)).toBe(7000); // 70,50 -> 70,00
    expect(aplicarPisoEMultiplo(7300)).toBe(7500); // 73,00 -> 75,00
    expect(aplicarPisoEMultiplo(8850)).toBe(9000); // 88,50 -> 90,00
  });

  it('no empate, sobe', () => {
    // 142,50 está exatamente entre 140,00 e 145,00. Subir favorece quem faz a
    // viagem, que é quem assume o custo se a conta estiver curta.
    expect(aplicarPisoEMultiplo(14250)).toBe(14500);
  });

  it('nunca devolve valor fora do múltiplo', () => {
    for (let centavos = 0; centavos <= 30000; centavos += 37) {
      expect(aplicarPisoEMultiplo(centavos) % 500).toBe(0);
    }
  });

  it('bruto abaixo do piso sobe para o piso', () => {
    expect(aplicarPisoEMultiplo(0)).toBe(3000);
    expect(aplicarPisoEMultiplo(1200)).toBe(3000);
    expect(aplicarPisoEMultiplo(2999)).toBe(3000);
    expect(aplicarPisoEMultiplo(3000)).toBe(3000);
  });

  it('o arredondamento nunca fura o piso', () => {
    // Só vale porque o piso é múltiplo do arredondamento. Se a calibração
    // futura escolher um piso que não seja, este teste cai — e tem que cair.
    for (let centavos = 0; centavos <= 4000; centavos += 13) {
      expect(aplicarPisoEMultiplo(centavos)).toBeGreaterThanOrEqual(3000);
    }
  });

  it('com os parâmetros de hoje o piso nunca chega a pegar na rota', () => {
    // Tarifa base + deslocamento já dão R$ 62,50 antes de qualquer peso. O piso
    // segue no cálculo porque é parâmetro que sobrevive à recalibração.
    const menorBrutoPossivel =
      PARAMETROS_FRETE.tarifaBase +
      PARAMETROS_FRETE.custoPorKm * PARAMETROS_FRETE.raioKm;

    expect(menorBrutoPossivel).toBe(62.5);
    expect(menorBrutoPossivel).toBeGreaterThan(PARAMETROS_FRETE.piso);
  });
});

describe('sugerir — a memória de cálculo', () => {
  const r = servico.sugerir({
    materiais: [
      { categoria: 'papel', quantidadeEstimadaKg: 200 },
      { categoria: 'vidro', quantidadeEstimadaKg: 50 },
    ],
    cepOrigem: '30140-071',
  });

  it('sai item por item, e os itens somam o bruto', () => {
    expect(r.memoria.itens).toHaveLength(3);
    expect(r.memoria.itens.map((i) => i.rotulo)).toEqual([
      'Tarifa base',
      'Deslocamento',
      'Manuseio por peso',
    ]);
    expect(r.memoria.itens.map((i) => i.valor)).toEqual([25.0, 37.5, 26.0]);

    const soma = r.memoria.itens.reduce((t, i) => t + i.valor, 0);
    expect(Math.round(soma * 100)).toBe(Math.round(r.memoria.bruto * 100));
  });

  it('cada item diz de onde saiu o número', () => {
    expect(r.memoria.itens[1].detalhe).toContain('R$ 2,50');
    expect(r.memoria.itens[1].detalhe).toContain('15 km');
    expect(r.memoria.itens[1].detalhe).toContain('raio fixo');
    expect(r.memoria.itens[2].detalhe).toContain('R$ 0,08');
    expect(r.memoria.itens[2].detalhe).toContain('250 kg');
    expect(r.memoria.itens[2].detalhe).toContain('fator 1,3');
    expect(r.memoria.itens[2].detalhe).toContain('vidro');
  });

  it('explica o arredondamento em texto', () => {
    expect(r.memoria.arredondamento).toContain('R$ 88,50');
    expect(r.memoria.arredondamento).toContain('R$ 90,00');
    expect(r.memoria.piso).toBe(30.0);
    expect(r.memoria.multiplo).toBe(5.0);
  });

  it('devolve os parâmetros e diz que eles são arbitrados, não medidos', () => {
    expect(r.memoria.parametros).toEqual(PARAMETROS_FRETE);
    expect(r.memoria.origemDosParametros).toContain('arbitrado');
    expect(r.memoria.origemDosParametros).toContain('calibra');
  });

  it('devolve o CEP informado sem usá-lo na conta', () => {
    const semCep = servico.sugerir({
      materiais: [
        { categoria: 'papel', quantidadeEstimadaKg: 200 },
        { categoria: 'vidro', quantidadeEstimadaKg: 50 },
      ],
    });

    expect(r.memoria.cepOrigem).toBe('30140-071');
    expect(semCep.memoria.cepOrigem).toBeNull();
    expect(semCep.valorSugerido).toBe(r.valorSugerido);
  });
});

describe('sugerir — é função pura', () => {
  it('não altera a entrada e repete o mesmo resultado', () => {
    const entrada = {
      materiais: [
        { categoria: 'vidro', quantidadeEstimadaKg: 50 },
        { categoria: 'papel' },
      ],
      cepOrigem: '30140-071',
      quantidadeEstimada: 'Aprox. 80 kg',
    };
    const copia = JSON.parse(JSON.stringify(entrada));

    const primeira = servico.sugerir(entrada);
    const segunda = servico.sugerir(entrada);

    expect(entrada).toEqual(copia);
    expect(primeira).toEqual(segunda);
  });
});
