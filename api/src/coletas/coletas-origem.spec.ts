import { Test } from '@nestjs/testing';
import { BadRequestException } from '@nestjs/common';
import { ColetasService } from './coletas.service';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { FreteService } from '../frete/frete.service';
import { ComprasService } from '../compras/compras.service';
import { PagamentosService } from '../pagamentos/pagamentos.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';

/**
 * `latOrigem` e `lngOrigem` são obrigatórios no modelo. Antes o cliente
 * preenchia com um ponto fixo de Belo Horizonte quando não sabia a coordenada,
 * o que colocava toda coleta no mesmo lugar do mapa.
 *
 * Estes testes fixam a cascata de resolução: coordenada informada, depois
 * geocodificação do endereço, depois coordenada do gerador, e recusa ao final.
 */
describe('ColetasService — resolução da origem na criação', () => {
  const GERADOR = 10;
  let service: ColetasService;
  let gravado: any;
  let usuario: any;

  const geocoding = { geocodificar: jest.fn() };

  const prisma = {
    coleta: {
      create: jest.fn(async ({ data }: any) => {
        gravado = data;
        return { id: 1, ...data };
      }),
    },
    usuario: { findUnique: jest.fn(async () => usuario) },
  };

  // A etapa 6 passou a exigir que o card nasca com ao menos uma janela e ao
  // menos uma modalidade de entrega: sem isso o comprador escolheria um
  // transporte que o vendedor nao ofereceu. Estes testes tratam da resolucao
  // da origem, entao a janela aqui e so o minimo para a criacao ser aceita.
  const base = {
    enderecoOrigem: 'Rua das Flores, 100',
    observacoes: 'teste',
    precoFrete: 80,
    // RF09: sem ao menos uma foto do resíduo a criação é recusada antes de
    // chegar à origem. Um material com foto é o mínimo para estes testes.
    materiais: [
      { categoria: 'plastico', descricao: 'PET', fotos: ['data:image/jpeg;base64,/9j/4AAQ'] },
    ],
    disponibilidades: [
      {
        dia: '2026-09-10',
        horaInicio: '08:00',
        horaFim: '12:00',
        tiposLogistica: ['retirada'],
      },
    ],
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    gravado = undefined;
    usuario = { latitude: null, longitude: null };
    geocoding.geocodificar.mockResolvedValue(null);

    const mod = await Test.createTestingModule({
      providers: [
        ColetasService,
        { provide: PrismaService, useValue: prisma },
        { provide: GeocodingService, useValue: geocoding },
        // Dublês: a resolução da origem não calcula frete nem expira compra.
        // Existem só para satisfazer a injeção.
        { provide: FreteService, useValue: { sugerir: jest.fn(() => ({ valorSugerido: 0 })) } },
        { provide: ComprasService, useValue: { verificarExpiracao: jest.fn() } },
        // Idem: a criação não passa pelo portão do pagamento, que só existe em
        // `updateStatus`.
        { provide: PagamentosService, useValue: { exigirPagamentoEmCustodia: jest.fn() } },
        // Idem: a resolução da origem não escreve evento na conversa. O
        // dublê existe só para satisfazer a injeção.
        {
          provide: MensagensSistemaService,
          useValue: { registrar: jest.fn() },
        },
      ],
    }).compile();

    service = mod.get(ColetasService);
  });

  it('usa a coordenada informada, sem geocodificar', async () => {
    await service.create(GERADOR, { ...base, latOrigem: -19.93, lngOrigem: -43.94 });

    expect(gravado.latOrigem).toBe(-19.93);
    expect(geocoding.geocodificar).not.toHaveBeenCalled();
  });

  it('geocodifica o endereço quando não há coordenada informada', async () => {
    geocoding.geocodificar.mockResolvedValue({ latitude: -20.1, longitude: -44.2 });

    await service.create(GERADOR, base);

    expect(gravado.latOrigem).toBe(-20.1);
    expect(gravado.lngOrigem).toBe(-44.2);
  });

  it('cai para a coordenada do gerador quando a geocodificação falha', async () => {
    usuario = { latitude: -21.5, longitude: -45.5 };

    await service.create(GERADOR, base);

    expect(gravado.latOrigem).toBe(-21.5);
  });

  it('recusa a criação quando nenhuma fonte resolve', async () => {
    await expect(service.create(GERADOR, base)).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(prisma.coleta.create).not.toHaveBeenCalled();
  });

  it.each([
    ['zero absoluto', 0, 0],
    ['latitude fora do intervalo', 95, -43],
    ['longitude fora do intervalo', -19, 200],
    ['texto', 'abc', 'def'],
  ])('descarta coordenada inválida: %s', async (_n, lat, lng) => {
    geocoding.geocodificar.mockResolvedValue({ latitude: -20.1, longitude: -44.2 });

    await service.create(GERADOR, { ...base, latOrigem: lat, lngOrigem: lng });

    // Descartada a informada, vale a geocodificada
    expect(gravado.latOrigem).toBe(-20.1);
  });

  it('mantém a criação aninhada de materiais e disponibilidades', async () => {
    geocoding.geocodificar.mockResolvedValue({ latitude: -20, longitude: -44 });

    await service.create(GERADOR, {
      ...base,
      materiais: [
        { categoria: 'plastico', descricao: 'PET', fotos: ['data:image/jpeg;base64,/9j/4AAQ'] },
      ],
      disponibilidades: [
        {
          dia: '2026-09-10',
          horaInicio: '08:00',
          horaFim: '12:00',
          tiposLogistica: ['retirada'],
        },
      ],
    });

    expect(gravado.materiais.create).toHaveLength(1);
    expect(gravado.disponibilidades.create).toHaveLength(1);
  });
});
