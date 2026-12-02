import { lerFotoNoBanco, lerJsonDoBanco, lerResumosNoBanco } from './fotos-no-banco';

/**
 * As consultas que recortam o JSON das fotos no próprio banco. O que vale
 * aqui é o FORMATO da consulta (os ids vão como parâmetro, só a posição pedida
 * é extraída) e a leitura do que o MySQL devolve; o comportamento de ponta a
 * ponta está em coletas-fotos.spec.ts, sobre um banco que imita o MySQL.
 */
describe('fotos-no-banco', () => {
  const MINI = 'data:image/jpeg;base64,/9j/AAAA';
  const FOTO = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';

  it('lê o texto do JSON que o CAST devolve, e texto que não é JSON fica como veio', () => {
    expect(lerJsonDoBanco('"abc"')).toBe('abc');
    expect(lerJsonDoBanco('null')).toBeNull();
    expect(lerJsonDoBanco('{"foto":"x"}')).toEqual({ foto: 'x' });
    expect(lerJsonDoBanco('data:image/png;base64,AAAA')).toBe('data:image/png;base64,AAAA');
    expect(lerJsonDoBanco(null)).toBeNull();
    expect(lerJsonDoBanco(undefined)).toBeNull();
    expect(lerJsonDoBanco({ ja: 'lido' })).toEqual({ ja: 'lido' });
  });

  it('os ids vão como parâmetros e só as posições pedidas são extraídas', async () => {
    const $queryRaw = jest.fn(async () => []);

    await lerResumosNoBanco({ $queryRaw } as any, [3, 4], 2);

    const consulta: any = ($queryRaw.mock.calls[0] as any[])[0];
    expect(consulta.values).toEqual([3, 4]);
    expect(consulta.sql).toContain("JSON_EXTRACT(m.fotos, '$[0].miniatura')");
    expect(consulta.sql).toContain("JSON_EXTRACT(m.fotos, '$[1].miniatura')");
    expect(consulta.sql).not.toContain('$[2]');
    expect(consulta.sql).toMatch(/WHERE m\.coleta_id IN \(\?,\s*\?\)/);
  });

  it('sem coleta nenhuma, nem consulta', async () => {
    const $queryRaw = jest.fn();
    expect((await lerResumosNoBanco({ $queryRaw } as any, [], 1)).size).toBe(0);
    expect($queryRaw).not.toHaveBeenCalled();
  });

  it('monta o resumo do que o MySQL devolve: total em BIGINT, miniatura em texto JSON', async () => {
    const $queryRaw = jest.fn(async () => [
      { id: 1, total: BigInt(3), texto: null, m0: JSON.stringify(MINI), m1: 'null' },
      { id: 2, total: '0', texto: null, m0: null, m1: null },
      // Miniatura que não é imagem não vira miniatura.
      { id: 3, total: 1, texto: null, m0: '"https://x/y.jpg"', m1: null },
      // A coluna gravada como TEXTO JSON (as linhas antigas): lida inteira.
      { id: 4, total: 0, texto: JSON.stringify(JSON.stringify([FOTO])), m0: null, m1: null },
    ]);

    const resumos = await lerResumosNoBanco({ $queryRaw } as any, [9], 2);

    expect(resumos.get(1)).toEqual({ total: 3, miniaturas: [MINI, null, null] });
    expect(resumos.get(2)).toEqual({ total: 0, miniaturas: [] });
    expect(resumos.get(3)).toEqual({ total: 1, miniaturas: [null] });
    expect(resumos.get(4)).toEqual({
      total: 1,
      miniaturas: [null],
      fotos: [{ foto: FOTO, miniatura: null }],
    });
  });

  it('extrai só a posição pedida de um material', async () => {
    const $queryRaw = jest.fn(async () => [
      { item: JSON.stringify({ foto: FOTO, miniatura: MINI }) },
    ]);

    const foto = await lerFotoNoBanco({ $queryRaw } as any, 11, 2);

    expect(foto).toEqual({ foto: FOTO, miniatura: MINI });
    const consulta: any = ($queryRaw.mock.calls[0] as any[])[0];
    expect(consulta.sql).toContain("JSON_EXTRACT(m.fotos, '$[2]')");
    expect(consulta.values).toEqual([11]);
  });

  it('posição inválida nem consulta, e posição vazia dá nulo', async () => {
    const $queryRaw = jest.fn(async () => [{ item: null }]);
    expect(await lerFotoNoBanco({ $queryRaw } as any, 11, -1)).toBeNull();
    expect(await lerFotoNoBanco({ $queryRaw } as any, 11, 1.5)).toBeNull();
    expect($queryRaw).not.toHaveBeenCalled();
    expect(await lerFotoNoBanco({ $queryRaw } as any, 11, 4)).toBeNull();
  });
});
