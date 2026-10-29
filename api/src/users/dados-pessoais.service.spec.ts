import { Test } from '@nestjs/testing';
import { HttpException, NotFoundException } from '@nestjs/common';
import { DadosPessoaisService } from './dados-pessoais.service';
import { PrismaService } from '../prisma/prisma.service';
import { AuditoriaService } from '../auditoria/auditoria.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';

/**
 * `GET /users/me/dados` — exportação dos dados pessoais (LGPD, portabilidade).
 *
 * O prisma é um dublê: estes testes fixam O QUE É PEDIDO ao banco (quais
 * colunas ficam de fora) e o que sai na resposta, que é onde um vazamento
 * aconteceria.
 */
describe('DadosPessoaisService', () => {
  const ID = 7;
  const AGORA = new Date('2026-10-29T12:00:00.000Z');

  const tabelas = [
    'coleta',
    'negociacao',
    'propostaTransporte',
    'mensagem',
    'pagamento',
    'transacao',
    'pedido',
    'documento',
    'avaliacao',
    'notificacao',
    'consentimentoLgpd',
    'logAuditoria',
    'bloqueioUsuario',
  ] as const;

  const prisma: any = {
    usuario: { findUnique: jest.fn() },
  };
  for (const t of tabelas) prisma[t] = { findMany: jest.fn() };
  prisma.logAuditoria.findFirst = jest.fn();

  const auditoria = { registrar: jest.fn() };
  const bloqueios = { disponivel: jest.fn() };

  let service: DadosPessoaisService;

  beforeEach(async () => {
    jest.resetAllMocks();
    prisma.usuario.findUnique.mockResolvedValue({
      id: ID,
      nomeCompleto: 'Carla Souza',
      email: 'carla@exemplo.com',
      ativo: true,
      preferencias: { notificacoes: { mensagem: false } },
      empresa: { id: 3, razaoSocial: 'Recicla Ltda' },
    });
    for (const t of tabelas) prisma[t].findMany.mockResolvedValue([]);
    prisma.logAuditoria.findFirst.mockResolvedValue(null);
    auditoria.registrar.mockResolvedValue(undefined);
    bloqueios.disponivel.mockResolvedValue(true);

    const mod = await Test.createTestingModule({
      providers: [
        DadosPessoaisService,
        { provide: PrismaService, useValue: prisma },
        { provide: AuditoriaService, useValue: auditoria },
        { provide: BloqueiosService, useValue: bloqueios },
      ],
    }).compile();
    service = mod.get(DadosPessoaisService);
  });

  it('devolve o retrato da conta com tudo o que o contrato lista', async () => {
    prisma.coleta.findMany.mockResolvedValue([{ id: 1 }, { id: 2 }]);
    prisma.mensagem.findMany.mockResolvedValue([{ id: 9, texto: 'oi' }]);

    const r = await service.exportar(ID, undefined, AGORA);

    expect(r).toMatchObject({
      versao: 1,
      geradoEm: '2026-10-29T12:00:00.000Z',
      conta: { id: ID, nomeCompleto: 'Carla Souza', email: 'carla@exemplo.com' },
      empresa: { razaoSocial: 'Recicla Ltda' },
      preferencias: { notificacoes: { mensagem: false } },
      coletas: [{ id: 1 }, { id: 2 }],
      mensagensEnviadas: [{ id: 9, texto: 'oi' }],
      truncado: [],
    });
    for (const chave of [
      'negociacoes',
      'propostasDeTransporte',
      'pagamentos',
      'transacoes',
      'pedidos',
      'documentos',
      'avaliacoesFeitas',
      'avaliacoesRecebidas',
      'notificacoes',
      'consentimentos',
      'acessos',
      'bloqueados',
    ]) {
      expect(r).toHaveProperty(chave);
    }
    // `preferencias` e `empresa` saem no nível de cima, não duplicados na conta.
    expect(r.conta).not.toHaveProperty('preferencias');
    expect(r.conta).not.toHaveProperty('empresa');
  });

  describe('o que fica de fora', () => {
    it('nunca pede o hash da senha', async () => {
      await service.exportar(ID, undefined, AGORA);

      expect(prisma.usuario.findUnique).toHaveBeenCalledWith(
        expect.objectContaining({ omit: { senhaHash: true } }),
      );
    });

    it('não pede fotos, conteúdo de anexo, XML de documento nem dados de Pix', async () => {
      await service.exportar(ID, undefined, AGORA);

      const coletas = prisma.coleta.findMany.mock.calls[0][0];
      expect(coletas.omit).toEqual({ fotos: true });
      expect(coletas.include.materiais).toEqual({ omit: { fotos: true } });
      // Da outra parte só o id e o nome.
      expect(coletas.include.comprador.select).toEqual({
        id: true,
        nomeCompleto: true,
      });

      const mensagens = prisma.mensagem.findMany.mock.calls[0][0];
      expect(mensagens.select).not.toHaveProperty('anexoConteudo');
      expect(mensagens.where).toEqual({ remetenteId: ID });

      expect(prisma.documento.findMany.mock.calls[0][0].omit).toEqual({
        conteudo: true,
      });
      expect(prisma.pagamento.findMany.mock.calls[0][0].omit).toEqual({
        pixCopiaECola: true,
        idExterno: true,
        autorizacao: true,
      });
    });

    it('das avaliações recebidas não sai quem avaliou', async () => {
      await service.exportar(ID, undefined, AGORA);

      const recebidas = prisma.avaliacao.findMany.mock.calls.find(
        ([arg]: any[]) => arg.where.avaliadoId === ID,
      )[0];
      expect(recebidas.select).not.toHaveProperty('avaliadorId');
    });

    it('lista, na própria resposta, o que não foi incluído', async () => {
      const r = await service.exportar(ID, undefined, AGORA);

      expect(r.naoIncluido.join(' ')).toContain('hash da senha');
      expect(r.naoIncluido.join(' ')).toContain('fotos');
    });
  });

  describe('limites', () => {
    it('conta que passa do teto recebe as mais recentes e a lista do que foi cortado', async () => {
      prisma.coleta.findMany.mockResolvedValue(
        Array.from({ length: 1000 }, (_, i) => ({ id: i })),
      );

      const r = await service.exportar(ID, undefined, AGORA);

      expect(r.truncado).toEqual(['coletas']);
      expect(prisma.coleta.findMany.mock.calls[0][0]).toMatchObject({
        take: 1000,
        orderBy: { id: 'desc' },
      });
    });

    it('uma exportação por minuto: a segunda recebe 429', async () => {
      prisma.logAuditoria.findFirst.mockResolvedValue({ id: 1 });

      const erro = await service.exportar(ID, undefined, AGORA).catch((e) => e);

      expect(erro).toBeInstanceOf(HttpException);
      expect(erro.getStatus()).toBe(429);
      expect(prisma.usuario.findUnique).not.toHaveBeenCalled();
      expect(prisma.logAuditoria.findFirst).toHaveBeenCalledWith({
        where: {
          usuarioId: ID,
          acao: 'exportar',
          entidade: 'usuario_dados',
          criadoEm: { gte: new Date(AGORA.getTime() - 60_000) },
        },
        select: { id: true },
      });
    });
  });

  it('conta inexistente ou inativa responde 404', async () => {
    prisma.usuario.findUnique.mockResolvedValue({ id: ID, ativo: false });

    await expect(service.exportar(ID, undefined, AGORA)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    expect(auditoria.registrar).not.toHaveBeenCalled();
  });

  it('a exportação fica na trilha só com as contagens, nunca com o conteúdo', async () => {
    prisma.mensagem.findMany.mockResolvedValue([
      { id: 1, texto: 'meu endereço é rua A, 10' },
    ]);

    await service.exportar(ID, { ip: '10.0.0.1', userAgent: 'RotaVerde/1.0' }, AGORA);

    expect(auditoria.registrar).toHaveBeenCalledWith(
      expect.objectContaining({
        usuarioId: ID,
        acao: 'exportar',
        entidade: 'usuario_dados',
        entidadeId: ID,
        ip: '10.0.0.1',
        dadosDepois: expect.objectContaining({
          contagens: expect.objectContaining({ mensagensEnviadas: 1 }),
        }),
      }),
    );
    expect(JSON.stringify(auditoria.registrar.mock.calls)).not.toContain(
      'rua A',
    );
  });

  it('só lê os bloqueios quando a tabela existe', async () => {
    bloqueios.disponivel.mockResolvedValue(false);

    const r = await service.exportar(ID, undefined, AGORA);

    expect(prisma.bloqueioUsuario.findMany).not.toHaveBeenCalled();
    expect(r.bloqueados).toEqual([]);
  });
});
