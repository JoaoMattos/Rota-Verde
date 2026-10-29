import { Test } from '@nestjs/testing';
import {
  ConflictException,
  ForbiddenException,
  HttpException,
  UnauthorizedException,
} from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import {
  ExclusaoDeContaService,
  NOME_DO_USUARIO_REMOVIDO,
} from './exclusao-de-conta.service';
import { UsersController } from './users.controller';
import { PrismaService } from '../prisma/prisma.service';
import { AuditoriaService } from '../auditoria/auditoria.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';

/**
 * `DELETE /users/me`.
 *
 * O bcrypt aqui é o DE VERDADE (custo 4 para não demorar): a rota existe por
 * causa da conferência da senha, e um dublê provaria só que o serviço chamou
 * uma função.
 */
describe('ExclusaoDeContaService', () => {
  const ID = 7;
  const SENHA = 'Certa@123';
  const AGORA = new Date('2026-10-29T12:00:00.000Z');

  let senhaHash: string;
  let usuario: any;

  const tx = {
    usuario: { update: jest.fn() },
    coleta: { updateMany: jest.fn() },
    propostaTransporte: { updateMany: jest.fn() },
    notificacao: { deleteMany: jest.fn() },
    conversaLeitura: { deleteMany: jest.fn() },
    sessao: { deleteMany: jest.fn() },
    consentimentoLgpd: { updateMany: jest.fn() },
    bloqueioUsuario: { deleteMany: jest.fn() },
  };
  const prisma = {
    usuario: { findUnique: jest.fn(), delete: jest.fn() },
    logAuditoria: { count: jest.fn() },
    coleta: { count: jest.fn() },
    pagamento: { count: jest.fn() },
    rota: { count: jest.fn() },
    $transaction: jest.fn(),
  };
  const auditoria = { registrar: jest.fn() };
  const bloqueios = { disponivel: jest.fn() };

  let service: ExclusaoDeContaService;

  beforeAll(async () => {
    senhaHash = await bcrypt.hash(SENHA, 4);
  });

  beforeEach(async () => {
    jest.resetAllMocks();
    usuario = {
      id: ID,
      email: 'carla.souza@gmail.com',
      senhaHash,
      ativo: true,
      roles: JSON.stringify(['gerador']),
    };
    prisma.usuario.findUnique.mockImplementation(async () => usuario);
    prisma.logAuditoria.count.mockResolvedValue(0);
    prisma.coleta.count.mockResolvedValue(0);
    prisma.pagamento.count.mockResolvedValue(0);
    prisma.rota.count.mockResolvedValue(0);
    prisma.$transaction.mockImplementation(async (fn: any) => fn(tx));
    auditoria.registrar.mockResolvedValue(undefined);
    bloqueios.disponivel.mockResolvedValue(true);

    const mod = await Test.createTestingModule({
      providers: [
        ExclusaoDeContaService,
        { provide: PrismaService, useValue: prisma },
        { provide: AuditoriaService, useValue: auditoria },
        { provide: BloqueiosService, useValue: bloqueios },
      ],
    }).compile();
    service = mod.get(ExclusaoDeContaService);
  });

  describe('quem pode excluir', () => {
    it.each([
      ['a conta não existe', null],
      ['a conta já está inativa', { id: ID, ativo: false, senhaHash }],
    ])('recusa quando %s (401)', async (_caso, conta) => {
      usuario = conta;
      await expect(service.excluir(ID, SENHA)).rejects.toBeInstanceOf(
        UnauthorizedException,
      );
      expect(prisma.$transaction).not.toHaveBeenCalled();
    });

    it('senha errada responde 403 — nunca 401, que o aplicativo lê como sessão vencida', async () => {
      const erro = await service.excluir(ID, 'errada').catch((e) => e);

      expect(erro).toBeInstanceOf(ForbiddenException);
      expect(erro).not.toBeInstanceOf(UnauthorizedException);
      expect(erro.message).toBe('Senha incorreta');
      expect(prisma.$transaction).not.toHaveBeenCalled();
    });

    it('a senha errada fica na trilha, sem a senha', async () => {
      await service.excluir(ID, 'errada').catch(() => undefined);

      expect(auditoria.registrar).toHaveBeenCalledWith(
        expect.objectContaining({
          usuarioId: ID,
          entidade: 'exclusao_de_conta',
          entidadeId: ID,
          dadosDepois: { resultado: 'senha_incorreta' },
        }),
      );
      expect(JSON.stringify(auditoria.registrar.mock.calls)).not.toContain(
        'errada',
      );
    });

    it('depois de 5 senhas erradas na janela responde 429, sem nem comparar a senha', async () => {
      prisma.logAuditoria.count.mockResolvedValue(5);

      const erro = await service.excluir(ID, SENHA, undefined, AGORA).catch(
        (e) => e,
      );

      expect(erro).toBeInstanceOf(HttpException);
      expect(erro.getStatus()).toBe(429);
      expect(prisma.$transaction).not.toHaveBeenCalled();
      expect(auditoria.registrar).not.toHaveBeenCalled();
      // A janela é de 15 minutos e conta só as tentativas desta conta.
      expect(prisma.logAuditoria.count).toHaveBeenCalledWith({
        where: {
          entidade: 'exclusao_de_conta',
          entidadeId: ID,
          criadoEm: { gte: new Date(AGORA.getTime() - 15 * 60_000) },
        },
      });
    });

    it('4 tentativas anteriores ainda deixam tentar', async () => {
      prisma.logAuditoria.count.mockResolvedValue(4);
      await expect(
        service.excluir(ID, SENHA, undefined, AGORA),
      ).resolves.toBeUndefined();
    });

    it('conta de administração não é excluída por aqui (409), mas só depois de a senha conferir', async () => {
      usuario.roles = JSON.stringify(['gerador', 'admin']);

      await expect(service.excluir(ID, SENHA)).rejects.toBeInstanceOf(
        ConflictException,
      );
      // Com a senha errada a resposta é a mesma de qualquer conta: não revela
      // que esta é de administração.
      await expect(service.excluir(ID, 'errada')).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });
  });

  describe('o que impede a exclusão (409)', () => {
    it('compra, venda ou entrega em andamento, em qualquer papel', async () => {
      prisma.coleta.count.mockResolvedValue(2);

      const erro = await service.excluir(ID, SENHA).catch((e) => e);

      expect(erro).toBeInstanceOf(ConflictException);
      expect(erro.message).toContain(
        '2 compras, vendas ou entregas em andamento',
      );
      expect(prisma.$transaction).not.toHaveBeenCalled();
      expect(prisma.coleta.count).toHaveBeenCalledWith({
        where: {
          status: { in: ['negociando', 'agendada', 'em_transito'] },
          OR: [
            { geradorId: ID },
            { compradorId: ID },
            { transportadoraId: ID },
          ],
        },
      });
    });

    it('dinheiro em custódia e rota em andamento, no singular e no plural', async () => {
      prisma.pagamento.count.mockResolvedValue(1);
      prisma.rota.count.mockResolvedValue(3);

      const erro = await service.excluir(ID, SENHA).catch((e) => e);

      expect(erro.message).toContain('1 pagamento retido em custódia');
      expect(erro.message).toContain('3 rotas em andamento');
      expect(prisma.pagamento.count).toHaveBeenCalledWith({
        where: {
          situacao: 'em_custodia',
          OR: [{ compradorId: ID }, { vendedorId: ID }],
        },
      });
    });
  });

  describe('a exclusão (anonimização)', () => {
    it('desliga a pessoa dos dados, sem apagar a linha', async () => {
      await service.excluir(ID, SENHA, undefined, AGORA);

      // Apagar a linha levaria junto, em cascata, coletas, pagamentos,
      // transações e pedidos: o histórico financeiro e fiscal.
      expect(prisma.usuario.delete).not.toHaveBeenCalled();

      const { where, data } = tx.usuario.update.mock.calls[0][0];
      expect(where).toEqual({ id: ID });
      expect(data).toMatchObject({
        nomeCompleto: NOME_DO_USUARIO_REMOVIDO,
        email: `excluido-${ID}@excluido.rotaverde.invalid`,
        cpf: null,
        cnpj: null,
        telefone: null,
        endereco: null,
        cep: null,
        numero: null,
        complemento: null,
        cidade: null,
        estado: null,
        latitude: null,
        longitude: null,
        avatarUrl: null,
        sobre: null,
        fundadaEm: null,
        ativo: false,
        deletadoEm: AGORA,
      });
    });

    it('troca a senha por um hash que ninguém conhece', async () => {
      await service.excluir(ID, SENHA, undefined, AGORA);

      const { data } = tx.usuario.update.mock.calls[0][0];
      expect(data.senhaHash).toMatch(/^\$2[aby]\$/);
      expect(data.senhaHash).not.toBe(senhaHash);
      await expect(bcrypt.compare(SENHA, data.senhaHash)).resolves.toBe(false);
    });

    it('cancela os anúncios sem comprador, como o vendedor faria', async () => {
      await service.excluir(ID, SENHA, undefined, AGORA);

      expect(tx.coleta.updateMany).toHaveBeenCalledWith({
        where: { geradorId: ID, status: 'disponivel' },
        data: {
          status: 'cancelada',
          canceladaEm: AGORA,
          motivoCancelamento: 'Conta do vendedor excluída',
        },
      });
    });

    it('expira os pedidos de frete em aberto e apaga o que é só da pessoa', async () => {
      await service.excluir(ID, SENHA, undefined, AGORA);

      expect(tx.propostaTransporte.updateMany).toHaveBeenCalledWith({
        where: {
          status: 'pendente',
          OR: [{ transportadoraId: ID }, { solicitanteId: ID }],
        },
        data: { status: 'expirada', respondidaEm: AGORA },
      });
      expect(tx.notificacao.deleteMany).toHaveBeenCalledWith({
        where: { usuarioId: ID },
      });
      expect(tx.conversaLeitura.deleteMany).toHaveBeenCalledWith({
        where: { usuarioId: ID },
      });
      expect(tx.sessao.deleteMany).toHaveBeenCalledWith({
        where: { usuarioId: ID },
      });
    });

    it('guarda a prova do consentimento, mas sem IP nem navegador', async () => {
      await service.excluir(ID, SENHA, undefined, AGORA);

      expect(tx.consentimentoLgpd.updateMany).toHaveBeenCalledWith({
        where: { usuarioId: ID },
        data: { ipAddress: null, userAgent: null },
      });
    });

    it('remove os bloqueios dos dois lados quando a tabela existe', async () => {
      await service.excluir(ID, SENHA, undefined, AGORA);

      expect(tx.bloqueioUsuario.deleteMany).toHaveBeenCalledWith({
        where: { OR: [{ bloqueadorId: ID }, { bloqueadoId: ID }] },
      });
    });

    it('não toca na tabela de bloqueios quando ela não existe (a transação inteira cairia)', async () => {
      bloqueios.disponivel.mockResolvedValue(false);

      await expect(
        service.excluir(ID, SENHA, undefined, AGORA),
      ).resolves.toBeUndefined();
      expect(tx.bloqueioUsuario.deleteMany).not.toHaveBeenCalled();
    });

    it('deixa na trilha, com o e-mail mascarado e sem a senha', async () => {
      await service.excluir(ID, SENHA, {
        ip: '10.0.0.1',
        userAgent: 'RotaVerde/1.0',
      });

      expect(auditoria.registrar).toHaveBeenCalledWith(
        expect.objectContaining({
          usuarioId: ID,
          acao: 'deletar',
          entidade: 'usuario',
          entidadeId: ID,
          dadosAntes: { email: 'c***@gmail.com' },
          ip: '10.0.0.1',
        }),
      );
      const tudo = JSON.stringify(auditoria.registrar.mock.calls);
      expect(tudo).not.toContain(SENHA);
      expect(tudo).not.toContain('carla.souza');
    });

    it('se a transação falhar nada é dito como concluído', async () => {
      prisma.$transaction.mockRejectedValue(new Error('caiu'));

      await expect(service.excluir(ID, SENHA)).rejects.toThrow('caiu');
      expect(auditoria.registrar).not.toHaveBeenCalled();
    });
  });

  describe('UsersController', () => {
    it('DELETE /users/me responde 204 e exige login', () => {
      expect(
        Reflect.getMetadata(
          '__httpCode__',
          UsersController.prototype.excluirMinhaConta,
        ),
      ).toBe(204);
      expect(
        Reflect.getMetadata(
          '__guards__',
          UsersController.prototype.excluirMinhaConta,
        ),
      ).toEqual(expect.arrayContaining([JwtAuthGuard]));
    });

    it('GET /users/me/dados exige login e não é guardado em cache', () => {
      expect(
        Reflect.getMetadata(
          '__guards__',
          UsersController.prototype.meusDados,
        ),
      ).toEqual(expect.arrayContaining([JwtAuthGuard]));
      expect(
        Reflect.getMetadata(
          '__headers__',
          UsersController.prototype.meusDados,
        ),
      ).toEqual(
        expect.arrayContaining([{ name: 'Cache-Control', value: 'no-store' }]),
      );
    });
  });
});
