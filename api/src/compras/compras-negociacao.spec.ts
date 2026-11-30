import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { ComprasService } from './compras.service';

/**
 * RF29 — "Permitir contraproposta, registrando as rodadas da negociação".
 *
 * O banco aqui é de mentira, mas em memória e com as regras de filtro que o
 * serviço usa (igualdade, `in`, `not`, `lt`, `OR` e os filtros pela coleta e
 * pela negociação-pai). Assim os testes seguem a cadeia de rodadas de verdade,
 * em vez de só conferir que um `create` foi chamado.
 */

const VENDEDOR = 10;
const COMPRADOR = 20;
const OUTRO_COMPRADOR = 21;
const ESTRANHO = 99;

const HORA = 60 * 60 * 1000;

type Linha = Record<string, any>;

function casa(linha: Linha, where: Linha | undefined, banco: Banco): boolean {
  if (!where) return true;
  return Object.entries(where).every(([campo, cond]) => {
    if (campo === 'OR') return (cond as Linha[]).some((w) => casa(linha, w, banco));
    if (campo === 'AND') return (cond as Linha[]).every((w) => casa(linha, w, banco));
    if (campo === 'coleta') return casa(banco.coletas.get(linha.coletaId)!, cond, banco);
    if (campo === 'negociacaoPai') {
      const pai = linha.negociacaoPaiId ? banco.negociacoes.get(linha.negociacaoPaiId) : null;
      return !!pai && casa(pai, cond, banco);
    }
    const valor = linha[campo];
    if (cond !== null && typeof cond === 'object' && !(cond instanceof Date)) {
      if ('in' in cond) return (cond.in as unknown[]).includes(valor);
      if ('not' in cond) return valor !== cond.not;
      if ('lt' in cond) return valor < cond.lt;
    }
    return valor === cond;
  });
}

class Banco {
  coletas = new Map<number, Linha>();
  negociacoes = new Map<number, Linha>();
  usuarios = new Map<number, Linha>([
    [VENDEDOR, { id: VENDEDOR, nomeCompleto: 'Vendedora' }],
    [COMPRADOR, { id: COMPRADOR, nomeCompleto: 'Compradora' }],
    [OUTRO_COMPRADOR, { id: OUTRO_COMPRADOR, nomeCompleto: 'Outro' }],
  ]);
  private proximoId = 100;
  private relogio = Date.now() - 10 * HORA;

  /** Cada linha nasce um segundo depois da anterior: a ordem por criadoEm é determinística. */
  carimbo() {
    this.relogio += 1000;
    return new Date(this.relogio);
  }

  novaNegociacao(dados: Linha) {
    const id = this.proximoId++;
    const linha = {
      id,
      status: 'pendente',
      rodada: 1,
      negociacaoPaiId: null,
      justificativa: null,
      respondidaEm: null,
      expiraEm: new Date(Date.now() + 48 * HORA),
      criadoEm: this.carimbo(),
      ...dados,
    };
    this.negociacoes.set(id, linha);
    return linha;
  }

  /** A negociação com as relações que o serviço pede (sempre todas: sobrar campo não muda a regra). */
  comRelacoes(linha: Linha | undefined | null) {
    if (!linha) return null;
    const pai = linha.negociacaoPaiId ? this.negociacoes.get(linha.negociacaoPaiId) : null;
    const filhas = [...this.negociacoes.values()]
      .filter((n) => n.negociacaoPaiId === linha.id)
      .sort((a, b) => b.criadoEm - a.criadoEm)
      .map((n) => ({ ...n }));
    return {
      ...linha,
      coleta: { ...this.coletas.get(linha.coletaId) },
      proponente: this.usuarios.get(linha.proponenteId) ?? null,
      negociacaoPai: pai ? { id: pai.id, proponenteId: pai.proponenteId } : null,
      negociacoesFilhas: filhas,
    };
  }

