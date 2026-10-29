import {
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import {
  AuditoriaService,
  type OrigemRequisicao,
} from '../auditoria/auditoria.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';

/** Uma exportação por minuto por conta. */
const INTERVALO_ENTRE_EXPORTACOES_MS = 60_000;

/** Nome da entidade na trilha: cada exportação deixa uma linha. */
const ENTIDADE_DA_EXPORTACAO = 'usuario_dados';

/**
 * Teto de linhas por tipo de dado. A exportação é um retrato, não um backup:
 * conta que passou do teto recebe as MAIS RECENTES e a lista `truncado` diz
 * quais tipos foram cortados, para a pessoa pedir o restante ao suporte.
 */
const LIMITES = {
  coletas: 1000,
  negociacoes: 1000,
  propostasDeTransporte: 1000,
  mensagensEnviadas: 5000,
  pagamentos: 1000,
  transacoes: 1000,
  pedidos: 1000,
  documentos: 1000,
  avaliacoesFeitas: 1000,
  avaliacoesRecebidas: 1000,
  notificacoes: 1000,
  acessos: 200,
} as const;

/**
 * O que NÃO vai na exportação, ditado ao final do arquivo para ninguém achar
 * que faltou por engano.
 */
const NAO_INCLUIDO = [
  'hash da senha e qualquer token de acesso',
  'fotos dos anúncios e dos materiais (podem ser pedidas ao suporte)',
  'conteúdo das imagens anexadas às mensagens (o nome e o tipo vão)',
  'conteúdo (XML ou JSON) dos documentos fiscais, só o resumo de cada um',
  'código de cópia e cola do Pix, identificador externo e autorização dos pagamentos',
  'dados de outras pessoas, além do nome da outra parte de cada negociação',
];

/**
 * Exportação dos dados pessoais da conta (`GET /users/me/dados`).
 *
 * LGPD, art. 18, V: portabilidade. É o que o servidor guarda SOBRE a pessoa,
 * num JSON só: cadastro e empresa, coletas em que participa (com o nome da
 * outra parte), propostas, mensagens que escreveu, pagamentos, transações,
 * pedidos, resumo dos documentos, avaliações, notificações, consentimentos,
 * bloqueios e os últimos acessos.
 *
 * A resposta é montada com `select`/`omit` explícitos para não vazar nada que
 * não seja da pessoa, e o que fica de fora está listado em `naoIncluido`. Cada
 * exportação vira uma linha na trilha (só as contagens, nunca o conteúdo), e é
 * essa linha que sustenta o limite de uma por minuto.
 */
@Injectable()
export class DadosPessoaisService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly auditoria: AuditoriaService,
    private readonly bloqueios: BloqueiosService,
  ) {}

  async exportar(
    usuarioId: number,
    origem?: OrigemRequisicao,
    agora: Date = new Date(),
  ) {
    await this.limitarFrequencia(usuarioId, agora);

    const usuario = await this.prisma.usuario.findUnique({
      where: { id: usuarioId },
      omit: { senhaHash: true },
      include: { empresa: true },
    });
    if (!usuario || !usuario.ativo) {
      throw new NotFoundException('Usuário não encontrado');
    }

    const participante = [
      { geradorId: usuarioId },
      { compradorId: usuarioId },
      { transportadoraId: usuarioId },
    ];
    const compraOuVenda = [{ compradorId: usuarioId }, { vendedorId: usuarioId }];
    const maisRecentes = { id: 'desc' as const };
    const comBloqueio = await this.bloqueios.disponivel();

    const [
      coletas,
      negociacoes,
      propostasDeTransporte,
      mensagensEnviadas,
      pagamentos,
      transacoes,
      pedidos,
      documentos,
      avaliacoesFeitas,
      avaliacoesRecebidas,
      notificacoes,
      consentimentos,
      acessos,
      bloqueados,
    ] = await Promise.all([
      this.prisma.coleta.findMany({
        where: { OR: participante },
        omit: { fotos: true },
        include: {
          materiais: { omit: { fotos: true } },
          gerador: { select: { id: true, nomeCompleto: true } },
          comprador: { select: { id: true, nomeCompleto: true } },
          transportadora: { select: { id: true, nomeCompleto: true } },
        },
        orderBy: maisRecentes,
        take: LIMITES.coletas,
      }),
      this.prisma.negociacao.findMany({
        where: { proponenteId: usuarioId },
        orderBy: maisRecentes,
        take: LIMITES.negociacoes,
      }),
      this.prisma.propostaTransporte.findMany({
        where: {
          OR: [{ transportadoraId: usuarioId }, { solicitanteId: usuarioId }],
        },
        orderBy: maisRecentes,
        take: LIMITES.propostasDeTransporte,
      }),
      this.prisma.mensagem.findMany({
        where: { remetenteId: usuarioId },
        select: {
          id: true,
          coletaId: true,
          texto: true,
          anexoTipo: true,
          anexoNome: true,
          criadoEm: true,
        },
        orderBy: maisRecentes,
        take: LIMITES.mensagensEnviadas,
      }),
      this.prisma.pagamento.findMany({
        where: { OR: compraOuVenda },
        omit: { pixCopiaECola: true, idExterno: true, autorizacao: true },
        orderBy: maisRecentes,
        take: LIMITES.pagamentos,
      }),
      this.prisma.transacao.findMany({
        where: {
          OR: [
            { compradorId: usuarioId },
            { vendedorId: usuarioId },
            { transportadoraId: usuarioId },
          ],
        },
        orderBy: maisRecentes,
        take: LIMITES.transacoes,
      }),
      this.prisma.pedido.findMany({
        where: { OR: compraOuVenda },
        orderBy: maisRecentes,
        take: LIMITES.pedidos,
      }),
      this.prisma.documento.findMany({
        where: { coleta: { OR: participante } },
        omit: { conteudo: true },
        orderBy: maisRecentes,
        take: LIMITES.documentos,
      }),
      this.prisma.avaliacao.findMany({
        where: { avaliadorId: usuarioId },
        select: {
          id: true,
          coletaId: true,
          avaliadoId: true,
          nota: true,
          comentario: true,
          criadoEm: true,
        },
        orderBy: maisRecentes,
        take: LIMITES.avaliacoesFeitas,
      }),
      // Quem avaliou fica de fora: é dado de outra pessoa.
      this.prisma.avaliacao.findMany({
        where: { avaliadoId: usuarioId },
        select: { id: true, coletaId: true, nota: true, comentario: true, criadoEm: true },
        orderBy: maisRecentes,
        take: LIMITES.avaliacoesRecebidas,
      }),
      this.prisma.notificacao.findMany({
        where: { usuarioId },
        orderBy: maisRecentes,
        take: LIMITES.notificacoes,
      }),
      this.prisma.consentimentoLgpd.findMany({
        where: { usuarioId },
        orderBy: { id: 'asc' },
      }),
      this.prisma.logAuditoria.findMany({
        where: { usuarioId },
        select: {
          acao: true,
          entidade: true,
          entidadeId: true,
          ipAddress: true,
          userAgent: true,
          criadoEm: true,
        },
        orderBy: maisRecentes,
        take: LIMITES.acessos,
      }),
      comBloqueio
        ? this.prisma.bloqueioUsuario.findMany({
            where: { bloqueadorId: usuarioId },
            select: { bloqueadoId: true, coletaId: true, criadoEm: true },
            orderBy: maisRecentes,
          })
        : Promise.resolve([]),
    ]);

    const { empresa, preferencias, ...conta } = usuario;

    const tabelas = {
      coletas,
      negociacoes,
      propostasDeTransporte,
      mensagensEnviadas,
      pagamentos,
      transacoes,
      pedidos,
      documentos,
      avaliacoesFeitas,
      avaliacoesRecebidas,
      notificacoes,
      acessos,
    };
    const truncado = (Object.keys(tabelas) as (keyof typeof tabelas)[]).filter(
      (nome) => tabelas[nome].length >= LIMITES[nome],
    );

    const contagens = {
      ...Object.fromEntries(
        Object.entries(tabelas).map(([nome, linhas]) => [nome, linhas.length]),
      ),
      consentimentos: consentimentos.length,
      bloqueados: bloqueados.length,
    };

    await this.auditoria.registrar({
      usuarioId,
      acao: 'exportar',
      entidade: ENTIDADE_DA_EXPORTACAO,
      entidadeId: usuarioId,
      dadosDepois: { contagens, truncado },
      ...origem,
    });

    return {
      versao: 1,
      geradoEm: agora.toISOString(),
      conta,
      empresa,
      preferencias,
      consentimentos,
      ...tabelas,
      bloqueados,
      truncado,
      naoIncluido: NAO_INCLUIDO,
    };
  }

  private async limitarFrequencia(usuarioId: number, agora: Date) {
    const recente = await this.prisma.logAuditoria.findFirst({
      where: {
        usuarioId,
        acao: 'exportar',
        entidade: ENTIDADE_DA_EXPORTACAO,
        criadoEm: {
          gte: new Date(agora.getTime() - INTERVALO_ENTRE_EXPORTACOES_MS),
        },
      },
      select: { id: true },
    });
    if (recente) {
      throw new HttpException(
        'Você acabou de exportar os dados. Aguarde um minuto para pedir de novo.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
  }
}
