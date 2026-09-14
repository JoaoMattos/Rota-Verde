import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import type { Prisma } from '@prisma/client';

/**
 * Papel de quem aparece na lista lateral. 'participante' existe para quem
 * escreveu na conversa e depois perdeu o vínculo com a coleta — ver
 * coletaDoParticipante.
 */
type PapelConversa =
  | 'gerador'
  | 'comprador'
  | 'transportadora'
  | 'participante';

// A lista lateral é para conversar, não para arquivo morto: passar disso é
// rolagem que ninguém lê.
const LIMITE_CONVERSAS = 100;

// Só o que a lista lateral desenha de cada parte. Buscar o usuário inteiro
// traria e-mail e telefone para uma tela que não mostra nenhum dos dois.
const SELECAO_PARTE = { id: true, nomeCompleto: true, avatarUrl: true };

@Injectable()
export class MensagensService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Carrega a coleta garantindo que o usuário participa dela.
   *
   * O chat trata de negociação comercial entre partes identificadas. Sem esta
   * verificação, qualquer autenticado lia e escrevia em qualquer conversa.
   */
  private async coletaDoParticipante(coletaId: number, usuarioId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    const participantes = [
      coleta.geradorId,
      coleta.compradorId,
      coleta.transportadoraId,
    ].filter((p): p is number => p !== null);

    if (!participantes.includes(usuarioId)) {
      // Quando a compra é desfeita o compradorId volta a null. Sem esta
      // segunda chance, quem já tinha combinado horário e detalhe de carga
      // perderia o acesso ao que foi dito.
      const jaEscreveu = await this.prisma.mensagem.count({
        where: { coletaId, remetenteId: usuarioId },
      });

      if (jaEscreveu === 0) {
        throw new ForbiddenException(
          'Apenas os participantes da coleta têm acesso a esta conversa',
        );
      }
    }

    return coleta;
  }

  /**
   * Lista lateral do chat: uma linha por conversa, com selo de novidade.
   *
   * Entra quem participa da coleta hoje e também quem já escreveu nela, pelo
   * mesmo motivo de coletaDoParticipante.
   */
  async listarConversas(usuarioId: number) {
    const coletas = await this.prisma.coleta.findMany({
      where: {
        OR: [
          { geradorId: usuarioId },
          { compradorId: usuarioId },
          { transportadoraId: usuarioId },
          { mensagens: { some: { remetenteId: usuarioId } } },
        ],
      },
      select: {
        id: true,
        status: true,
        atualizadoEm: true,
        geradorId: true,
        compradorId: true,
        transportadoraId: true,
        materiais: { select: { categoria: true, descricao: true } },
        gerador: { select: SELECAO_PARTE },
        comprador: { select: SELECAO_PARTE },
        transportadora: { select: SELECAO_PARTE },
        mensagens: {
          orderBy: { criadoEm: 'desc' },
          take: 1,
          select: { texto: true, criadoEm: true, remetenteId: true },
        },
        // Linha só deste leitor: é ela que diz se a conversa ainda é novidade
        // e de onde em diante contar o que não foi lido.
        conversaLeituras: {
          where: { usuarioId },
          select: { ultimaLeituraEm: true },
        },
      },
    });

    if (coletas.length === 0) {
      return { data: [] };
    }

    const naoLidasPorColeta = await this.contarNaoLidas(coletas, usuarioId);

    const itens = coletas.map((coleta) => {
      const ultimaMensagem = coleta.mensagens[0] ?? null;

      return {
        // Conversa sem mensagem nenhuma não tem data de mensagem para ordenar,
        // e é justamente a conversa recém-aberta ao concluir a compra.
        ordenadoEm: ultimaMensagem?.criadoEm ?? coleta.atualizadoEm,
        conversa: {
          coletaId: coleta.id,
          papel: this.papelNaColeta(coleta, usuarioId),
          statusColeta: coleta.status,
          resumoMaterial: this.resumoDosMateriais(coleta.materiais),
          outrasPartes: this.outrasPartes(coleta, usuarioId),
          ultimaMensagem,
          naoLidas: naoLidasPorColeta.get(coleta.id) ?? 0,
          // A ausência da linha de leitura é o selo: vale inclusive para a
          // conversa vazia, porque aí a novidade é a conversa em si.
          novo: coleta.conversaLeituras.length === 0,
        },
      };
    });

    itens.sort((a, b) => b.ordenadoEm.getTime() - a.ordenadoEm.getTime());

    return {
      data: itens.slice(0, LIMITE_CONVERSAS).map((item) => item.conversa),
    };
  }

  /**
   * Quantas mensagens de outras pessoas chegaram depois da última leitura.
   *
   * O corte é um por conversa, então vai tudo num OR só: um count por linha da
   * lista seriam cem idas ao banco para desenhar uma barra lateral.
   */
  private async contarNaoLidas(
    coletas: {
      id: number;
      conversaLeituras: { ultimaLeituraEm: Date }[];
    }[],
    usuarioId: number,
  ) {
    const cortes: Prisma.MensagemWhereInput[] = coletas.map((coleta) => {
      const leitura = coleta.conversaLeituras[0];

      // Sem linha de leitura, nada foi lido: conta tudo que veio dos outros.
      return leitura
        ? { coletaId: coleta.id, criadoEm: { gt: leitura.ultimaLeituraEm } }
        : { coletaId: coleta.id };
    });

    const contagens = await this.prisma.mensagem.groupBy({
      by: ['coletaId'],
      where: { remetenteId: { not: usuarioId }, OR: cortes },
      _count: { _all: true },
    });

    return new Map(contagens.map((c) => [c.coletaId, c._count._all]));
  }

  private papelNaColeta(
    coleta: {
      geradorId: number;
      compradorId: number | null;
      transportadoraId: number | null;
    },
    usuarioId: number,
  ): PapelConversa {
    if (coleta.geradorId === usuarioId) return 'gerador';
    if (coleta.compradorId === usuarioId) return 'comprador';
    if (coleta.transportadoraId === usuarioId) return 'transportadora';

    // Sobrou quem entrou pelo histórico: o papel de antes não está gravado em
    // lugar nenhum, e inventar 'comprador' seria afirmar o que não se sabe.
    return 'participante';
  }

  private outrasPartes(
    coleta: {
      gerador: { id: number; nomeCompleto: string; avatarUrl: string | null };
      comprador: { id: number; nomeCompleto: string; avatarUrl: string | null };
      transportadora: {
        id: number;
        nomeCompleto: string;
        avatarUrl: string | null;
      };
    },
    usuarioId: number,
  ) {
    const partes = [
      { usuario: coleta.gerador, papel: 'gerador' as const },
      { usuario: coleta.comprador, papel: 'comprador' as const },
      { usuario: coleta.transportadora, papel: 'transportadora' as const },
    ];

    return partes.flatMap(({ usuario, papel }) =>
      usuario && usuario.id !== usuarioId
        ? [
            {
              id: usuario.id,
              nomeCompleto: usuario.nomeCompleto,
              avatarUrl: usuario.avatarUrl,
              papel,
            },
          ]
        : [],
    );
  }

  private resumoDosMateriais(
    materiais: { categoria: string; descricao: string }[],
  ) {
    if (materiais.length === 0) {
      return 'Resíduo sem material cadastrado';
    }

    const [primeiro, ...resto] = materiais;
    const rotulo = primeiro.descricao?.trim() || primeiro.categoria;

    return resto.length > 0 ? `${rotulo} +${resto.length}` : rotulo;
  }

  async findByColeta(coletaId: number, usuarioId: number) {
    await this.coletaDoParticipante(coletaId, usuarioId);

    // Registra antes de ler: mensagem que chegar no meio do caminho volta a
    // aparecer como não lida, o que é melhor do que sumir sem ter sido vista.
    await this.prisma.conversaLeitura.upsert({
      where: { coletaId_usuarioId: { coletaId, usuarioId } },
      // primeiroAcessoEm e ultimaLeituraEm já nascem com a hora de agora.
      create: { coletaId, usuarioId },
      // primeiroAcessoEm fica congelado; só a última leitura anda.
      update: { ultimaLeituraEm: new Date() },
    });

    const mensagens = await this.prisma.mensagem.findMany({
      where: { coletaId },
      include: {
        remetente: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: { criadoEm: 'asc' },
    });

    return { data: mensagens };
  }

  async create(coletaId: number, remetenteId: number, texto: string) {
    if (!texto || texto.trim().length === 0) {
      throw new BadRequestException('Texto da mensagem é obrigatório');
    }

    await this.coletaDoParticipante(coletaId, remetenteId);

    const mensagem = await this.prisma.mensagem.create({
      data: {
        coletaId,
        remetenteId,
        texto: texto.trim(),
      },
      include: {
        remetente: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
      },
    });

    return mensagem;
  }
}
