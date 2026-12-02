import { BadRequestException } from '@nestjs/common';
import {
  TAMANHO_MAXIMO_DA_PAGINA,
  chaveDaLista,
  lerFiltrosDaLista,
} from './filtros-da-lista';

describe('lerFiltrosDaLista — a query de GET /coletas', () => {
  it('sem nada, a primeira página de vinte', () => {
    expect(lerFiltrosDaLista({})).toEqual({
      status: undefined,
      gerador_id: undefined,
      page: 1,
      limit: 20,
    });
  });

  it('lê status, vendedor, página e tamanho', () => {
    expect(
      lerFiltrosDaLista({ status: 'disponivel', gerador_id: '7', page: '2', limit: '50' }),
    ).toEqual({ status: 'disponivel', gerador_id: 7, page: 2, limit: 50 });
  });

  it('o tamanho da página tem teto: a rota é pública', () => {
    expect(lerFiltrosDaLista({ limit: '100000' }).limit).toBe(TAMANHO_MAXIMO_DA_PAGINA);
    expect(lerFiltrosDaLista({ limit: '100' }).limit).toBe(100);
  });

  it('número que não é número volta ao padrão em vez de derrubar a consulta', () => {
    expect(lerFiltrosDaLista({ page: 'abc', limit: '-3', gerador_id: 'x' })).toEqual({
      status: undefined,
      gerador_id: undefined,
      page: 1,
      limit: 20,
    });
    expect(lerFiltrosDaLista({ page: '0' }).page).toBe(1);
  });

  it('status que não existe é recusado com os que existem', () => {
    expect(() => lerFiltrosDaLista({ status: 'vendida' })).toThrow(BadRequestException);
    expect(() => lerFiltrosDaLista({ status: 'vendida' })).toThrow(/disponivel/);
  });

  it('status em branco é o mesmo que nenhum', () => {
    expect(lerFiltrosDaLista({ status: '  ' }).status).toBeUndefined();
  });
});

describe('chaveDaLista', () => {
  it('pedidos que dizem a mesma coisa têm a mesma chave', () => {
    expect(chaveDaLista(lerFiltrosDaLista({ page: '01', limit: '20' }))).toBe(
      chaveDaLista(lerFiltrosDaLista({})),
    );
  });

  it('cada filtro muda a chave', () => {
    const base = chaveDaLista(lerFiltrosDaLista({}));
    for (const q of [
      { status: 'disponivel' },
      { gerador_id: '3' },
      { page: '2' },
      { limit: '100' },
    ]) {
      expect(chaveDaLista(lerFiltrosDaLista(q))).not.toBe(base);
    }
  });
});
