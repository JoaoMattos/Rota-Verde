import { BadRequestException } from '@nestjs/common';
import { RotaService, hojeNoFusoDaRota } from './rota.service';

/**
 * "A Minha Rota" (RF40): as paradas DO USUÁRIO num dia, em sequência, com o
 * contato da outra empresa. Antes a tela listava todas as coletas agendadas
 * da plataforma, sem dono e sem dia.
 */

const TRANSPORTADORA = 30;
const COMPRADOR = 20;
const VENDEDOR = 10;

const pessoa = (id: number, nome: string, extra: Record<string, unknown> = {}) => ({
  id,
  nomeCompleto: nome,
  telefone: `(31) 9000-00${id}`,
  email: `p${id}@exemplo.com`,
  endereco: 'Rua das Flores',
  numero: String(id),
  cidade: 'Belo Horizonte',
  estado: 'MG',
  latitude: -19.93,
  longitude: -43.93,
  empresa: { razaoSocial: `${nome} Ltda`, nomeFantasia: null, telefone: null, email: null },
  ...extra,
});

const janela = (dia: string, inicio: string, fim: string, reservadoPor = COMPRADOR) => ({
  dia: new Date(`${dia}T00:00:00.000Z`),
  horaInicio: new Date(`1970-01-01T${inicio}:00.000Z`),
  horaFim: new Date(`1970-01-01T${fim}:00.000Z`),
  reservadoPor,
});

const coleta = (id: number, extra: Record<string, unknown> = {}) => ({
  id,
  status: 'agendada',
  geradorId: VENDEDOR,
  compradorId: COMPRADOR,
  transportadoraId: null,
  tipoLogistica: 'terceirizada',
  enderecoOrigem: `Origem ${id}`,
  latOrigem: -19.92,
  lngOrigem: -43.94,
  enderecoDestino: null,
  latDestino: null,
  lngDestino: null,
  quantidadeEstimada: '50 kg',
  agendadaPara: null,
  materiais: [{ descricao: 'Papelão' }],
  disponibilidades: [janela('2026-12-01', '08:00', '10:00')],
  gerador: pessoa(VENDEDOR, 'Vendedora'),
  comprador: pessoa(COMPRADOR, 'Compradora', { latitude: -19.85, longitude: -43.97 }),
  ...extra,
});

