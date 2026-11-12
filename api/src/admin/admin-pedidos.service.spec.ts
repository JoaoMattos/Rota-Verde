import { NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { EventEmitter } from 'events';
import { AdminPedidosService, resumoDoPedido } from './admin-pedidos.service';
import { criarMiddlewareMetricas } from '../metricas/metricas.middleware';

const d = (iso: string) => new Date(iso);

function linha(extra: any = {}) {
  return {
    id: 12,
    coletaId: 42,
    compradorId: 9,
    status: 'pronto_para_coleta',
    origem: 'preco_fixo',
    iniciadoEm: d('2026-10-20T10:00:00Z'),
    encerradoEm: null,
    atualizadoEm: d('2026-10-21T10:00:00Z'),
    motivoEncerramento: null,
    comprador: { id: 9, nomeCompleto: 'Recicla BH', email: 'c@x.com' },
    vendedor: { id: 2, nomeCompleto: 'Mariana', email: 'v@x.com' },
    coleta: {
      tipoLogistica: 'retirada',
      precoFinal: new Prisma.Decimal('412.50'),
      precoSugerido: new Prisma.Decimal('400'),
      precoFrete: null,
      transportadora: null,
      materiais: [{ descricao: 'Papelão' }],
      pagamentos: [
        // De OUTRO comprador, de uma compra anterior que foi desfeita.
        { id: 8, compradorId: 5, situacao: 'estornado', meio: 'pix', valorTotal: new Prisma.Decimal('300'), criadoEm: d('2026-10-21T09:00:00Z') },
        { id: 7, compradorId: 9, situacao: 'em_custodia', meio: 'pix', valorTotal: new Prisma.Decimal('416.63'), criadoEm: d('2026-10-20T12:00:00Z') },
        // Do mesmo comprador, mas de antes deste pedido.
        { id: 3, compradorId: 9, situacao: 'expirado', meio: 'pix', valorTotal: new Prisma.Decimal('400'), criadoEm: d('2026-10-10T12:00:00Z') },
      ],
      documentos: [
        { tipo: 'nfe', situacao: 'emitido', pagamentoId: 7 },
        { tipo: 'nfe', situacao: 'emitido', pagamentoId: 8 },
      ],
    },
    ...extra,
  } as any;
}

describe('resumoDoPedido', () => {
  it('número, status e só o dinheiro e os documentos DESTA compra', () => {
    const r = resumoDoPedido(linha());
    expect(r).toMatchObject({
      numero: 'PED-000012',
      statusRotulo: 'Pronto para coleta',
      valorMaterial: 412.5,
      pagamento: { situacao: 'em_custodia', valor: 416.63 },
      documentos: [{ tipo: 'nfe', situacao: 'emitido' }],
    });
  });
});

describe('AdminPedidosService.montarFiltro', () => {
  const s = new AdminPedidosService({} as any, {} as any, {} as any, {} as any);

  it('o número do pedido em qualquer forma acha o pedido (ou a coleta de mesmo número)', () => {
    expect(s.montarFiltro({ busca: 'PED-000012' })).toEqual({
      AND: [{ OR: [{ id: 12 }, { coletaId: 12 }] }],
    });
  });

  it('texto procura comprador, vendedor, material e endereço', () => {
    const f: any = s.montarFiltro({ busca: 'papelão' });
    const ou = f.AND[0].OR;
    expect(ou).toHaveLength(4);
    expect(JSON.stringify(ou)).toContain('razaoSocial');
  });

  it('status desconhecido é ignorado; o conhecido filtra', () => {
    expect(s.montarFiltro({ status: 'qualquer' })).toEqual({});
    expect(s.montarFiltro({ status: 'cancelado' })).toEqual({ AND: [{ status: 'cancelado' }] });
  });
});

describe('AdminPedidosService.listar', () => {
  it('sem a tabela: responde que a migração falta, em vez de erro 500', async () => {
    const tabela = new Prisma.PrismaClientKnownRequestError('x', { code: 'P2021', clientVersion: 't' });
    const prisma: any = {
      pedido: {
        count: jest.fn(async () => {
          throw tabela;
        }),
        findMany: jest.fn(async () => []),
        groupBy: jest.fn(async () => []),
      },
    };
    const pedidos: any = { sincronizarPendentesSeVencido: jest.fn(async () => null) };
    const s = new AdminPedidosService(prisma, pedidos, {} as any, {} as any);
    const r: any = await s.listar({});
    expect(r).toMatchObject({ disponivel: false, total: 0 });
    expect(r.motivo).toMatch(/migration-pedido\.sql/);
    expect(pedidos.sincronizarPendentesSeVencido).toHaveBeenCalled();
  });
});

describe('AdminPedidosService — documentos do pedido', () => {
  const pedido = { id: 12, coletaId: 42, compradorId: 9, iniciadoEm: d('2026-10-20T10:00:00Z'), encerradoEm: null };
  const montar = (doc: any) => {
    const prisma: any = {
      pedido: { findUnique: jest.fn(async () => pedido) },
      documento: { findUnique: jest.fn(async () => doc) },
    };
    return new AdminPedidosService(prisma, {} as any, {} as any, {} as any);
  };
  const doc = (extra: any = {}) => ({
    id: 31,
    coletaId: 42,
    tipo: 'nfe',
    situacao: 'emitido',
    simulado: true,
    aviso: 'SIMULACAO',
    numero: '1043',
    chaveAcesso: '3'.repeat(44),
    codigoBarras: null,
    contentType: 'application/xml',
    conteudo: '<nfe/>',
    pagamento: { compradorId: 9, criadoEm: d('2026-10-20T12:00:00Z') },
    ...extra,
  });

  it('serve o arquivo do pedido, com o aviso de simulação junto', async () => {
    const r = await montar(doc()).conteudoDoDocumento(12, 31);
    expect(r).toMatchObject({ pedido: 'PED-000012', nomeArquivo: `${'3'.repeat(44)}-nfe.xml`, simulado: true, conteudo: '<nfe/>' });
  });

  it('documento de outra compra da mesma coleta não sai pelo pedido', async () => {
    const outro = doc({ pagamento: { compradorId: 5, criadoEm: d('2026-10-21T12:00:00Z') } });
    await expect(montar(outro).conteudoDoDocumento(12, 31)).rejects.toBeInstanceOf(NotFoundException);
  });

  it('documento sem conteúdo diz que a emissão não produziu arquivo', async () => {
    await expect(montar(doc({ conteudo: null })).conteudoDoDocumento(12, 31)).rejects.toThrow('não tem conteúdo');
  });
});

describe('middleware: o pedido anda depois de cada escrita do fluxo', () => {
  const executar = (url: string, metodo: string, status: number) => {
    const pedidos: any = { aposRequisicao: jest.fn(async () => undefined) };
    const middleware = criarMiddlewareMetricas({ registrarRequisicao: jest.fn() } as any, undefined, pedidos);
    const res: any = new EventEmitter();
    res.statusCode = status;
    middleware({ originalUrl: url, method: metodo, headers: {} } as any, res, jest.fn());
    res.emit('finish');
    return pedidos.aposRequisicao;
  };

  it('escrita bem-sucedida numa coleta sincroniza o pedido, com a descrição da etapa', () => {
    const chamada = executar('/api/compras/42/desistir', 'PATCH', 200);
    expect(chamada).toHaveBeenCalledWith('coleta', 42, 'Comprador desistiu da compra');
  });

  it('pagamento chega pelo id do pagamento', () => {
    expect(executar('/api/pagamentos/7/confirmar-simulado', 'POST', 201)).toHaveBeenCalledWith(
      'pagamento',
      7,
      'Pagamento processado',
    );
  });

  it('leitura, erro e o próprio painel não disparam nada', () => {
    expect(executar('/api/coletas/42', 'GET', 200)).not.toHaveBeenCalled();
    expect(executar('/api/compras/42/desistir', 'PATCH', 400)).not.toHaveBeenCalled();
    expect(executar('/api/admin/contas/7/papeis', 'PATCH', 200)).not.toHaveBeenCalled();
  });
});
