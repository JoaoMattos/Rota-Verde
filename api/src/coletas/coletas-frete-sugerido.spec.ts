import { Test } from '@nestjs/testing';
import { ColetasService } from './coletas.service';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { FreteService } from '../frete/frete.service';
import { ComprasService } from '../compras/compras.service';
import { PagamentosService } from '../pagamentos/pagamentos.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';

/**
 * `coleta.frete_sugerido` congela a sugestão que o vendedor viu na tela, para
 * calibrar a fórmula depois. A tela pergunta com a quantidade aproximada; se a
 * criação não mandasse a mesma quantidade, o número gravado seria outro —
 * com 100 kg assumidos no lugar do peso que o vendedor escreveu (bug nº 16).
 *
 * Aqui o `FreteService` é o de verdade: o que se confere é a conta gravada.
 */
describe('ColetasService — frete sugerido gravado na criação', () => {
  const GERADOR = 10;
  let service: ColetasService;
  let gravado: any;

  const prisma = {
    coleta: {
      create: jest.fn(async ({ data }: any) => {
        gravado = data;
        return { id: 1, ...data };
      }),
    },
    usuario: { findUnique: jest.fn(async () => null) },
  };

  const base = {
    enderecoOrigem: 'Rua Alfredo Herdy de Carvalho, 80',
    latOrigem: -19.98,
    lngOrigem: -44.02,
    precoFrete: 65,
    // RF09: o anúncio só nasce com ao menos uma foto do resíduo.
    materiais: [
      { categoria: 'papelao', descricao: 'Papelão', fotos: ['data:image/jpeg;base64,/9j/4AAQ'] },
    ],
    disponibilidades: [
      {
        dia: '2026-10-27',
        horaInicio: '08:00',
        horaFim: '12:00',
        tiposLogistica: ['retirada'],
      },
    ],
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    gravado = undefined;

    const mod = await Test.createTestingModule({
      providers: [
        ColetasService,
        FreteService,
        { provide: PrismaService, useValue: prisma },
        // Dublês: com a coordenada informada nada é geocodificado, e a
        // criação não expira compra, não cobra nem escreve na conversa.
        { provide: GeocodingService, useValue: { geocodificar: jest.fn() } },
        { provide: ComprasService, useValue: { verificarExpiracao: jest.fn() } },
        { provide: PagamentosService, useValue: { exigirPagamentoEmCustodia: jest.fn() } },
        { provide: MensagensSistemaService, useValue: { registrar: jest.fn() } },
      ],
    }).compile();

    service = mod.get(ColetasService);
  });

  it('usa o peso escrito na quantidade, como a sugestão da tela', async () => {
    await service.create(GERADOR, { ...base, quantidadeEstimada: '1kg' });

    // 1 kg: R$ 62,58 → R$ 65,00. Com os 100 kg do padrão seria R$ 70,00.
    expect(gravado.freteSugerido).toBe(65);
    expect(gravado.quantidadeEstimada).toBe('1kg');
  });

  it('quantidade sem peso continua no padrão', async () => {
    await service.create(GERADOR, { ...base, quantidadeEstimada: '2 sacolas' });

    expect(gravado.freteSugerido).toBe(70);
  });

  it('não grava peso por material que o vendedor não informou', async () => {
    // A quantidade pesa a sugestão; o material continua sem peso próprio, que
    // é o que o vendedor de fato disse.
    await service.create(GERADOR, { ...base, quantidadeEstimada: '1kg' });

    expect(gravado.materiais.create[0].quantidadeEstimadaKg).toBeUndefined();
  });
});
