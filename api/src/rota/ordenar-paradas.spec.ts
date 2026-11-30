import {
  distanciaEmLinhaRetaKm,
  ordenarParadas,
  type ParadaParaOrdenar,
} from './ordenar-paradas';

// Pontos de Belo Horizonte, em linha reta: Centro → Savassi ≈ 1,5 km;
// Centro → Pampulha ≈ 9,6 km.
const CENTRO = { latitude: -19.9191, longitude: -43.9386 };
const SAVASSI = { latitude: -19.9368, longitude: -43.9330 };
const PAMPULHA = { latitude: -19.8516, longitude: -43.9711 };

const parada = (
  coletaId: number,
  tipo: 'retirada' | 'entrega',
  horaInicio: string,
  lugar: { latitude: number | null; longitude: number | null } = CENTRO,
): ParadaParaOrdenar & { nome: string } => ({
  coletaId,
  tipo,
  horaInicio,
  ...lugar,
  nome: `${tipo}-${coletaId}`,
});

const nomes = (lista: Array<{ nome: string }>) => lista.map((p) => p.nome);

describe('ordenarParadas (RF40: a rota do dia, em sequência)', () => {
  it('ordena pela hora de início da janela', () => {
    const r = ordenarParadas([
      parada(1, 'retirada', '14:00'),
      parada(2, 'retirada', '08:00'),
      parada(3, 'retirada', '10:30'),
    ]);
    expect(nomes(r)).toEqual(['retirada-2', 'retirada-3', 'retirada-1']);
    expect(r.map((p) => p.ordem)).toEqual([1, 2, 3]);
  });

  it('no mesmo horário, vem antes a parada mais perto da anterior', () => {
    const r = ordenarParadas([
      parada(9, 'retirada', '08:00', CENTRO),
      parada(1, 'retirada', '09:00', PAMPULHA),
      parada(2, 'retirada', '09:00', SAVASSI),
    ]);
    // Depois do Centro, a Savassi (perto) vem antes da Pampulha (longe),
    // mesmo com número de coleta maior.
    expect(nomes(r)).toEqual(['retirada-9', 'retirada-2', 'retirada-1']);
    expect(r[1].distanciaDaAnteriorKm).toBeCloseTo(2.1, 0);
    expect(r[0].distanciaDaAnteriorKm).toBeNull();
  });

  it('a entrega de uma coleta vem sempre depois da retirada dela, mesmo estando mais perto', () => {
    const r = ordenarParadas([
      parada(5, 'retirada', '08:00', CENTRO),
      parada(7, 'entrega', '09:00', SAVASSI),
      parada(7, 'retirada', '09:00', PAMPULHA),
    ]);
    expect(nomes(r)).toEqual(['retirada-5', 'retirada-7', 'entrega-7']);
  });

  it('entrega sem retirada na lista (o vendedor que leva) não fica presa', () => {
    const r = ordenarParadas([
      parada(4, 'entrega', '08:00', SAVASSI),
      parada(3, 'retirada', '10:00', CENTRO),
    ]);
    expect(nomes(r)).toEqual(['entrega-4', 'retirada-3']);
  });

  it('sem coordenada a parada vai depois das localizadas do mesmo horário, sem distância', () => {
    const r = ordenarParadas([
      parada(1, 'retirada', '08:00', CENTRO),
      parada(2, 'retirada', '09:00', { latitude: null, longitude: null }),
      parada(3, 'retirada', '09:00', PAMPULHA),
    ]);
    expect(nomes(r)).toEqual(['retirada-1', 'retirada-3', 'retirada-2']);
    expect(r[2].distanciaDaAnteriorKm).toBeNull();
  });

  it('empate: retirada antes de entrega, depois o número da coleta; sem hora vai para o fim', () => {
    const r = ordenarParadas([
      parada(8, 'entrega', '08:00', { latitude: null, longitude: null }),
      parada(6, 'retirada', '', CENTRO),
      parada(2, 'retirada', '08:00', { latitude: null, longitude: null }),
    ]);
    expect(nomes(r)).toEqual(['retirada-2', 'entrega-8', 'retirada-6']);
  });

  it('não muda a lista recebida e devolve vazio para vazio', () => {
    const entrada = [parada(2, 'retirada', '10:00'), parada(1, 'retirada', '08:00')];
    const copia = JSON.parse(JSON.stringify(entrada));
    ordenarParadas(entrada);
    expect(entrada).toEqual(copia);
    expect(ordenarParadas([])).toEqual([]);
  });

  it('distância em linha reta: um grau de longitude no equador ≈ 111,2 km', () => {
    expect(
      distanciaEmLinhaRetaKm({ latitude: 0, longitude: 0 }, { latitude: 0, longitude: 1 }),
    ).toBeCloseTo(111.19, 1);
    expect(distanciaEmLinhaRetaKm(CENTRO, { latitude: null, longitude: 1 })).toBeNull();
  });
});
