import { NotFoundException } from '@nestjs/common';
import { AdminAnunciosService, resumoDoPedido } from './admin-anuncios.service';
import { AdminEventosService, ordenarEventos, resumirDados } from './admin-eventos.service';

const LINHA = {
  id: 42,
  status: 'finalizada',
  modeloPreco: 'fixo',
  precoSugerido: '90.00',
  precoFinal: null,
  precoFrete: '25.50',
  tipoLogistica: 'terceirizada',
  enderecoOrigem: 'Rua A, 10',
  quantidadeEstimada: 'Aprox. 200 kg',
  criadoEm: new Date('2026-10-20T10:00:00.000Z'),
  atualizadoEm: new Date('2026-10-21T10:00:00.000Z'),
  agendadaPara: null,
  finalizadaEm: new Date('2026-10-21T09:00:00.000Z'),
  canceladaEm: null,
  deletadoEm: null,
  gerador: { id: 1, nomeCompleto: 'Ana', email: 'ana@x' },
  comprador: { id: 2, nomeCompleto: 'Bruno', email: 'b@x' },
  transportadora: null,
  materiais: [
    { categoria: 'papelao', descricao: 'Papelão', quantidadeEstimadaKg: '200', quantidadeRealKg: '180.5' },
    { categoria: 'plastico', descricao: 'PET', quantidadeEstimadaKg: '20', quantidadeRealKg: null },
  ],
  pagamentos: [{ situacao: 'liberado', meio: 'pix', valorTotal: '116.80', simulado: true }],
  documentos: [{ tipo: 'nfe', situacao: 'emitido' }],
  _count: { negociacoes: 2, mensagens: 7 },
};

describe('resumoDoPedido', () => {
  it('traz partes, dinheiro, peso real (ou estimado) e situação', () => {
    const r = resumoDoPedido(LINHA as any);
    expect(r).toMatchObject({
      id: 42,
      valor: 90,
      frete: 25.5,
      materiais: 'Papelão, PET',
      pesoKg: 200.5,
      vendedor: { id: 1, nome: 'Ana' },
      comprador: { id: 2, nome: 'Bruno' },
      transportadora: null,
      pagamento: { situacao: 'liberado', meio: 'pix', valor: 116.8, simulado: true },
      propostas: 2,
      mensagens: 7,
      excluida: false,
    });
  });

  it('o resumo nunca carrega e-mail nem foto', () => {
    expect(JSON.stringify(resumoDoPedido(LINHA as any))).not.toMatch(/@x|fotos/);
  });
});

describe('AdminAnunciosService.montarFiltro', () => {
  const s = new AdminAnunciosService({} as any, {} as any);

  it('número na busca vira o id do pedido (com ou sem #)', () => {
    expect(s.montarFiltro({ busca: '#42' })).toEqual({ AND: [{ id: 42 }] });
  });

  it('texto busca nas três partes, no material e no endereço', () => {
    const where: any = s.montarFiltro({ busca: 'ana' });
    const ou = where.AND[0].OR;
    expect(ou).toHaveLength(5);
    expect(JSON.stringify(ou)).toContain('"materiais"');
  });

  it('ignora status e logística desconhecidos', () => {
    expect(s.montarFiltro({ status: 'qualquer', logistica: 'drone' })).toEqual({});
  });

  it('usuário filtra pelas três pontas da operação', () => {
    const where: any = s.montarFiltro({ usuarioId: 9, status: 'agendada' });
    expect(where.AND).toContainEqual({ status: 'agendada' });
    expect(where.AND).toContainEqual({
      OR: [{ geradorId: 9 }, { compradorId: 9 }, { transportadoraId: 9 }],
    });
  });

  it('NÃO esconde pedidos excluídos: rastreabilidade inclui o que foi apagado', () => {
    expect(JSON.stringify(s.montarFiltro({}))).not.toContain('deletadoEm');
  });
});

