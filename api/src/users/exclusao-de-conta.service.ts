import {
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { randomBytes } from 'crypto';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service';
import {
  AuditoriaService,
  mascararEmail,
  type OrigemRequisicao,
} from '../auditoria/auditoria.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';
import { extrairRoles } from '../auth/roles';
import { PAPEL_ADMIN } from '../admin/papel-admin';

/** Nome da entidade na trilha: uma linha por tentativa de excluir a conta. */
const ENTIDADE_DA_TENTATIVA = 'exclusao_de_conta';

/** Senha errada demais, em pouco tempo: a rota deixa de responder. */
const TENTATIVAS_PERMITIDAS = 5;
const JANELA_DAS_TENTATIVAS_MS = 15 * 60_000;

/** Coleta nestes estados tem outra pessoa dependendo do que foi combinado. */
const COLETA_EM_ANDAMENTO = ['negociando', 'agendada', 'em_transito'] as const;

export const NOME_DO_USUARIO_REMOVIDO = 'Usuário removido';

/**
 * Exclusão da conta de quem está logado (`DELETE /users/me`).
 *
 * ANONIMIZA, NUNCA APAGA A LINHA. Quase toda chave estrangeira que aponta
 * para `usuario` é ON DELETE CASCADE (coletas, pagamentos, transações,
 * pedidos, avaliações): um `DELETE` aqui levaria junto o histórico financeiro
 * e os documentos fiscais, que a lei manda guardar, e a contraparte perderia a
 * própria compra. Em vez disso a pessoa é desligada dos dados:
 *
 * - SAI: nome, e-mail, CPF/CNPJ, telefone, endereço, coordenadas, foto,
 *   texto "sobre", datas pessoais, certificados, documentos do perfil,
 *   preferências, senha (vira um hash que ninguém conhece), notificações,
 *   sessões, controle de leitura das conversas, bloqueios (dos dois lados) e
 *   o IP/navegador dos consentimentos.
 * - FICA, ligado a um cadastro que agora se chama "Usuário removido": coletas,
 *   negociações, pagamentos, transações, pedidos e documentos (obrigação
 *   legal e direito da contraparte), mensagens do chat (são o combinado das
 *   duas partes), avaliações, a trilha de auditoria e o registro de acessos.
 *   A empresa vinculada também fica: é uma pessoa jurídica, com outros
 *   usuários possíveis.
 *
 * ISTO É DECISÃO JURÍDICA ENTREGUE COMO PADRÃO. O texto da política de
 * privacidade publicada precisa dizer exatamente isto (a seção de exclusão em
 * mobile/docs/lojas/politica-de-privacidade.md está marcada "A CONFIRMAR").
 * Se a política mandar diferente, muda-se aqui, e `APP_RECURSOS_DESLIGADOS=
 * exclusaoDeConta` tira o recurso do aplicativo enquanto isso.
 *
 * NÃO EXCLUI (409) enquanto houver compra, venda ou entrega em andamento,
 * dinheiro em custódia ou rota em andamento: a outra parte está esperando, e
 * o pagamento retido não tem para onde ir. Anúncios ainda sem comprador são
 * cancelados junto, como o próprio vendedor faria.
 *
 * A senha errada responde 403, e NUNCA 401: o aplicativo lê 401 como sessão
 * vencida e desloga a pessoa. Depois de 5 senhas erradas em 15 minutos a rota
 * responde 429. Os tokens já emitidos deixam de valer no mesmo instante,
 * porque a JwtStrategy confere `ativo` no banco a cada requisição.
 */
@Injectable()
export class ExclusaoDeContaService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly auditoria: AuditoriaService,
    private readonly bloqueios: BloqueiosService,
  ) {}

  async excluir(
    usuarioId: number,
    senha: string,
    origem?: OrigemRequisicao,
    agora: Date = new Date(),
  ): Promise<void> {
    const usuario = await this.prisma.usuario.findUnique({
      where: { id: usuarioId },
      select: { id: true, email: true, senhaHash: true, ativo: true, roles: true },
    });
    if (!usuario || !usuario.ativo) {
      throw new UnauthorizedException('Usuário não encontrado ou inativo');
    }

    await this.limitarTentativas(usuarioId, agora);

    // A conferência da senha vem ANTES de qualquer resposta que dependa da
    // conta (administrador, pendências): senão a rota viraria um jeito de
    // sondar a conta de quem só tem o token.
    const confere = await bcrypt.compare(senha, usuario.senhaHash);
    if (!confere) {
      await this.auditoria.registrar({
        usuarioId,
        acao: 'deletar',
        entidade: ENTIDADE_DA_TENTATIVA,
        entidadeId: usuarioId,
        dadosDepois: { resultado: 'senha_incorreta' },
        ...origem,
      });
      // Texto fixo: a senha recebida nunca entra em mensagem nem em log.
      throw new ForbiddenException('Senha incorreta');
    }

    if (extrairRoles(usuario.roles).includes(PAPEL_ADMIN)) {
      throw new ConflictException(
        'Contas de administração não são excluídas por aqui. Peça a outro administrador para retirar o acesso antes.',
      );
    }

    const pendencias = await this.pendencias(usuarioId);
    if (pendencias.length > 0) {
      throw new ConflictException(
        `Antes de excluir a conta, conclua ou cancele: ${pendencias.join('; ')}.`,
      );
    }

    // Um hash de uma senha que ninguém conhece: a coluna é NOT NULL, e vazio
    // ou fixo deixaria a conta anonimizada acessível.
    const senhaInutilizavel = await bcrypt.hash(
      randomBytes(32).toString('hex'),
      10,
    );
    const comBloqueio = await this.bloqueios.disponivel();

    await this.prisma.$transaction(async (tx) => {
      await tx.usuario.update({
        where: { id: usuarioId },
        data: {
          nomeCompleto: NOME_DO_USUARIO_REMOVIDO,
          // Único e inválido de propósito: libera o e-mail para um novo
          // cadastro, e `.invalid` nunca recebe mensagem.
          email: `excluido-${usuarioId}@excluido.rotaverde.invalid`,
          senhaHash: senhaInutilizavel,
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
          certificados: [],
          documentos: [],
          preferencias: {},
          ativo: false,
          deletadoEm: agora,
        },
      });

      // Anúncio sem comprador some do mercado, como se o vendedor o tivesse
      // cancelado (mesmos campos de PATCH /coletas/:id/status, ação cancel).
      await tx.coleta.updateMany({
        where: { geradorId: usuarioId, status: 'disponivel' },
        data: {
          status: 'cancelada',
          canceladaEm: agora,
          motivoCancelamento: 'Conta do vendedor excluída',
        },
      });

      // Pedido de frete em aberto não pode ficar esperando quem não existe.
      await tx.propostaTransporte.updateMany({
        where: {
          status: 'pendente',
          OR: [{ transportadoraId: usuarioId }, { solicitanteId: usuarioId }],
        },
        data: { status: 'expirada', respondidaEm: agora },
      });

      await tx.notificacao.deleteMany({ where: { usuarioId } });
      await tx.conversaLeitura.deleteMany({ where: { usuarioId } });
      await tx.sessao.deleteMany({ where: { usuarioId } });
      await tx.consentimentoLgpd.updateMany({
        where: { usuarioId },
        data: { ipAddress: null, userAgent: null },
      });

      if (comBloqueio) {
        await tx.bloqueioUsuario.deleteMany({
          where: {
            OR: [{ bloqueadorId: usuarioId }, { bloqueadoId: usuarioId }],
          },
        });
      }
    });

    await this.auditoria.registrar({
      usuarioId,
      acao: 'deletar',
      entidade: 'usuario',
      entidadeId: usuarioId,
      dadosAntes: { email: mascararEmail(usuario.email) },
      dadosDepois: {
        anonimizado: true,
        motivo: 'exclusão pedida pela própria pessoa',
      },
      ...origem,
    });
  }

  /**
   * Quantas senhas erradas esta conta teve na janela. Conta as linhas da
   * trilha, e não um contador em memória, para valer entre reinícios e entre
   * instâncias.
   */
  private async limitarTentativas(usuarioId: number, agora: Date) {
    const falhas = await this.prisma.logAuditoria.count({
      where: {
        entidade: ENTIDADE_DA_TENTATIVA,
        entidadeId: usuarioId,
        criadoEm: { gte: new Date(agora.getTime() - JANELA_DAS_TENTATIVAS_MS) },
      },
    });
    if (falhas >= TENTATIVAS_PERMITIDAS) {
      throw new HttpException(
        'Muitas tentativas com senha incorreta. Aguarde alguns minutos e tente de novo.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
  }

  /** O que impede a exclusão, em frases prontas para a tela. */
  private async pendencias(usuarioId: number): Promise<string[]> {
    const [coletas, custodia, rotas] = await Promise.all([
      this.prisma.coleta.count({
        where: {
          status: { in: [...COLETA_EM_ANDAMENTO] },
          OR: [
            { geradorId: usuarioId },
            { compradorId: usuarioId },
            { transportadoraId: usuarioId },
          ],
        },
      }),
      this.prisma.pagamento.count({
        where: {
          situacao: 'em_custodia',
          OR: [{ compradorId: usuarioId }, { vendedorId: usuarioId }],
        },
      }),
      this.prisma.rota.count({
        where: {
          status: 'em_andamento',
          OR: [{ cooperadoId: usuarioId }, { coordenadorId: usuarioId }],
        },
      }),
    ]);

    const frases: string[] = [];
    if (coletas > 0) {
      frases.push(
        `${coletas} ${coletas === 1 ? 'compra, venda ou entrega em andamento' : 'compras, vendas ou entregas em andamento'}`,
      );
    }
    if (custodia > 0) {
      frases.push(
        `${custodia} ${custodia === 1 ? 'pagamento retido em custódia' : 'pagamentos retidos em custódia'}`,
      );
    }
    if (rotas > 0) {
      frases.push(`${rotas} ${rotas === 1 ? 'rota em andamento' : 'rotas em andamento'}`);
    }
    return frases;
  }
}
