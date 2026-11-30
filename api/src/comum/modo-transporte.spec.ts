import {
  MODOS_TRANSPORTE,
  TIPOS_DO_MODO,
  modoExato,
  modoMaisProximo,
  modosDasJanelas,
} from './modo-transporte';

describe('modo de transporte da janela', () => {
  describe('as três combinações da regra', () => {
    it.each([
      [['terceirizada'], 'terceiro'],
      [['retirada', 'terceirizada'], 'comprador'],
      [['terceirizada', 'retirada'], 'comprador'],
      [['entrega_gerador'], 'vendedor'],
    ])('%j é o modo exato %s', (tipos, modo) => {
      expect(modoExato(tipos)).toBe(modo);
      expect(modoMaisProximo(tipos)).toBe(modo);
    });

    it('cada modo grava exatamente a sua lista', () => {
      for (const modo of MODOS_TRANSPORTE) {
        expect(modoExato([...TIPOS_DO_MODO[modo]])).toBe(modo);
      }
    });
  });

  describe('combinações antigas: só o modo mais próximo', () => {
    it.each([
      [['retirada'], 'comprador'],
      [['retirada', 'entrega_gerador', 'terceirizada'], 'comprador'],
      [['retirada', 'entrega_gerador'], 'vendedor'],
      // Empate de 1/2 entre terceiro e vendedor: vale a ordem da lista.
      [['entrega_gerador', 'terceirizada'], 'terceiro'],
    ])('%j → %s, sem ser modo exato', (tipos, modo) => {
      expect(modoExato(tipos)).toBeNull();
      expect(modoMaisProximo(tipos)).toBe(modo);
    });

    it('lista vazia, nula ou com lixo não tem modo', () => {
      expect(modoMaisProximo([])).toBeNull();
      expect(modoMaisProximo(null)).toBeNull();
      expect(modoMaisProximo(undefined)).toBeNull();
      expect(modoMaisProximo(['caminhao'])).toBeNull();
      expect(modoExato([])).toBeNull();
    });

    it('repetição na lista não muda o modo', () => {
      expect(modoExato(['terceirizada', 'terceirizada'])).toBe('terceiro');
    });
  });

  describe('os modos de um card', () => {
    const ler = (valor: unknown) => (Array.isArray(valor) ? valor : []);

    it('une as janelas, sem repetir, na ordem canônica', () => {
      expect(
        modosDasJanelas(
          [
            { tiposLogistica: ['entrega_gerador'] },
            { tiposLogistica: ['terceirizada'] },
            { tiposLogistica: ['entrega_gerador'] },
          ],
          ler,
        ),
      ).toEqual(['terceiro', 'vendedor']);
    });

    it('janela sem modalidade não entra, e entrada estranha não quebra', () => {
      expect(modosDasJanelas([{ tiposLogistica: [] }], ler)).toEqual([]);
      expect(modosDasJanelas(null, ler)).toEqual([]);
      expect(modosDasJanelas({} as any, ler)).toEqual([]);
    });
  });
});
