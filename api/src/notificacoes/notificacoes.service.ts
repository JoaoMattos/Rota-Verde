import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { categoriaDoTipo, categoriaEstaLigada } from './categorias-notificacao';

@Injectable()
export class NotificacoesService {
  private readonly logger = new Logger(NotificacoesService.name);

  constructor(private readonly prisma: PrismaService) {}

  async findByUser(userId: number) {
    const notificacoes = await this.prisma.notificacao.findMany({
      where: { usuarioId: userId },
      orderBy: { criadoEm: 'desc' },
      take: 50,
    });

    const unreadCount = await this.prisma.notificacao.count({
      where: { usuarioId: userId, lida: false },
    });

    return {
      data: notificacoes,
      unreadCount,
    };
  }

  async markAllAsRead(userId: number) {
    const result = await this.prisma.notificacao.updateMany({
      where: { usuarioId: userId, lida: false },
      data: {
        lida: true,
        lidaEm: new Date(),
      },
    });

    return {
      message: 'Notificações marcadas como lidas',
      count: result.count,
    };
  }

  /**
   * Cria a notificacao SE o usuario nao tiver desligado a categoria dela.
   *
   * ESTE E O PONTO UNICO DE CRIACAO DE NOTIFICACAO DO PROJETO.
   *
   * Por que ele existe: o criterio de aceite da issue #31 diz que a
   * preferencia de notificacao tem de ser RESPEITADA. Quem cria notificacao e
   * o backend, em 30 chamadas espalhadas por quatro servicos (compras,
   * pagamentos, transporte, documentos). Consultar a preferencia em cada uma
   * das 30 seria trinta lugares para esquecer.
   *
   * O que os quatro servicos tinham era um metodo privado `criarNotificacao`
   * IDENTICO, copiado quatro vezes. Isso virou a vantagem: os quatro passaram
   * a delegar para este metodo, e as 30 chamadas nao foram tocadas. Quatro
   * edicoes pequenas em vez de trinta.
   *
   * NAO LANCA, NUNCA. Toda chamada acontece DEPOIS do efeito de negocio que a
   * motivou — o pagamento ja entrou em custodia, a proposta ja foi aceita, o
   * documento ja foi emitido. Uma excecao daqui subiria pela pilha e derrubaria
   * a resposta de uma operacao que ja aconteceu no banco, transformando "voce
   * nao foi avisado" em "sua compra falhou". O aviso e acessorio; o que ele
   * anuncia, nao.
   *
   * Isso vale inclusive para a leitura da preferencia: se a consulta ao usuario
   * falhar, o erro e registrado e o metodo retorna sem gravar. Nao ha como
   * "gravar mesmo assim" com seguranca, porque nao se sabe se o usuario
   * desligou a categoria — e insistir seria ignorar a preferencia dele, que e
   * exatamente o que este metodo existe para impedir.
   */
  async criarSeQuiser(
    usuarioId: number,
    tipo: string,
    titulo: string,
    mensagem: string,
    dados?: any,
  ): Promise<void> {
    try {
      const categoria = categoriaDoTipo(tipo);

      // Tipo fora do mapa: GRAVA.
      //
      // Acontece se alguem acrescentar um valor ao enum `NotificacaoTipo` e
      // esquecer a linha em categorias-notificacao.ts — o teste de
      // exaustividade pega isso antes do merge, mas a producao nao roda
      // testes. Entre perder um aviso e mostrar um aviso que o usuario
      // poderia ter silenciado, perder e pior.
      //
      // O warning e o que transforma o silencio em algo que da para achar
      // depois no log.
      if (!categoria) {
        this.logger.warn(
          `Tipo de notificação sem categoria: "${tipo}". ` +
            'Notificação criada assim mesmo. Acrescente o tipo em ' +
            'categorias-notificacao.ts.',
        );
        await this.gravar(usuarioId, tipo, titulo, mensagem, dados);
        return;
      }

      // `select` estreito de proposito: esta consulta roda em todo ponto de
      // criacao de notificacao, e trazer a linha inteira do usuario puxaria
      // junto `documentos` e `certificados`, que sao JSON e podem ser
      // grandes. Tambem evita carregar `senhaHash` para um lugar que nao tem
      // nada que fazer com ela.
      const usuario = await this.prisma.usuario.findUnique({
        where: { id: usuarioId },
        select: { preferencias: true },
      });

      // Usuario inexistente: nao grava. O `create` falharia na foreign key de
      // qualquer jeito, e aqui a falha e silenciosa em vez de virar excecao.
      if (!usuario) {
        return;
      }

      if (!categoriaEstaLigada(usuario.preferencias, categoria)) {
        return;
      }

      await this.gravar(usuarioId, tipo, titulo, mensagem, dados);
    } catch (erro) {
      // Sem `throw`. Ver o bloco de comentario do metodo.
      this.logger.error(
        `Falha ao criar notificação "${tipo}" para o usuário ${usuarioId}: ` +
          `${erro instanceof Error ? erro.message : String(erro)}`,
      );
    }
  }

  /**
   * A gravacao crua, sem consultar preferencia nenhuma.
   *
   * Privado de proposito: quem cria notificacao de fora deste servico usa
   * `criarSeQuiser`. Um metodo publico que ignora a preferencia seria um
   * atalho que alguem acabaria tomando, e o criterio de aceite iria junto.
   */
  private async gravar(
    usuarioId: number,
    tipo: string,
    titulo: string,
    mensagem: string,
    dados?: any,
  ): Promise<void> {
    await this.prisma.notificacao.create({
      data: {
        usuarioId,
        tipo: tipo as any,
        titulo,
        mensagem,
        dados: dados ?? null,
      },
    });
  }
}
