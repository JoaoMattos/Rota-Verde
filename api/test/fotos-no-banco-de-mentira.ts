/**
 * A tabela `material` de mentira, respondendo às consultas de
 * `src/coletas/fotos-no-banco.ts` como o MySQL responderia.
 *
 * Imita só o que aquelas consultas usam — `JSON_TYPE`, `JSON_LENGTH`,
 * `JSON_EXTRACT` num caminho `$[k]` ou `$[k].miniatura` e `CAST(json AS
 * CHAR)`, que devolve o TEXTO do JSON — com as regras do MySQL que importam
 * aqui: coluna nula dá NULL, caminho que não existe dá NULL, `null` gravado
 * dentro do JSON dá o texto `'null'`, e `$[0]` num valor que não é lista
 * devolve o próprio valor.
 *
 * Fica fora de `src/` para não entrar no build nem na conta de cobertura.
 */

/** Uma linha de `material`: `fotos` é o valor JSON gravado (texto = texto JSON). */
export interface MaterialNoBanco {
  id: number;
  coletaId: number;
  fotos: unknown;
}

type Consulta = { sql: string; values: unknown[] };

function tipoJson(valor: unknown): string | null {
  if (valor === null || valor === undefined) return null;
  if (Array.isArray(valor)) return 'ARRAY';
  if (typeof valor === 'string') return 'STRING';
  if (typeof valor === 'object') return 'OBJECT';
  return 'INTEGER';
}

/** `JSON_EXTRACT(fotos, '$[k]')`, ou `undefined` para NULL. */
function naPosicao(fotos: unknown, k: number): unknown {
  const tipo = tipoJson(fotos);
  if (tipo === null) return undefined;
  if (tipo === 'ARRAY') return (fotos as unknown[])[k];
  return k === 0 ? fotos : undefined;
}

/** `CAST(json AS CHAR)`: o texto do JSON, ou NULL. */
function comoTexto(valor: unknown): string | null {
  return valor === undefined ? null : JSON.stringify(valor);
}

export function bancoDeFotos(
  materiais: MaterialNoBanco[],
  opcoes: { falhar?: boolean } = {},
) {
  const consultas: string[] = [];
  let tentativas = 0;

  const $queryRaw = jest.fn(async (consulta: Consulta) => {
    tentativas += 1;
    if (opcoes.falhar) {
      throw new Error('FUNCTION rota_verde.JSON_TYPE does not exist');
    }
    consultas.push(consulta.sql);

    if (/ AS item/.test(consulta.sql)) {
      const [id] = consulta.values as number[];
      const posicao = Number(/'\$\[(\d+)\]'/.exec(consulta.sql)?.[1]);
      const m = materiais.find((x) => x.id === id);
      return m ? [{ item: comoTexto(naPosicao(m.fotos, posicao)) }] : [];
    }

    const ids = consulta.values as number[];
    const posicoes = (consulta.sql.match(/ AS m\d+/g) ?? []).length;
    return materiais
      .filter((m) => ids.includes(m.coletaId))
      .map((m) => {
        const tipo = tipoJson(m.fotos);
        const linha: Record<string, unknown> = {
          id: m.id,
          // O MySQL devolve o CASE como BIGINT: vem BigInt pelo Prisma.
          total: BigInt(tipo === 'ARRAY' ? (m.fotos as unknown[]).length : 0),
          texto: tipo === 'STRING' ? comoTexto(m.fotos) : null,
        };
        for (let k = 0; k < posicoes; k++) {
          const item = naPosicao(m.fotos, k);
          const miniatura =
            item && typeof item === 'object' && !Array.isArray(item) && 'miniatura' in item
              ? (item as { miniatura: unknown }).miniatura
              : undefined;
          linha[`m${k}`] = comoTexto(miniatura);
        }
        return linha;
      });
  });

  return {
    $queryRaw,
    consultas,
    get tentativas() {
      return tentativas;
    },
  };
}
