import { GeocodingService } from './geocoding.service';

const resposta = (corpo: any, ok = true, status = 200) =>
  ({ ok, status, json: async () => corpo }) as any;

describe('GeocodingService', () => {
  let service: GeocodingService;
  let fetchMock: jest.Mock;

  beforeEach(() => {
    process.env.GEOCODING_INTERVALO_MS = '0';
    service = new GeocodingService();
    fetchMock = jest.fn();
    global.fetch = fetchMock as any;
    jest.spyOn(service['logger'], 'warn').mockImplementation(() => undefined);
  });

  afterEach(() => {
    delete process.env.GEOCODING_INTERVALO_MS;
  });

  it('converte endereço em coordenadas', async () => {
    fetchMock.mockResolvedValue(resposta([{ lat: '-19.9227', lon: '-43.9451' }]));

    const c = await service.geocodificar({
      endereco: 'Avenida Afonso Pena',
      numero: '1000',
      cep: '30130-002',
    });

    expect(c).toEqual({ latitude: -19.9227, longitude: -43.9451 });
  });

  it('envia User-Agent, exigido pela política de uso do Nominatim', async () => {
    fetchMock.mockResolvedValue(resposta([{ lat: '-1', lon: '-2' }]));
    await service.geocodificar({ endereco: 'Rua X' });

    const [, opcoes] = fetchMock.mock.calls[0];
    expect(opcoes.headers['User-Agent']).toBeTruthy();
  });

  it('restringe a busca ao Brasil', async () => {
    fetchMock.mockResolvedValue(resposta([{ lat: '-1', lon: '-2' }]));
    await service.geocodificar({ endereco: 'Rua X' });

    expect(fetchMock.mock.calls[0][0]).toContain('countrycodes=br');
  });

  it('não consulta quando não há logradouro nem CEP', async () => {
    const c = await service.geocodificar({ cidade: 'Belo Horizonte' });
    expect(c).toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('reaproveita o resultado do cache para o mesmo endereço', async () => {
    fetchMock.mockResolvedValue(resposta([{ lat: '-1', lon: '-2' }]));

    await service.geocodificar({ endereco: 'Rua Y', numero: '10' });
    await service.geocodificar({ endereco: 'Rua Y', numero: '10' });

    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('devolve nulo quando o endereço não é encontrado', async () => {
    fetchMock.mockResolvedValue(resposta([]));
    expect(await service.geocodificar({ endereco: 'Rua Inexistente' })).toBeNull();
  });

  it('devolve nulo quando o serviço responde com erro', async () => {
    fetchMock.mockResolvedValue(resposta(null, false, 503));
    expect(await service.geocodificar({ endereco: 'Rua Z' })).toBeNull();
  });

  it('devolve nulo quando a rede falha, sem lançar', async () => {
    fetchMock.mockRejectedValue(new Error('rede indisponível'));
    await expect(service.geocodificar({ endereco: 'Rua W' })).resolves.toBeNull();
  });

  it('descarta coordenada não numérica', async () => {
    fetchMock.mockResolvedValue(resposta([{ lat: 'abc', lon: 'def' }]));
    expect(await service.geocodificar({ endereco: 'Rua V' })).toBeNull();
  });

  it('segue funcionando após uma falha', async () => {
    fetchMock
      .mockRejectedValueOnce(new Error('falha'))
      .mockResolvedValueOnce(resposta([{ lat: '-5', lon: '-6' }]));

    expect(await service.geocodificar({ endereco: 'Rua A' })).toBeNull();
    expect(await service.geocodificar({ endereco: 'Rua B' })).toEqual({
      latitude: -5,
      longitude: -6,
    });
  });
});
