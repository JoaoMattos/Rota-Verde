import {
  CFOP_ALTERNATIVO,
  CFOP_INTERESTADUAL,
  CFOP_INTERNO,
  ORIGEM_MERCADORIA,
  UNIDADE_COMERCIAL_NFE,
  classificar,
  resolverOperacao,
} from './catalogo-residuos';

describe('classificar', () => {
  it('resolve as nove categorias do marketplace sem lançar', () => {
    const categorias = [
      'plastico',
      'papel',
      'papelao',
      'vidro',
      'metal',
      'oleo',
      'eletronico',
      'organico',
      'outro',
    ];

    for (const categoria of categorias) {
      const c = classificar(categoria, 'MG', 'MG');
      expect(c.ncm).toMatch(/^\d{8}$/);
      expect(c.codigoResiduoIbama).toMatch(/^\d{6}$/);
      expect(['I', 'IIA', 'IIB']).toContain(c.classeNbr);
      expect(c.unidadeComercial).toBe(UNIDADE_COMERCIAL_NFE);
      expect(c.origem).toBe(ORIGEM_MERCADORIA);
    }
  });

  it('categoria desconhecida cai em outro em vez de lançar', () => {
    // Simula um card antigo com valor fora do enum atual de MaterialCategoria.
    const c = classificar('isopor-legado', 'MG', 'MG');
    const esperado = classificar('outro', 'MG', 'MG');

    expect(c).toEqual(esperado);
  });

  describe('CFOP — interno vs. interestadual', () => {
    it('mesma UF de origem e destino usa CFOP interno 5101', () => {
      const c = classificar('metal', 'MG', 'MG');
      expect(c.cfop).toBe(CFOP_INTERNO);
      expect(c.cfop).toBe('5101');
    });

    it('UFs diferentes usam CFOP interestadual 6101', () => {
      const c = classificar('metal', 'MG', 'SP');
      expect(c.cfop).toBe(CFOP_INTERESTADUAL);
      expect(c.cfop).toBe('6101');
    });

    it('comparação de UF ignora caixa e espaços', () => {
      const c = classificar('metal', ' mg ', 'Mg');
      expect(c.cfop).toBe(CFOP_INTERNO);
    });

    it('expõe o par alternativo 5949/6949 para revisão contábil', () => {
      expect(CFOP_ALTERNATIVO.interno).toBe('5949');
      expect(CFOP_ALTERNATIVO.interestadual).toBe('6949');
    });
  });

  describe('óleo — o único resíduo perigoso e líquido do catálogo', () => {
    it('é classe I, líquido, em litro, com acondicionamento e tecnologia próprios', () => {
      const c = classificar('oleo', 'MG', 'MG');

      expect(c.classeNbr).toBe('I');
      expect(c.perigoso).toBe(true);
      expect(c.estadoFisico).toBe('liquido');
      expect(c.unidadeMtr).toBe('litro');
      expect(c.acondicionamento).toBe('Tambor');
      expect(c.tecnologia).toBe('Re-refino');
      expect(c.codigoResiduoIbama).toBe('130201');
      expect(c.ncm).toBe('27109900');
    });

    it('carrega o alerta de resíduo perigoso', () => {
      const c = classificar('oleo', 'MG', 'MG');
      expect(c.alertaPerigoso).toBeTruthy();
      expect(c.alertaPerigoso).toMatch(/classe I/);
    });

    it('registra a densidade como pendência, sem inventar valor', () => {
      const c = classificar('oleo', 'MG', 'MG');
      expect(c.pendencias.some((p) => /densidade/i.test(p))).toBe(true);
    });
  });

  describe('demais categorias — sólidas, não perigosas', () => {
    it('organico usa compostagem como tecnologia', () => {
      const c = classificar('organico', 'MG', 'MG');
      expect(c.tecnologia).toBe('Compostagem');
      expect(c.estadoFisico).toBe('solido');
      expect(c.unidadeMtr).toBe('kg');
      expect(c.perigoso).toBe(false);
      expect(c.alertaPerigoso).toBeNull();
      expect(c.pendencias).toEqual([]);
    });

    it('plastico, papel, papelao, vidro, metal, eletronico e outro usam reciclagem', () => {
      const reciclagem = [
        'plastico',
        'papel',
        'papelao',
        'vidro',
        'metal',
        'eletronico',
        'outro',
      ];
      for (const categoria of reciclagem) {
        const c = classificar(categoria, 'MG', 'MG');
        expect(c.tecnologia).toBe('Reciclagem');
        expect(c.estadoFisico).toBe('solido');
        expect(c.unidadeMtr).toBe('kg');
        expect(c.perigoso).toBe(false);
        expect(['Big bag', 'A granel']).toContain(c.acondicionamento);
      }
    });

    it('acondicionamento sólido nunca é o do líquido (erro 910 do MTR-MG)', () => {
      const solidas = ['plastico', 'papel', 'papelao', 'vidro', 'metal', 'eletronico', 'organico', 'outro'];
      for (const categoria of solidas) {
        const c = classificar(categoria, 'MG', 'MG');
        expect(c.acondicionamento).not.toBe('Tambor');
      }
      expect(classificar('oleo', 'MG', 'MG').acondicionamento).toBe('Tambor');
    });
  });

  it('códigos IBAMA batem com a Lista Brasileira de Resíduos (IN IBAMA 13/2012)', () => {
    expect(classificar('plastico', 'MG', 'MG').codigoResiduoIbama).toBe('200139');
    expect(classificar('papel', 'MG', 'MG').codigoResiduoIbama).toBe('200101');
    expect(classificar('papelao', 'MG', 'MG').codigoResiduoIbama).toBe('150101');
    expect(classificar('vidro', 'MG', 'MG').codigoResiduoIbama).toBe('200102');
    expect(classificar('metal', 'MG', 'MG').codigoResiduoIbama).toBe('170407');
    expect(classificar('eletronico', 'MG', 'MG').codigoResiduoIbama).toBe('200136');
    expect(classificar('organico', 'MG', 'MG').codigoResiduoIbama).toBe('200108');
    expect(classificar('outro', 'MG', 'MG').codigoResiduoIbama).toBe('200399');
  });
});

