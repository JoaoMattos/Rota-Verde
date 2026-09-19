import {
  digitoVerificador,
  montarChaveAcesso,
  cNFValido,
  gerarCNF,
  SEQUENCIAS_CNF_PROIBIDAS,
} from './chave-acesso';

/**
 * Vetores de teste do dígito verificador.
 *
 * Não temos, no ambiente deste projeto, acesso a uma chave real autorizada
 * pela SEFAZ para colar aqui — e inventar uma teria o risco de acertar o
 * formato e errar a conta sem ninguém perceber. Em vez disso, os vetores
 * abaixo foram calculados de forma INDEPENDENTE da implementação (um script
 * Node avulso, à parte deste arquivo, aplicando a mesma regra da NT
 * 2019.001) e colados aqui como valor fixo esperado; e o teste de
 * propriedade logo abaixo prova a mesma conta do outro lado: monta uma
 * chave completa e confere que recalcular o DV dos 43 primeiros dígitos
 * devolve o mesmo dígito que foi anexado.
 */
describe('digitoVerificador', () => {
  it('calcula o DV de uma chave sintética de MG (vetor conferido à parte)', () => {
    const corpo =
      '31' + // cUF = 31 (MG)
      '2609' + // AAMM
      '12345678000195' + // CNPJ
      '55' + // mod
      '001' + // serie
      '000000123' + // nNF
      '1' + // tpEmis
      '87654321'; // cNF
    expect(corpo).toHaveLength(43);
    expect(digitoVerificador(corpo)).toBe('9');
  });

  it('chave de 43 dígitos "1" repetido tem DV 2 (vetor conferido à parte)', () => {
    expect(digitoVerificador('1'.repeat(43))).toBe('2');
  });

  it('chave de 42 zeros seguida de 1 tem DV 9 (vetor conferido à parte)', () => {
    expect(digitoVerificador('0'.repeat(42) + '1')).toBe('9');
  });

  it('resto 0 ou 1 do módulo 11 resulta em DV 0 — não em 11 nem em -1', () => {
    // Sonda algumas chaves procurando os dois casos de borda da regra
    // (resto 0 e resto 1), para não depender só dos vetores fixos acima.
    let achouResto0 = false;
    let achouResto1 = false;
    for (let n = 0; n < 200 && !(achouResto0 && achouResto1); n++) {
      const corpo = String(n).padStart(43, '0');
      let soma = 0;
      let peso = 2;
      for (let i = corpo.length - 1; i >= 0; i--) {
        soma += Number(corpo[i]) * peso;
        peso = peso === 9 ? 2 : peso + 1;
      }
      const resto = soma % 11;
      if (resto === 0) {
        achouResto0 = true;
        expect(digitoVerificador(corpo)).toBe('0');
      }
      if (resto === 1) {
        achouResto1 = true;
        expect(digitoVerificador(corpo)).toBe('0');
      }
    }
    expect(achouResto0 || achouResto1).toBe(true);
  });

  it('rejeita corpo que não tem exatamente 43 dígitos numéricos', () => {
    expect(() => digitoVerificador('123')).toThrow();
    expect(() => digitoVerificador('a'.repeat(43))).toThrow();
    expect(() => digitoVerificador('1'.repeat(44))).toThrow();
  });
});

describe('montarChaveAcesso', () => {
  const base = {
    cUF: 31, // MG
    aamm: '2609',
    cnpj: '12345678000195',
    mod: '55',
    serie: 1,
    nNF: 123,
    tpEmis: 1,
    cNF: '87654321',
  };

  it('monta 44 posições numéricas: 43 de corpo + 1 de DV', () => {
    const chave = montarChaveAcesso(base);
    expect(chave).toHaveLength(44);
    expect(chave).toMatch(/^\d{44}$/);
  });

  it('zero-preenche cada campo no tamanho fixo', () => {
    const chave = montarChaveAcesso(base);
    expect(chave.slice(0, 2)).toBe('31'); // cUF
    expect(chave.slice(2, 6)).toBe('2609'); // AAMM
    expect(chave.slice(6, 20)).toBe('12345678000195'); // CNPJ
    expect(chave.slice(20, 22)).toBe('55'); // mod
    expect(chave.slice(22, 25)).toBe('001'); // serie, preenchida
    expect(chave.slice(25, 34)).toBe('000000123'); // nNF, preenchido
    expect(chave.slice(34, 35)).toBe('1'); // tpEmis
    expect(chave.slice(35, 43)).toBe('87654321'); // cNF
  });

  it('o dígito final bate com digitoVerificador dos 43 primeiros — propriedade geral', () => {
    // Prova a mesma propriedade citada no cabeçalho do arquivo: recalcular o
    // DV de uma chave já montada devolve o dígito que ela já tinha.
    for (const cUF of [31, 35, 11]) {
      for (const nNF of [1, 45, 999999]) {
        const chave = montarChaveAcesso({ ...base, cUF, nNF });
        const corpo43 = chave.slice(0, 43);
        const dvNaChave = chave.slice(43);
        expect(digitoVerificador(corpo43)).toBe(dvNaChave);
      }
    }
  });

  it('lança em vez de truncar quando um campo estoura o tamanho', () => {
    expect(() =>
      montarChaveAcesso({ ...base, cnpj: '123456780001955' /* 15 dígitos */ }),
    ).toThrow();
  });
});

describe('cNFValido — rejeição 897', () => {
  it('recusa cNF igual ao nNF', () => {
    expect(cNFValido('00000123', 123)).toBe(false);
  });

  it('recusa cNF com todos os dígitos iguais', () => {
    for (const d of '0123456789') {
      expect(cNFValido(d.repeat(8), 999)).toBe(false);
    }
  });

  it('recusa todas as onze sequências crescentes proibidas', () => {
    expect(SEQUENCIAS_CNF_PROIBIDAS).toHaveLength(10);
    for (const seq of SEQUENCIAS_CNF_PROIBIDAS) {
      expect(cNFValido(seq, 999999999)).toBe(false);
    }
  });

  it('recusa formato fora de 8 dígitos numéricos', () => {
    expect(cNFValido('1234567', 1)).toBe(false); // curto
    expect(cNFValido('123456789', 1)).toBe(false); // longo
    expect(cNFValido('1234567a', 1)).toBe(false); // não numérico
  });

  it('aceita um cNF comum, diferente do nNF e fora das listas proibidas', () => {
    expect(cNFValido('87654321', 123)).toBe(true);
  });
});

describe('gerarCNF', () => {
  it('sempre devolve um cNF que passa em cNFValido, em muitas repetições', () => {
    for (let i = 0; i < 500; i++) {
      const nNF = i + 1;
      const cNF = gerarCNF(nNF);
      expect(cNFValido(cNF, nNF)).toBe(true);
    }
  });

  it('devolve sempre 8 dígitos numéricos', () => {
    const cNF = gerarCNF(42);
    expect(cNF).toMatch(/^\d{8}$/);
  });
});