  prisma(): any {
    const banco = this;
    const prisma: any = {
      coleta: {
        findUnique: jest.fn(async ({ where }: any) => {
          const c = banco.coletas.get(where.id);
          return c ? { ...c } : null;
        }),
        update: jest.fn(async ({ where, data }: any) => {
          const c = banco.coletas.get(where.id)!;
          Object.assign(c, data);
          return { ...c };
        }),
      },
      negociacao: {
        findUnique: jest.fn(async ({ where }: any) =>
          banco.comRelacoes(banco.negociacoes.get(where.id)),
        ),
        findMany: jest.fn(async ({ where }: any) =>
          [...banco.negociacoes.values()]
            .filter((n) => casa(n, where, banco))
            .sort((a, b) => a.rodada - b.rodada || a.criadoEm - b.criadoEm)
            .map((n) => banco.comRelacoes(n)),
        ),
        create: jest.fn(async ({ data }: any) => banco.comRelacoes(banco.novaNegociacao(data))),
        update: jest.fn(async ({ where, data }: any) => {
          const n = banco.negociacoes.get(where.id)!;
          Object.assign(n, data);
          return { ...n };
        }),
        updateMany: jest.fn(async ({ where, data }: any) => {
          const alvo = [...banco.negociacoes.values()].filter((n) => casa(n, where, banco));
          alvo.forEach((n) => Object.assign(n, data));
          return { count: alvo.length };
        }),
        count: jest.fn(
          async ({ where }: any) =>
            [...banco.negociacoes.values()].filter((n) => casa(n, where, banco)).length,
        ),
      },
    };
    prisma.$transaction = jest.fn(async (fn: any) => fn(prisma));
    return prisma;
  }
}

