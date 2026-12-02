import { Prisma } from '@prisma/client';
import {
  PREFIXO_FOTO,
  lerFoto,
  resumirFotosGravadas,
  type FotoGravada,
  type ResumoDasFotos,
} from './fotos-do-anuncio';

/**
 * LER AS FOTOS SEM TRAZER AS FOTOS.
 *
 * `material.fotos` guarda até cinco imagens de 2 MB em base64. Ler a coluna
 * pelo Prisma traz o JSON INTEIRO do MySQL da HostGator até a Render, mesmo
 * quando a tela só vai mostrar uma miniatura de 30 KB — era o grosso dos 8 s
 * da lista com 50 pessoas. Aqui o próprio banco recorta o JSON
 * (`JSON_EXTRACT`, `JSON_LENGTH`, `JSON_TYPE`, todas do MySQL 5.7, o mínimo
 * que as migrações do projeto assumem) e só o pedaço pedido atravessa a rede.
 *
 * `CAST(... AS CHAR)` em tudo o que é JSON: devolve o TEXTO do JSON igual no
 * MySQL e no MariaDB, e o `JSON.parse` daqui dá o mesmo resultado nos dois —
 * sem depender de como o driver entrega uma coluna do tipo JSON.
 *
 * Quem chama (`ColetasService`) cai na leitura inteira pelo Prisma se esta
 * falhar: o banco que não tiver as funções fica lento, não quebrado.
 */

type Consultor = Pick<Prisma.TransactionClient, '$queryRaw'>;

interface LinhaDoResumo {
  id: number | bigint;
  total: number | bigint | string | null;
  texto: string | null;
  [miniatura: string]: unknown;
}

/** O valor de uma coluna `CAST(json AS CHAR)`: o JSON lido, ou o próprio texto se não for JSON. */
export function lerJsonDoBanco(valor: unknown): unknown {
  if (valor === null || valor === undefined) return null;
  if (typeof valor !== 'string') return valor;
  try {
    return JSON.parse(valor);
  } catch {
    return valor;
  }
}

/** A miniatura de uma posição, ou `null` se não há (foto antiga, sem miniatura). */
function lerMiniatura(valor: unknown): string | null {
  const lido = lerJsonDoBanco(valor);
  if (typeof lido !== 'string') return null;
  const limpo = lido.trim();
  return PREFIXO_FOTO.test(limpo) ? limpo : null;
}

/**
 * Quantas fotos cada material das coletas tem e as miniaturas das primeiras
 * `posicoes` — sem trazer foto inteira nenhuma.
 *
 * A coluna que é TEXTO JSON (as linhas antigas gravadas como `'[]'`) volta
 * inteira em `texto` e é lida aqui como sempre foi: é pequena, e as funções de
 * JSON não enxergam a lista dentro do texto.
 */
export async function lerResumosNoBanco(
  prisma: Consultor,
  coletaIds: number[],
  posicoes: number,
): Promise<Map<number, ResumoDasFotos>> {
  const resumos = new Map<number, ResumoDasFotos>();
  if (coletaIds.length === 0) return resumos;

  // Só números inteiros entram no texto da consulta: os caminhos de JSON são
  // montados aqui, e os ids vão como parâmetros.
  const quantas = Math.max(0, Math.floor(posicoes));
  const colunas = Array.from(
    { length: quantas },
    (_, k) =>
      `, CAST(JSON_EXTRACT(m.fotos, '$[${k}].miniatura') AS CHAR) AS m${k}`,
  ).join('');

  const linhas = await prisma.$queryRaw<LinhaDoResumo[]>(Prisma.sql`
    SELECT m.id AS id,
           CASE WHEN JSON_TYPE(m.fotos) = 'ARRAY' THEN JSON_LENGTH(m.fotos) ELSE 0 END AS total,
           CASE WHEN JSON_TYPE(m.fotos) = 'STRING' THEN CAST(m.fotos AS CHAR) ELSE NULL END AS texto
           ${Prisma.raw(colunas)}
      FROM material m
     WHERE m.coleta_id IN (${Prisma.join(coletaIds)})
  `);

  for (const linha of linhas) {
    const id = Number(linha.id);
    if (linha.texto !== null && linha.texto !== undefined) {
      resumos.set(id, resumirFotosGravadas(lerJsonDoBanco(linha.texto)));
      continue;
    }
    const total = Math.max(0, Number(linha.total ?? 0) || 0);
    const miniaturas: Array<string | null> = [];
    for (let k = 0; k < total; k++) {
      miniaturas.push(k < quantas ? lerMiniatura(linha[`m${k}`]) : null);
    }
    resumos.set(id, { total, miniaturas });
  }
  return resumos;
}

/** Uma foto de um material, pela posição dentro dele — só ela atravessa a rede. */
export async function lerFotoNoBanco(
  prisma: Consultor,
  materialId: number,
  posicao: number,
): Promise<FotoGravada | null> {
  if (!Number.isInteger(posicao) || posicao < 0) return null;
  const caminho = `'$[${posicao}]'`;
  const linhas = await prisma.$queryRaw<Array<{ item: unknown }>>(Prisma.sql`
    SELECT CAST(JSON_EXTRACT(m.fotos, ${Prisma.raw(caminho)}) AS CHAR) AS item
      FROM material m
     WHERE m.id = ${materialId}
  `);
  return lerFoto(lerJsonDoBanco(linhas[0]?.item));
}