describe('AdminAnunciosService.detalhar', () => {
  it('pedido inexistente responde 404', async () => {
    const prisma: any = { coleta: { findUnique: jest.fn(async () => null) } };
    const s = new AdminAnunciosService(prisma, {} as any);
    await expect(s.detalhar(1)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('sem a tabela log_requisicao, o detalhe sai inteiro e avisa', async () => {
    const prisma: any = {
      coleta: {
        findUnique: jest.fn(async () => ({
          ...LINHA,
          disponibilidades: [],
          negociacoes: [{ id: 3, valorProposto: '80', status: 'recusada', rodada: 1, criadoEm: new Date(), respondidaEm: null, proponente: { id: 2, nomeCompleto: 'Bruno' } }],
          propostasTransporte: [],
          transacao: null,
        })),
      },
      pagamento: { findMany: jest.fn(async () => []) },
      documento: { findMany: jest.fn(async () => []) },
      mensagem: {
        groupBy: jest.fn(async () => [
          { tipo: 'usuario', _count: { _all: 5 }, _min: { criadoEm: new Date() }, _max: { criadoEm: new Date() } },
        ]),
      },
      avaliacao: { findMany: jest.fn(async () => []) },
      logRequisicao: {
        findMany: jest.fn(async () => {
          throw new Error('table log_requisicao does not exist');
        }),
      },
      usuario: { findMany: jest.fn(async () => []) },
    };
    const eventos = { listar: jest.fn(async () => ({ itens: [] })) };
    const s = new AdminAnunciosService(prisma, eventos as any);

    const r = await s.detalhar(42);
    expect(r.resumo.id).toBe(42);
    expect(r.negociacoes[0]).toMatchObject({ valor: 80, status: 'recusada', proponente: { nome: 'Bruno' } });
    expect(r.conversa.mensagensDasPartes).toBe(5);
    expect(r.requisicoes.disponivel).toBe(false);
    expect(eventos.listar).toHaveBeenCalledWith(expect.objectContaining({ coletaId: 42 }));
    // A conversa aparece só como contagem: o texto das mensagens não é lido.
    expect(prisma.mensagem.findMany).toBeUndefined();
  });
});

describe('linha do tempo — utilitários', () => {
  const ev = (em: string, chave: string) => ({
    chave,
    em,
    processo: 'oferta' as const,
    tipo: 't',
    titulo: 't',
    detalhe: null,
    coletaId: 1,
    atorId: null,
    ator: null,
    severidade: 'normal' as const,
  });

  it('ordena do mais novo ao mais antigo entre origens e corta no limite', () => {
    const r = ordenarEventos(
      [[ev('2026-10-20T10:00:00.000Z', 'a'), ev('2026-10-20T08:00:00.000Z', 'b')], [ev('2026-10-20T09:00:00.000Z', 'c')]],
      2,
    );
    expect(r.map((e) => e.chave)).toEqual(['a', 'c']);
  });

  it('resumirDados devolve uma linha legível, sem quebrar com lixo', () => {
    expect(resumirDados({ ativo: false, motivo: 'x' })).toBe('ativo: false · motivo: x');
    expect(resumirDados(null)).toBeNull();
    expect(resumirDados([1, 2])).toBeNull();
  });
});

describe('AdminEventosService.listar', () => {
  function montar() {
    // Um dublê POR origem: com um só compartilhado, `mock.calls[0]` seria a
    // primeira origem consultada, e não a que o teste quer conferir.
    const vazio = () => jest.fn(async () => []);
    const prisma: any = {
      coleta: {
        findMany: jest.fn(async ({ where }: any) => {
          if (where.canceladaEm || where.finalizadaEm) return [];
          if (where.criadoEm) {
            return [
              {
                id: 42,
                criadoEm: new Date('2026-10-20T10:00:00.000Z'),
                geradorId: 1,
                quantidadeEstimada: '200 kg',
                materiais: [{ descricao: 'Papelão' }],
              },
            ];
          }
          return [];
        }),
      },
      usuario: {
        findMany: jest.fn(async ({ select }: any) =>
          select.criadoEm ? [] : [{ id: 1, nomeCompleto: 'Ana' }],
        ),
      },
      negociacao: { findMany: vazio() },
      disponibilidade: { findMany: vazio() },
      mensagem: { findMany: vazio() },
      pagamentoEvento: {
        findMany: jest.fn(async () => [
          {
            id: 9,
            de: 'aguardando',
            para: 'recusado',
            ator: 'provedor',
            atorId: null,
            detalhe: 'saldo',
            simulado: true,
            criadoEm: new Date('2026-10-20T11:00:00.000Z'),
            pagamento: { coletaId: 42, valorTotal: '116.80', meio: 'credito' },
          },
        ]),
      },
      propostaTransporte: { findMany: vazio() },
      documentoEvento: { findMany: vazio() },
      avaliacao: { findMany: vazio() },
      logAuditoria: { findMany: vazio() },
    };
    return { prisma, servico: new AdminEventosService(prisma) };
  }

  it('costura as origens, marca alertas e preenche o nome do ator', async () => {
    const { servico } = montar();
    const r = await servico.listar({ limite: 10 });

    expect(r.itens.map((i) => i.chave)).toEqual(['pagamento_evento:9', 'coleta:42:criada']);
    expect(r.itens[0].severidade).toBe('alerta');
    expect(r.itens[0].detalhe).toContain('via credito');
    expect(r.itens[1].ator).toEqual({ id: 1, nome: 'Ana' });
    expect(r.proximoAte).toBeNull();
  });

  it('filtro por processo não consulta as outras origens', async () => {
    const { servico, prisma } = montar();
    await servico.listar({ processos: ['pagamento'] });
    expect(prisma.pagamentoEvento.findMany).toHaveBeenCalled();
    expect(prisma.negociacao.findMany).not.toHaveBeenCalled();
    expect(prisma.coleta.findMany).not.toHaveBeenCalled();
  });

  it('filtro por coleta chega a todas as origens', async () => {
    const { servico, prisma } = montar();
    await servico.listar({ coletaId: 42 });
    expect(prisma.pagamentoEvento.findMany.mock.calls[0][0].where.pagamento).toEqual({
      coletaId: { in: [42] },
    });
    expect(prisma.negociacao.findMany.mock.calls[0][0].where.coletaId).toEqual({ in: [42] });
    expect(prisma.logAuditoria.findMany.mock.calls[0][0].where).toMatchObject({
      entidade: 'coleta',
      entidadeId: 42,
    });
  });

  it('página cheia devolve o cursor para a próxima', async () => {
    const { servico } = montar();
    const r = await servico.listar({ limite: 1 });
    expect(r.itens).toHaveLength(1);
    expect(r.proximoAte).toBe('2026-10-20T11:00:00.000Z');
  });
});
