import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

/** A partir de quantas pessoas diferentes um bloqueado entra na lista. */
export const MINIMO_PADRAO_DE_BLOQUEIOS = 3;
export const LIMITE_PADRAO_DE_BLOQUEADOS = 50;

/**
 * A consulta fica numa função solta para o tipo do resultado ser inferido: o
 * `groupBy` do Prisma recusa o argumento quando o tipo da variável que vai
 * receber a resposta é escrito à mão.
 */
function agruparPorBloqueado(
  prisma: PrismaService,
  minimo: number,
  limite: number,
) {
  return prisma.bloqueioUsuario.groupBy({
    by: ['bloqueadoId'],
    _count: { _all: true },
    _max: { criadoEm: true },
    having: { bloqueadoId: { _count: { gte: minimo } } },
    orderBy: { _count: { bloqueadoId: 'desc' } },
    take: limite,
  });
}

/**
 * Quem foi bloqueado por muita gente.
 *
 * A Apple espera que a equipe responda a denúncias em até 24 horas, e o
 * bloqueio é o sinal mais barato de que alguém está incomodando várias
 * pessoas. Esta lista não age sobre ninguém (suspender é na tela Contas); ela
 * só mostra quem merece ser olhado, do mais bloqueado para o menos.
 *
 * Lê a TABELA direto, como o resto do painel (o módulo não importa nenhum
 * outro). Se a migração ainda não rodou devolve `disponivel: false` em vez de
 * erro.
 */
@Injectable()
export class AdminBloqueiosService {
  constructor(private readonly prisma: PrismaService) {}

  async maisBloqueados(
    minimo: number = MINIMO_PADRAO_DE_BLOQUEIOS,
    limite: number = LIMITE_PADRAO_DE_BLOQUEADOS,
  ) {
    let grupos: Awaited<ReturnType<typeof agruparPorBloqueado>>;
    try {
      grupos = await agruparPorBloqueado(this.prisma, minimo, limite);
    } catch {
      return { disponivel: false, minimo, data: [] };
    }

    const usuarios = grupos.length
      ? await this.prisma.usuario.findMany({
          where: { id: { in: grupos.map((g) => g.bloqueadoId) } },
          select: { id: true, nomeCompleto: true, email: true, ativo: true },
        })
      : [];
    const porId = new Map(usuarios.map((u) => [u.id, u]));

    return {
      disponivel: true,
      minimo,
      data: grupos.map((g) => {
        const usuario = porId.get(g.bloqueadoId);
        return {
          usuarioId: g.bloqueadoId,
          nome: usuario?.nomeCompleto ?? 'Usuário removido',
          email: usuario?.email ?? null,
          ativo: usuario?.ativo ?? false,
          bloqueadoPor: g._count._all,
          ultimoBloqueioEm: g._max.criadoEm,
        };
      }),
    };
  }
}
