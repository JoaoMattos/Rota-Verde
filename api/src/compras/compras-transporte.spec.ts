import { BadRequestException } from '@nestjs/common';
import { ComprasService } from './compras.service';

/**
 * "Quem faz o transporte?" (decisão do autor, 30/11/2026) na hora da compra.
 *
 *   Transportadora (terceiro)  ['terceirizada']
 *   O comprador                ['retirada', 'terceirizada'] — Sim = retirada,
 *                              Não = terceirizada
 *   Eu, o vendedor             ['entrega_gerador']
 *
 * Nas janelas dessas três combinações a modalidade da compra TEM de ser uma
 * das da janela. As janelas antigas (qualquer outra combinação) continuam com
 * a regra de antes — é a compatibilidade com as telas publicadas.
 */

const VENDEDOR = 10;
const COMPRADOR = 20;

describe('ComprasService — a modalidade da compra e a janela', () => {
  let coleta: any;
  let janela: any;
  let prisma: any;
  let service: ComprasService;

  const montar = () => {
    prisma = {
      coleta: {
        findUnique: jest.fn(async () => ({ ...coleta, disponibilidades: [janela] })),
        update: jest.fn(async ({ data }: any) => {
          Object.assign(coleta, data);
          return { ...coleta };
        }),
      },
      disponibilidade: {
        findUnique: jest.fn(async () => ({ ...janela })),
        update: jest.fn(async ({ data }: any) => Object.assign(janela, data)),
      },
      pagamento: { findMany: jest.fn(async () => []) },
    };
    service = new ComprasService(
      prisma,
      {} as any,
      { registrar: jest.fn(async () => undefined) } as any,
      { criarSeQuiser: jest.fn(async () => undefined) } as any,
    );
  };

  beforeEach(() => {
    coleta = {
      id: 1,
      ativo: true,
      geradorId: VENDEDOR,
      compradorId: COMPRADOR,
      status: 'negociando',
      expiraEm: new Date(Date.now() + 10 * 60 * 1000),
      tipoLogistica: null,
      precoFinal: 100,
      precoFrete: 30,
    };
    janela = {
      id: 5,
      coletaId: 1,
      reservado: false,
      reservadoPor: null,
      dia: new Date('2026-12-02T00:00:00.000Z'),
      horaInicio: new Date('1970-01-01T08:00:00.000Z'),
      horaFim: new Date('1970-01-01T10:00:00.000Z'),
      tiposLogistica: ['retirada', 'terceirizada'],
    };
    montar();
  });

  describe('no agendamento (data, hora e transporte de uma vez)', () => {
    it('modo comprador: "Não, quero transportadora" grava terceirizada', async () => {
      await service.agendarColeta(1, COMPRADOR, 5, 'terceirizada');
      expect(coleta.tipoLogistica).toBe('terceirizada');
      expect(janela.reservado).toBe(true);
    });

    it('modo comprador: "Sim, tenho transporte" grava retirada', async () => {
      await service.agendarColeta(1, COMPRADOR, 5, 'retirada');
      expect(coleta.tipoLogistica).toBe('retirada');
    });

    it('modo comprador sem resposta: fica para Minhas Compras perguntar', async () => {
      const r = await service.agendarColeta(1, COMPRADOR, 5, null);
      expect(coleta.tipoLogistica).toBeNull();
      expect(r.agendamento.tipoUnico).toBeNull();
    });

    it('modo comprador não aceita "o vendedor entrega", e nada é reservado', async () => {
      await expect(service.agendarColeta(1, COMPRADOR, 5, 'entrega_gerador')).rejects.toThrow(
        'não é oferecida no horário escolhido',
      );
      expect(prisma.disponibilidade.update).not.toHaveBeenCalled();
      expect(janela.reservado).toBe(false);
    });

    it.each([
      [['terceirizada'], 'terceirizada', 'retirada'],
      [['entrega_gerador'], 'entrega_gerador', 'terceirizada'],
    ])('janela %j adota %s sozinha e recusa %s', async (tipos, adotada, fora) => {
      janela.tiposLogistica = tipos;
      await expect(service.agendarColeta(1, COMPRADOR, 5, fora)).rejects.toBeInstanceOf(
        BadRequestException,
      );
      await service.agendarColeta(1, COMPRADOR, 5);
      expect(coleta.tipoLogistica).toBe(adotada);
    });

    it('janela antiga: escolha fora dela é ignorada, como antes (compatibilidade)', async () => {
      janela.tiposLogistica = ['retirada'];
      await service.agendarColeta(1, COMPRADOR, 5, 'terceirizada');
      expect(coleta.tipoLogistica).toBe('retirada');
      expect(janela.reservado).toBe(true);
    });

    it('janela antiga com as três modalidades continua aceitando a entrega pelo vendedor', async () => {
      janela.tiposLogistica = ['retirada', 'entrega_gerador', 'terceirizada'];
      await service.agendarColeta(1, COMPRADOR, 5, 'entrega_gerador');
      expect(coleta.tipoLogistica).toBe('entrega_gerador');
    });
  });

  describe('na escolha depois do aceite do vendedor', () => {
    beforeEach(() => {
      coleta.status = 'agendada';
      coleta.expiraEm = null;
      janela.reservado = true;
      janela.reservadoPor = COMPRADOR;
    });

    it('modo comprador, transporte próprio: o frete não entra no total', async () => {
      const r = await service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'retirada' });
      // 100 + 1% de comissão do comprador, sem frete.
      expect(r.valorAPagar).toBe(101);
      expect(r.resumoFinanceiro.freteCobrado).toBe(0);
    });

    it('modo comprador, sem transporte: o frete entra e vai para a transportadora', async () => {
      const r = await service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'terceirizada' });
      expect(r.valorAPagar).toBe(131);
      expect(r.resumoFinanceiro).toMatchObject({ fretePagoTerceiro: 30, freteAbsorvidoVendedor: 0 });
    });

    it('modo comprador recusa "o vendedor entrega", com o motivo do modo', async () => {
      await expect(
        service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'entrega_gerador' }),
      ).rejects.toThrow('quem cuida do transporte é o comprador');
      expect(prisma.coleta.update).not.toHaveBeenCalled();
    });

    it('modo vendedor: o frete entra no total e é do vendedor, sem terceiro', async () => {
      janela.tiposLogistica = ['entrega_gerador'];
      const r = await service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'entrega_gerador' });
      expect(r.valorAPagar).toBe(131);
      expect(r.resumoFinanceiro).toMatchObject({ freteAbsorvidoVendedor: 30, fretePagoTerceiro: 0 });
      await expect(
        service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'retirada' }),
      ).rejects.toThrow('o vendedor entrega com transporte próprio');
    });

    it('modo terceiro só aceita a transportadora', async () => {
      janela.tiposLogistica = ['terceirizada'];
      await expect(
        service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'retirada' }),
      ).rejects.toThrow('feito por uma transportadora');
    });

    it('janela antiga segue a regra de antes: escolha fora dela passa, com aviso no log', async () => {
      janela.tiposLogistica = ['retirada'];
      const r = await service.definirLogistica(1, COMPRADOR, { tipoLogistica: 'entrega_gerador' });
      expect(coleta.tipoLogistica).toBe('entrega_gerador');
      expect(r.valorAPagar).toBe(131);
    });
  });
});
