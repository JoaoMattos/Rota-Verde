import { BadRequestException } from '@nestjs/common';
import { ColetaStatus } from '@prisma/client';

/** O maior pedaço da lista numa página: o que o app pede para o mapa. */
export const TAMANHO_MAXIMO_DA_PAGINA = 100;

/** O tamanho da página quando o pedido não diz. */
export const TAMANHO_PADRAO_DA_PAGINA = 20;

export interface FiltrosDaLista {
  status?: ColetaStatus;
  gerador_id?: number;
  page: number;
  limit: number;
}

/** Inteiro positivo lido da query, ou `undefined`. */
function inteiroPositivo(valor: unknown): number | undefined {
  if (typeof valor !== 'string' || valor.trim() === '') return undefined;
  const n = Number.parseInt(valor, 10);
  return Number.isFinite(n) && n > 0 ? n : undefined;
}

/**
 * A query de `GET /coletas` lida uma vez só, do mesmo jeito para a consulta e
 * para a chave do cache — dois pedidos que dizem a mesma coisa (`?page=01` e
 * `?page=1`) caem na mesma resposta guardada.
 *
 * O tamanho da página ganhou teto: a rota é pública, e `?limit=100000` fazia
 * uma pessoa sem login pedir a tabela inteira de uma vez. Ninguém pede mais de
 * cem (o mapa do app). Número que não é número volta ao padrão, em vez de
 * derrubar a consulta com erro 500 (`skip: NaN`), e status que não existe é
 * recusado com o motivo, em vez do mesmo 500.
 */
export function lerFiltrosDaLista(query: {
  status?: unknown;
  gerador_id?: unknown;
  page?: unknown;
  limit?: unknown;
}): FiltrosDaLista {
  let status: ColetaStatus | undefined;
  if (typeof query.status === 'string' && query.status.trim() !== '') {
    const pedido = query.status.trim();
    const conhecidos = Object.values(ColetaStatus) as string[];
    if (!conhecidos.includes(pedido)) {
      throw new BadRequestException(
        `status deve ser um de: ${conhecidos.join(', ')}`,
      );
    }
    status = pedido as ColetaStatus;
  }

  return {
    status,
    gerador_id: inteiroPositivo(query.gerador_id),
    page: inteiroPositivo(query.page) ?? 1,
    limit: Math.min(
      inteiroPositivo(query.limit) ?? TAMANHO_PADRAO_DA_PAGINA,
      TAMANHO_MAXIMO_DA_PAGINA,
    ),
  };
}

/** A chave do cache: só o que muda a resposta, sempre na mesma ordem. */
export function chaveDaLista(filtros: FiltrosDaLista): string {
  return JSON.stringify([
    filtros.status ?? null,
    filtros.gerador_id ?? null,
    filtros.page,
    filtros.limit,
  ]);
}