describe('ComprasService — contraproposta em rodadas (RF29)', () => {
  let banco: Banco;
  let prisma: any;
  let notificacoes: { criarSeQuiser: jest.Mock };
  let service: ComprasService;

  const coletaBase = (extra: Linha = {}) => {
    const coleta = {
      id: 1,
      ativo: true,
      geradorId: VENDEDOR,
      compradorId: null,
      status: 'negociando',
      modeloPreco: 'fixo_negociavel',
      precoSugerido: 120,
      precoFinal: null,
      expiraEm: null,
      ...extra,
    };
    banco.coletas.set(coleta.id, coleta);
    return coleta;
  };

  /** Uma cadeia já negociada até a rodada `ate`, com a última pendente. */
  const cadeiaAte = (ate: number, comprador = COMPRADOR) => {
    let pai: Linha | null = null;
    for (let rodada = 1; rodada <= ate; rodada++) {
      const proponenteId = rodada % 2 === 1 ? comprador : VENDEDOR;
      pai = banco.novaNegociacao({
        coletaId: 1,
        proponenteId,
        valorProposto: 80 + rodada * 5,
        rodada,
        negociacaoPaiId: pai ? pai.id : null,
        status: rodada === ate ? 'pendente' : 'contra_proposta',
      });
    }
    return pai!;
  };

  const notificadosCom = (tipo: string) =>
    notificacoes.criarSeQuiser.mock.calls
      .filter((c) => c[1] === tipo)
      .map((c) => ({ usuario: c[0], titulo: c[2], texto: c[3] }));

  beforeEach(() => {
    banco = new Banco();
    prisma = banco.prisma();
    notificacoes = { criarSeQuiser: jest.fn(async () => undefined) };
    service = new ComprasService(
      prisma,
      {} as any,
      { registrar: jest.fn(async () => undefined) } as any,
      notificacoes as any,
    );
    coletaBase();
  });

  describe('o vendedor contrapõe', () => {
    it('a proposta vira contra_proposta e nasce a rodada 2 do vendedor', async () => {
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });

      const contra = await service.enviarProposta(1, VENDEDOR, {
        valorProposto: 100,
        justificativa: 'Material separado',
        negociacaoPaiId: proposta.id,
      });

      expect(contra).toMatchObject({
        proponenteId: VENDEDOR,
        rodada: 2,
        negociacaoPaiId: proposta.id,
        status: 'pendente',
        valorProposto: 100,
        justificativa: 'Material separado',
      });
      // Mesmo prazo das propostas: 48 h.
      const horas = (contra.expiraEm.getTime() - Date.now()) / HORA;
      expect(horas).toBeGreaterThan(47.9);
      expect(horas).toBeLessThanOrEqual(48);

      expect(banco.negociacoes.get(proposta.id)).toMatchObject({ status: 'contra_proposta' });
      expect(banco.negociacoes.get(proposta.id)!.respondidaEm).toBeInstanceOf(Date);

      // Quem é avisado é o comprador, com o valor e o tipo que já existe.
      expect(notificadosCom('nova_negociacao')).toEqual([
        expect.objectContaining({
          usuario: COMPRADOR,
          titulo: 'Contraproposta do vendedor',
          texto: expect.stringContaining('R$ 100,00'),
        }),
      ]);
    });

    it('não contrapõe proposta já respondida nem a dele mesmo', async () => {
      const recusada = banco.novaNegociacao({
        coletaId: 1,
        proponenteId: COMPRADOR,
        valorProposto: 80,
        status: 'recusada',
      });
      await expect(
        service.enviarProposta(1, VENDEDOR, { valorProposto: 90, negociacaoPaiId: recusada.id }),
      ).rejects.toThrow('já foi respondida');

      const contra = cadeiaAte(2);
      await expect(
        service.enviarProposta(1, VENDEDOR, { valorProposto: 90, negociacaoPaiId: contra.id }),
      ).rejects.toBeInstanceOf(BadRequestException);
    });

    it('sem proposta a responder, o vendedor continua sem poder propor na própria coleta', async () => {
      await expect(service.enviarProposta(1, VENDEDOR, { valorProposto: 90 })).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('valor zero ou inválido é recusado', async () => {
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      for (const valor of [0, -5, Number.NaN]) {
        await expect(
          service.enviarProposta(1, VENDEDOR, { valorProposto: valor, negociacaoPaiId: proposta.id }),
        ).rejects.toThrow('maior que zero');
      }
      expect(banco.negociacoes.get(proposta.id)!.status).toBe('pendente');
    });
  });

  describe('só as partes da negociação agem', () => {
    it('quem não é vendedor nem comprador da cadeia não contrapõe', async () => {
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      await expect(
        service.enviarProposta(1, ESTRANHO, { valorProposto: 90, negociacaoPaiId: proposta.id }),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(banco.negociacoes.get(proposta.id)!.status).toBe('pendente');
    });

    it('o vendedor de outra coleta não usa a proposta desta', async () => {
      banco.coletas.set(2, { ...banco.coletas.get(1)!, id: 2, geradorId: ESTRANHO });
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      await expect(
        service.enviarProposta(2, ESTRANHO, { valorProposto: 90, negociacaoPaiId: proposta.id }),
      ).rejects.toThrow('não pertence a esta coleta');
    });

    it('outro comprador não responde a contraproposta feita a alguém', async () => {
      const contra = cadeiaAte(2);
      await expect(
        service.enviarProposta(1, OUTRO_COMPRADOR, { valorProposto: 95, negociacaoPaiId: contra.id }),
      ).rejects.toBeInstanceOf(ForbiddenException);
      await expect(service.responderProposta(contra.id, OUTRO_COMPRADOR, 'aceitar')).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('o vendedor não aceita a própria contraproposta, e o comprador não aceita a própria proposta', async () => {
      const contra = cadeiaAte(2);
      await expect(service.responderProposta(contra.id, VENDEDOR, 'aceitar')).rejects.toBeInstanceOf(
        ForbiddenException,
      );

      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: OUTRO_COMPRADOR, valorProposto: 70 });
      await expect(
        service.responderProposta(proposta.id, OUTRO_COMPRADOR, 'aceitar'),
      ).rejects.toBeInstanceOf(ForbiddenException);
    });
  });

  describe('o comprador responde a contraproposta', () => {
    it('aceitar fecha a compra com ele, pelo valor da contraproposta (o mesmo aceite do vendedor)', async () => {
      const contra = cadeiaAte(2);
      // Proposta de outro comprador, ainda aberta: tem de ser encerrada e avisada.
      banco.novaNegociacao({ coletaId: 1, proponenteId: OUTRO_COMPRADOR, valorProposto: 70 });

      const resposta = await service.responderProposta(contra.id, COMPRADOR, 'aceitar');

      expect(resposta).toMatchObject({ propostasEncerradas: 1 });
      expect(banco.negociacoes.get(contra.id)!.status).toBe('aceita');
      expect(banco.coletas.get(1)).toMatchObject({ compradorId: COMPRADOR, precoFinal: contra.valorProposto });
      // 30 minutos para o comprador escolher a data, como no aceite do vendedor.
      expect(banco.coletas.get(1)!.expiraEm.getTime() - Date.now()).toBeLessThanOrEqual(30 * 60 * 1000);

      expect(notificadosCom('negociacao_aceita')).toEqual([
        expect.objectContaining({ usuario: VENDEDOR, titulo: 'Contraproposta aceita!' }),
      ]);
      expect(notificadosCom('venda_fechada_outro').map((n) => n.usuario)).toEqual([OUTRO_COMPRADOR]);
    });

    it('a contraproposta pendente para outro comprador também se encerra, e quem é avisado é ele', async () => {
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      cadeiaAte(2, OUTRO_COMPRADOR); // rodada 2: contraproposta do vendedor ao outro, pendente

      await service.responderProposta(proposta.id, VENDEDOR, 'aceitar');

      const avisados = notificadosCom('venda_fechada_outro').map((n) => n.usuario);
      expect(avisados).toEqual([OUTRO_COMPRADOR]);
      expect(avisados).not.toContain(VENDEDOR);
      expect([...banco.negociacoes.values()].filter((n) => n.status === 'pendente')).toEqual([]);
    });

    it('recusar encerra a negociação, avisa o vendedor e devolve a coleta ao mercado', async () => {
      const contra = cadeiaAte(2);

      const resposta = await service.responderProposta(contra.id, COMPRADOR, 'recusar');

      expect(resposta).toMatchObject({ message: 'Contraproposta recusada', podeReenviar: false, rodadaAtual: 2 });
      expect(banco.negociacoes.get(contra.id)!.status).toBe('recusada');
      expect(banco.coletas.get(1)).toMatchObject({ status: 'disponivel', compradorId: null });
      expect(notificadosCom('negociacao_recusada')).toEqual([
        expect.objectContaining({ usuario: VENDEDOR, titulo: 'Contraproposta recusada' }),
      ]);
    });

    it('nova proposta abre a rodada seguinte, do comprador, e avisa o vendedor', async () => {
      const contra = cadeiaAte(2);

      const nova = await service.enviarProposta(1, COMPRADOR, {
        valorProposto: 95,
        negociacaoPaiId: contra.id,
      });

      expect(nova).toMatchObject({
        proponenteId: COMPRADOR,
        rodada: 3,
        negociacaoPaiId: contra.id,
        status: 'pendente',
      });
      expect(banco.negociacoes.get(contra.id)!.status).toBe('contra_proposta');
      expect(notificadosCom('nova_negociacao')).toEqual([
        expect.objectContaining({ usuario: VENDEDOR, titulo: 'Nova proposta recebida' }),
      ]);
    });
  });

  describe('limite de 5 rodadas por cadeia', () => {
    it('na 5ª rodada não cabe outra proposta, de nenhum dos lados', async () => {
      const quinta = cadeiaAte(5); // a 5ª é do comprador
      await expect(
        service.enviarProposta(1, VENDEDOR, { valorProposto: 99, negociacaoPaiId: quinta.id }),
      ).rejects.toThrow('Limite de 5 rodadas');
      expect(banco.negociacoes.get(quinta.id)!.status).toBe('pendente');

      // ... mas aceitar e recusar continuam valendo.
      await expect(service.responderProposta(quinta.id, VENDEDOR, 'aceitar')).resolves.toMatchObject({
        message: 'Proposta aceita com sucesso',
      });
    });

    it('a 4ª contraproposta do vendedor ainda deixa o comprador responder, e a 5ª fecha a cadeia', async () => {
      const quarta = cadeiaAte(4);
      const quinta = await service.enviarProposta(1, COMPRADOR, {
        valorProposto: 101,
        negociacaoPaiId: quarta.id,
      });
      expect(quinta.rodada).toBe(5);

      const rodadas = await service.listarRodadas(quinta.id, VENDEDOR);
      expect(rodadas).toMatchObject({ podeResponder: true, podeContrapropor: false, rodadaAtual: 5 });
    });

    it('a contraproposta que cai na 5ª rodada avisa o comprador que é a última', async () => {
      // Cadeia que começou com uma recusa (caminho antigo) e por isso deixa a
      // 5ª rodada para o vendedor: r1 recusada, r2 do comprador, r3 do
      // vendedor, r4 do comprador pendente.
      const r1 = banco.novaNegociacao({
        coletaId: 1, proponenteId: COMPRADOR, valorProposto: 70, status: 'recusada',
      });
      const r2 = banco.novaNegociacao({
        coletaId: 1, proponenteId: COMPRADOR, valorProposto: 75, rodada: 2,
        negociacaoPaiId: r1.id, status: 'contra_proposta',
      });
      const r3 = banco.novaNegociacao({
        coletaId: 1, proponenteId: VENDEDOR, valorProposto: 95, rodada: 3,
        negociacaoPaiId: r2.id, status: 'contra_proposta',
      });
      const r4 = banco.novaNegociacao({
        coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80, rodada: 4, negociacaoPaiId: r3.id,
      });

      const r5 = await service.enviarProposta(1, VENDEDOR, { valorProposto: 90, negociacaoPaiId: r4.id });

      expect(r5.rodada).toBe(5);
      expect(notificadosCom('nova_negociacao')[0]).toMatchObject({
        usuario: COMPRADOR,
        texto: expect.stringContaining('última rodada'),
      });
      // E o comprador, na 5ª, só aceita ou recusa.
      await expect(
        service.enviarProposta(1, COMPRADOR, { valorProposto: 85, negociacaoPaiId: r5.id }),
      ).rejects.toThrow('Limite de 5 rodadas');
      await expect(service.listarRodadas(r5.id, COMPRADOR)).resolves.toMatchObject({
        podeResponder: true,
        podeContrapropor: false,
      });
    });
  });

  describe('expiração', () => {
    it('contraproposta vencida não é aceita e fica gravada como expirada', async () => {
      const contra = cadeiaAte(2);
      contra.expiraEm = new Date(Date.now() - 1000);

      await expect(service.responderProposta(contra.id, COMPRADOR, 'aceitar')).rejects.toThrow('expirou');
      expect(banco.negociacoes.get(contra.id)!.status).toBe('expirada');
      expect(banco.coletas.get(1)!.compradorId).toBeNull();
    });

    it('o vendedor não contrapõe proposta vencida', async () => {
      const proposta = banco.novaNegociacao({
        coletaId: 1,
        proponenteId: COMPRADOR,
        valorProposto: 80,
        expiraEm: new Date(Date.now() - 1000),
      });
      await expect(
        service.enviarProposta(1, VENDEDOR, { valorProposto: 90, negociacaoPaiId: proposta.id }),
      ).rejects.toThrow('expirou');
      expect(banco.negociacoes.get(proposta.id)!.status).toBe('expirada');
    });

    it('as listas gravam como expirada a rodada vencida, em vez de mostrá-la aberta', async () => {
      const contra = cadeiaAte(2);
      contra.expiraEm = new Date(Date.now() - 1000);

      const { data } = await service.listarMinhasPropostas(COMPRADOR);
      expect(data[0].contraproposta).toMatchObject({ id: contra.id, status: 'expirada' });
    });
  });

  describe('fechamento com outro comprador', () => {
    it('aceitar proposta numa coleta já comprada por outra pessoa é recusado', async () => {
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      banco.coletas.get(1)!.compradorId = OUTRO_COMPRADOR;

      await expect(service.responderProposta(proposta.id, VENDEDOR, 'aceitar')).rejects.toThrow(
        'fechada com outro comprador',
      );
      expect(banco.coletas.get(1)!.compradorId).toBe(OUTRO_COMPRADOR);
    });

    it('nem a contraproposta é aceita quando a coleta já saiu da negociação', async () => {
      const contra = cadeiaAte(2);
      banco.coletas.get(1)!.status = 'cancelada';
      await expect(service.responderProposta(contra.id, COMPRADOR, 'aceitar')).rejects.toThrow(
        'não está mais em negociação',
      );
    });
  });

  describe('o caminho que já existia continua igual', () => {
    it('depois de uma recusa o comprador manda nova rodada ligada à proposta dele', async () => {
      const recusada = banco.novaNegociacao({
        coletaId: 1,
        proponenteId: COMPRADOR,
        valorProposto: 80,
        status: 'recusada',
      });
      const nova = await service.enviarProposta(1, COMPRADOR, {
        valorProposto: 85,
        negociacaoPaiId: recusada.id,
      });
      expect(nova).toMatchObject({ rodada: 2, proponenteId: COMPRADOR, negociacaoPaiId: recusada.id });
      expect(banco.negociacoes.get(recusada.id)!.status).toBe('recusada');
    });

    it('mas não abre rodada sobre proposta ainda aberta, nem sobre a que o vendedor contrapôs', async () => {
      const aberta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      await expect(
        service.enviarProposta(1, COMPRADOR, { valorProposto: 85, negociacaoPaiId: aberta.id }),
      ).rejects.toBeInstanceOf(BadRequestException);

      aberta.status = 'contra_proposta';
      await expect(
        service.enviarProposta(1, COMPRADOR, { valorProposto: 85, negociacaoPaiId: aberta.id }),
      ).rejects.toThrow('Responda à contraproposta');
    });

    it('a primeira proposta segue como antes: rodada 1, vendedor avisado, coleta em negociação', async () => {
      banco.coletas.get(1)!.status = 'disponivel';
      const proposta = await service.enviarProposta(1, COMPRADOR, { valorProposto: 75 });
      expect(proposta).toMatchObject({ rodada: 1, negociacaoPaiId: null, status: 'pendente' });
      expect(banco.coletas.get(1)!.status).toBe('negociando');
      expect(notificadosCom('nova_negociacao')[0].usuario).toBe(VENDEDOR);
    });

    it('negociação-pai que não existe é 404', async () => {
      await expect(
        service.enviarProposta(1, COMPRADOR, { valorProposto: 85, negociacaoPaiId: 12345 }),
      ).rejects.toBeInstanceOf(NotFoundException);
    });

    it('o vendedor recusando a proposta ainda permite nova rodada', async () => {
      const proposta = banco.novaNegociacao({ coletaId: 1, proponenteId: COMPRADOR, valorProposto: 80 });
      await expect(service.responderProposta(proposta.id, VENDEDOR, 'recusar')).resolves.toMatchObject({
        message: 'Proposta recusada',
        podeReenviar: true,
      });
      expect(notificadosCom('negociacao_recusada')[0].usuario).toBe(COMPRADOR);
    });
  });

  describe('as listas e o histórico', () => {
    it('minhas propostas: a contraproposta vem aninhada, não como item solto', async () => {
      const contra = cadeiaAte(2);

      const resposta = await service.listarMinhasPropostas(COMPRADOR);

      expect(resposta.maxRodadas).toBe(5);
      expect(resposta.data).toHaveLength(1);
      expect(resposta.data[0]).toMatchObject({
        proponenteId: COMPRADOR,
        status: 'contra_proposta',
        contraproposta: { id: contra.id, rodada: 2, status: 'pendente', valorProposto: contra.valorProposto },
      });
      expect(resposta.data[0]).not.toHaveProperty('negociacoesFilhas');
    });

    it('a nova rodada do próprio comprador não é tomada por contraproposta', async () => {
      const recusada = banco.novaNegociacao({
        coletaId: 1,
        proponenteId: COMPRADOR,
        valorProposto: 80,
        status: 'recusada',
      });
      banco.novaNegociacao({
        coletaId: 1,
        proponenteId: COMPRADOR,
        valorProposto: 85,
        rodada: 2,
        negociacaoPaiId: recusada.id,
      });
      const { data } = await service.listarMinhasPropostas(COMPRADOR);
      expect(data.map((p: any) => p.contraproposta)).toEqual([null, null]);
    });

    it('propostas recebidas: só as dos compradores, cada uma com a contraproposta do vendedor', async () => {
      const contra = cadeiaAte(2);

      const resposta = await service.listarPropostasRecebidas(VENDEDOR);

      expect(resposta.data.map((p: any) => p.proponenteId)).toEqual([COMPRADOR]);
      expect(resposta.data[0].contraproposta).toMatchObject({ id: contra.id, status: 'pendente' });
      expect(resposta.maxRodadas).toBe(5);
    });

    it('as rodadas saem em ordem, com quem propôs, a partir de qualquer rodada da cadeia', async () => {
      const terceira = cadeiaAte(3);
      const primeira = [...banco.negociacoes.values()].find((n) => n.rodada === 1)!;

      for (const id of [primeira.id, terceira.id]) {
        const h = await service.listarRodadas(id, COMPRADOR);
        expect(h.rodadas.map((r: any) => [r.rodada, r.papel, r.status])).toEqual([
          [1, 'comprador', 'contra_proposta'],
          [2, 'vendedor', 'contra_proposta'],
          [3, 'comprador', 'pendente'],
        ]);
        expect(h).toMatchObject({
          compradorId: COMPRADOR,
          vendedorId: VENDEDOR,
          maxRodadas: 5,
          rodadaAtual: 3,
          pendente: { id: terceira.id },
          // A rodada pendente é do comprador: quem responde é o vendedor.
          podeResponder: false,
          podeContrapropor: false,
        });
      }

      await expect(service.listarRodadas(terceira.id, VENDEDOR)).resolves.toMatchObject({
        podeResponder: true,
        podeContrapropor: true,
      });
    });

    it('o histórico é só das duas partes', async () => {
      const contra = cadeiaAte(2);
      await expect(service.listarRodadas(contra.id, OUTRO_COMPRADOR)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
      await expect(service.listarRodadas(424242, COMPRADOR)).rejects.toBeInstanceOf(NotFoundException);
    });
  });
});