/**
 * Estes testes existem por causa de um documento emitido de verdade em
 * 20/09/2026, que saiu com CFOP 5101 (operação interna) e idDest 2
 * (interestadual) na mesma nota. Cada metade estava certa sozinha; havia
 * duas contas para a mesma pergunta.
 */
describe('resolverOperacao — uma conta só para "é interna?"', () => {
  it('UF vazia dos dois lados NÃO é operação interna', () => {
    const r = resolverOperacao('', '');
    expect(r.interna).toBe(false);
    expect(r.conhecida).toBe(false);
  });

  it('e o CFOP concorda com isso: interestadual', () => {
    expect(classificar('plastico', '', '').cfop).toBe(CFOP_INTERESTADUAL);
  });

  it('mesma UF conhecida é interna', () => {
    expect(resolverOperacao('MG', 'MG')).toEqual({ interna: true, conhecida: true });
    expect(classificar('plastico', 'MG', 'MG').cfop).toBe(CFOP_INTERNO);
  });

  it('UFs diferentes são interestaduais', () => {
    expect(resolverOperacao('MG', 'SP')).toEqual({ interna: false, conhecida: true });
    expect(classificar('plastico', 'MG', 'SP').cfop).toBe(CFOP_INTERESTADUAL);
  });

  it('uma UF só preenchida não basta para afirmar interna', () => {
    expect(resolverOperacao('MG', '').interna).toBe(false);
    expect(resolverOperacao('', 'MG').interna).toBe(false);
  });

  it('espaço e caixa não mudam a resposta', () => {
    expect(resolverOperacao(' mg ', 'MG').interna).toBe(true);
  });
});