describe('RotaService — a rota do dia de quem pergunta', () => {
  let coletas: any[];
  let prisma: any;
  let service: RotaService;

  beforeEach(() => {
    coletas = [];
    prisma = { coleta: { findMany: jest.fn(async () => coletas) } };
    service = new RotaService(prisma);
  });

  it('pergunta ao banco só pelas coletas do usuário, agendadas ou a caminho, daquele dia', async () => {
    await service.minhaRota(TRANSPORTADORA, '2026-12-01');
    const { where } = prisma.coleta.findMany.mock.calls[0][0];
    expect(where.status).toEqual({ in: ['agendada', 'em_transito'] });
    expect(where.OR).toEqual([
      { transportadoraId: TRANSPORTADORA },
      { compradorId: TRANSPORTADORA, tipoLogistica: 'retirada' },
      { geradorId: TRANSPORTADORA, tipoLogistica: 'entrega_gerador' },
    ]);
    expect(JSON.stringify(where.AND)).toContain('2026-12-01T00:00:00.000Z');
  });

  it('transportadora: retirada na origem (contato do vendedor) e entrega no destino (contato do comprador)', async () => {
    coletas = [coleta(1, { transportadoraId: TRANSPORTADORA })];

    const r = await service.minhaRota(TRANSPORTADORA, '2026-12-01');

    expect(r).toMatchObject({ dia: '2026-12-01', fusoHorario: 'America/Sao_Paulo', total: 2 });
    expect(r.paradas[0]).toMatchObject({
      ordem: 1,
      chave: 'coleta-1-retirada',
      tipo: 'retirada',
      papel: 'transportadora',
      endereco: 'Origem 1',
      janela: { horaInicio: '08:00', horaFim: '10:00' },
      materiais: ['Papelão'],
      contato: {
        papel: 'vendedor',
        nome: 'Vendedora',
        empresa: 'Vendedora Ltda',
        telefone: '(31) 9000-0010',
        email: 'p10@exemplo.com',
      },
    });
    // O destino é o endereço do comprador, porque nenhuma etapa grava o da coleta.
    expect(r.paradas[1]).toMatchObject({
      ordem: 2,
      tipo: 'entrega',
      endereco: 'Rua das Flores, 20 — Belo Horizonte/MG',
      latitude: -19.85,
      contato: { papel: 'comprador', nome: 'Compradora' },
    });
    expect(r.paradas[1].distanciaDaAnteriorKm).toBeGreaterThan(0);
    expect(r.paradas[0]).not.toHaveProperty('horaInicio');
  });

  it('comprador com transporte próprio: só a parada de retirada, com o contato do vendedor', async () => {
    coletas = [coleta(2, { tipoLogistica: 'retirada' })];
    const r = await service.minhaRota(COMPRADOR, '2026-12-01');
    expect(r.paradas.map((p: any) => [p.tipo, p.papel, p.contato.papel])).toEqual([
      ['retirada', 'comprador', 'vendedor'],
    ]);
  });

  it('vendedor que entrega: só a parada no destino, com o contato do comprador', async () => {
    coletas = [coleta(3, { tipoLogistica: 'entrega_gerador' })];
    const r = await service.minhaRota(VENDEDOR, '2026-12-01');
    expect(r.paradas.map((p: any) => [p.tipo, p.papel, p.contato.papel])).toEqual([
      ['entrega', 'vendedor', 'comprador'],
    ]);
  });

  it('comprador de compra por transportadora não tem parada (quem roda é ela)', async () => {
    coletas = [coleta(4, { tipoLogistica: 'terceirizada', transportadoraId: TRANSPORTADORA })];
    const r = await service.minhaRota(COMPRADOR, '2026-12-01');
    expect(r.paradas).toEqual([]);
  });

  it('fica só com as coletas cuja janela é do dia pedido', async () => {
    coletas = [
      coleta(5, { tipoLogistica: 'retirada' }),
      coleta(6, {
        tipoLogistica: 'retirada',
        disponibilidades: [janela('2026-12-02', '07:00', '08:00')],
      }),
    ];
    const r = await service.minhaRota(COMPRADOR, '2026-12-01');
    expect(r.paradas.map((p: any) => p.coletaId)).toEqual([5]);
  });

  it('coleta antiga sem janela reservada usa a data marcada', async () => {
    coletas = [
      coleta(7, {
        tipoLogistica: 'retirada',
        disponibilidades: [],
        agendadaPara: new Date('2026-12-01T13:30:00.000Z'),
      }),
    ];
    const r = await service.minhaRota(COMPRADOR, '2026-12-01');
    expect(r.paradas[0].janela).toEqual({ horaInicio: '13:30', horaFim: null });
  });

  it('as paradas saem em sequência: pela hora e, na mesma hora, a mais perto da anterior', async () => {
    coletas = [
      coleta(10, {
        transportadoraId: TRANSPORTADORA,
        disponibilidades: [janela('2026-12-01', '14:00', '15:00')],
      }),
      coleta(11, {
        transportadoraId: TRANSPORTADORA,
        disponibilidades: [janela('2026-12-01', '08:00', '09:00')],
      }),
    ];
    const r = await service.minhaRota(TRANSPORTADORA, '2026-12-01');
    expect(r.paradas.map((p: any) => p.chave)).toEqual([
      'coleta-11-retirada',
      'coleta-11-entrega',
      'coleta-10-retirada',
      'coleta-10-entrega',
    ]);
    expect(r.paradas.map((p: any) => p.ordem)).toEqual([1, 2, 3, 4]);
  });

  it('o contato usa o da empresa quando a pessoa não tem telefone', async () => {
    coletas = [
      coleta(12, {
        tipoLogistica: 'retirada',
        gerador: pessoa(VENDEDOR, 'Vendedora', {
          telefone: null,
          empresa: { razaoSocial: 'Recicla SA', nomeFantasia: 'Recicla', telefone: '(31) 3333-0000', email: null },
        }),
      }),
    ];
    const r = await service.minhaRota(COMPRADOR, '2026-12-01');
    expect(r.paradas[0].contato).toMatchObject({ empresa: 'Recicla', telefone: '(31) 3333-0000' });
  });

  it('sem dia, vale hoje em America/Sao_Paulo; dia inválido é recusado', async () => {
    // 01/12 às 01:30 UTC ainda é 30/11 em São Paulo.
    const agora = new Date('2026-12-01T01:30:00.000Z');
    expect(hojeNoFusoDaRota(agora)).toBe('2026-11-30');
    await expect(service.minhaRota(COMPRADOR, undefined, agora)).resolves.toMatchObject({
      dia: '2026-11-30',
    });

    for (const dia of ['01/12/2026', '2026-13-01', '2026-02-30', 'hoje']) {
      await expect(service.minhaRota(COMPRADOR, dia)).rejects.toBeInstanceOf(BadRequestException);
    }
  });
});
