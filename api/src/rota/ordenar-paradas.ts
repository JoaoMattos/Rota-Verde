/**
 * A ordem das paradas de "A Minha Rota" (RF32: "Disponibilizar a rota do dia
 * com as paradas ordenadas").
 *
 * NÃO é otimização de rota, e o nome não promete isso. É uma regra simples,
 * que qualquer pessoa confere olhando a tela:
 *
 *   1. pela hora de início da janela combinada (quem marcou mais cedo vem
 *      antes);
 *   2. dentro do mesmo horário, a parada mais perto da anterior, em linha
 *      reta (fórmula de haversine);
 *   3. a entrega de uma coleta vem sempre DEPOIS da retirada da mesma coleta —
 *      não se entrega o que ainda não foi buscado;
 *   4. empate (ou parada sem coordenada): retirada antes de entrega, depois o
 *      número da coleta, para a ordem não mudar de uma consulta para outra.
 *
 * Função pura, sem banco e sem relógio, para ser testada sozinha.
 */

export type TipoDeParada = 'retirada' | 'entrega';

export interface ParadaParaOrdenar {
  coletaId: number;
  tipo: TipoDeParada;
  /** "HH:MM". Vazio quando a janela não é conhecida: vai para o fim. */
  horaInicio: string;
  latitude: number | null;
  longitude: number | null;
}

export type ParadaOrdenada<T> = T & {
  ordem: number;
  distanciaDaAnteriorKm: number | null;
};

const RAIO_DA_TERRA_KM = 6371;

function coordenada(p: { latitude: number | null; longitude: number | null }) {
  const lat = p.latitude;
  const lng = p.longitude;
  if (typeof lat !== 'number' || typeof lng !== 'number') return null;
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  return { lat, lng };
}

/** Distância em linha reta, em km, ou `null` quando falta coordenada. */
export function distanciaEmLinhaRetaKm(
  a: { latitude: number | null; longitude: number | null },
  b: { latitude: number | null; longitude: number | null },
): number | null {
  const de = coordenada(a);
  const para = coordenada(b);
  if (!de || !para) return null;

  const rad = (g: number) => (g * Math.PI) / 180;
  const dLat = rad(para.lat - de.lat);
  const dLng = rad(para.lng - de.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(de.lat)) * Math.cos(rad(para.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * RAIO_DA_TERRA_KM * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** Uma casa decimal: é o que a tela mostra, e evita "3,4999999 km". */
function arredondar(km: number | null): number | null {
  return km === null ? null : Math.round(km * 10) / 10;
}

export function ordenarParadas<T extends ParadaParaOrdenar>(
  paradas: readonly T[],
): ParadaOrdenada<T>[] {
  // Hora vazia vai para o fim; "HH:MM" com zero à esquerda ordena como texto.
  const chaveDaHora = (p: T) => p.horaInicio || '99:99';
  const horas = [...new Set(paradas.map(chaveDaHora))].sort();

  // Só prende a entrega quando a retirada da mesma coleta está na lista. A
  // entrega do vendedor que leva com transporte próprio não tem retirada aqui.
  const comRetirada = new Set(
    paradas.filter((p) => p.tipo === 'retirada').map((p) => p.coletaId),
  );
  const retiradasFeitas = new Set<number>();

  const resultado: ParadaOrdenada<T>[] = [];
  let anterior: T | null = null;

  for (const hora of horas) {
    const restantes = paradas.filter((p) => chaveDaHora(p) === hora);

    while (restantes.length > 0) {
      const liberadas = restantes.filter(
        (p) =>
          p.tipo !== 'entrega' ||
          !comRetirada.has(p.coletaId) ||
          retiradasFeitas.has(p.coletaId),
      );
      // Rede de segurança: se a retirada estiver em outro horário (dado
      // inconsistente), a entrega não pode ficar presa para sempre.
      const candidatas = liberadas.length > 0 ? liberadas : restantes;

      const distancia = (p: T) =>
        anterior ? distanciaEmLinhaRetaKm(anterior, p) : null;

      candidatas.sort((a, b) => {
        const da = distancia(a);
        const db = distancia(b);
        if (da !== null && db !== null && da !== db) return da - db;
        if (da !== null && db === null) return -1;
        if (da === null && db !== null) return 1;
        if (a.tipo !== b.tipo) return a.tipo === 'retirada' ? -1 : 1;
        return a.coletaId - b.coletaId;
      });

      const escolhida = candidatas[0];
      restantes.splice(restantes.indexOf(escolhida), 1);
      if (escolhida.tipo === 'retirada') retiradasFeitas.add(escolhida.coletaId);

      resultado.push({
        ...escolhida,
        ordem: resultado.length + 1,
        distanciaDaAnteriorKm: arredondar(distancia(escolhida)),
      });
      anterior = escolhida;
    }
  }

  return resultado;
}
