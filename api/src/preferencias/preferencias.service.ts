import { Injectable, NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  CATEGORIAS_NOTIFICACAO,
  CATEGORIA_OBRIGATORIA,
  ROTULOS_CATEGORIA,
  categoriaEstaLigada,
  type CategoriaNotificacao,
} from '../notificacoes/categorias-notificacao';
import {
  AtualizarPreferenciasDto,
  TEMAS,
  TEMA_PADRAO,
  type Tema,
} from './dto/atualizar-preferencias.dto';

/**
 * O que GET /preferencias devolve.
 *
 * A tela recebe TRÊS coisas, e as três são necessárias:
 *
 *   `aparencia`    — o que está guardado, já com o padrão aplicado;
 *   `notificacoes` — o valor EFETIVO de cada categoria, e não o objeto cru.
 *                    A diferença aparece em quem nunca abriu a tela: o cru é
 *                    `{}` e o efetivo é tudo ligado. Mandar o cru obrigaria a
 *                    tela a repetir a regra do padrão, e as duas cópias
 *                    divergiriam;
 *   `categorias`   — o catálogo: chave, rótulo, descrição e `podeDesligar`.
 *                    É isto que permite a tela desenhar a seção sem ter uma
 *                    lista de categorias escrita nela — e é como o controle
 *                    de "Segurança e sistema" nasce travado, com a explicação
 *                    vinda do backend, em vez de um interruptor que o usuário
 *                    move e que volta sozinho.
 */
export interface PreferenciasResolvidas {
  aparencia: Record<string, unknown> & { tema: Tema };
  notificacoes: Record<CategoriaNotificacao, boolean>;
  categorias: {
    chave: CategoriaNotificacao;
    titulo: string;
    descricao: string;
    podeDesligar: boolean;
    ligada: boolean;
  }[];
  temas: readonly Tema[];
}

@Injectable()
export class PreferenciasService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * As preferências do usuário com os padrões já aplicados.
   */
  async buscar(usuarioId: number): Promise<PreferenciasResolvidas> {
    const guardadas = await this.lerColuna(usuarioId);
    return this.resolver(guardadas);
  }

  /**
   * Grava o que veio, preservando o que não veio.
   *
   * Devolve o mesmo formato de `buscar`, e não só um `{ ok: true }`: assim a
   * tela repinta a partir da resposta e não precisa adivinhar o resultado da
   * mesclagem. É também o que faz duas abas abertas convergirem.
   */
  async atualizar(
    usuarioId: number,
    dto: AtualizarPreferenciasDto,
  ): Promise<PreferenciasResolvidas> {
    const guardadas = await this.lerColuna(usuarioId);
    const mescladas = this.mesclar(guardadas, dto);

    await this.prisma.usuario.update({
      where: { id: usuarioId },
      data: { preferencias: mescladas as Prisma.InputJsonValue },
    });

    return this.resolver(mescladas);
  }

  /**
   * O conteúdo cru da coluna, ou `{}` quando não houver nada utilizável.
   *
   * Tudo que não for um objeto simples vira `{}`: a coluna é JSON sem
   * validação no banco, e PATCH /users/me aceita corpo livre, então um array
   * ou uma string podem estar lá. Tratar isso como "vazio" faz o usuário
   * voltar ao padrão em vez de ver a tela quebrar — e o primeiro PATCH que
   * ele fizer grava por cima com a forma correta.
   */
  private async lerColuna(usuarioId: number): Promise<Record<string, unknown>> {
    const usuario = await this.prisma.usuario.findUnique({
      where: { id: usuarioId },
      select: { id: true, preferencias: true },
    });

    if (!usuario) {
      throw new NotFoundException('Usuário não encontrado');
    }

    const cru = usuario.preferencias;

    if (typeof cru !== 'object' || cru === null || Array.isArray(cru)) {
      return {};
    }

    return cru;
  }

  /**
   * Junta o que estava gravado com o que o PATCH mandou.
   *
   * A mesclagem é RASA, e em dois níveis: bloco a bloco, e dentro de cada
   * bloco, chave a chave.
   *
   *   - bloco ausente no DTO fica como estava. Mandar só `aparencia` não
   *     apaga `notificacoes`;
   *   - dentro do bloco, chave ausente fica como estava. A tela pode mandar
   *     só o interruptor que o usuário acabou de mover, sem reenviar os
   *     outros cinco — o que, além de menor, evita que duas abas abertas
   *     sobrescrevam uma à outra por inteiro.
   *
   * Não é mesclagem PROFUNDA de propósito: nenhum dos dois blocos tem um
   * terceiro nível hoje, e uma mesclagem profunda tornaria impossível apagar
   * uma subchave — a operação simplesmente não teria como ser expressa.
   */
  private mesclar(
    guardadas: Record<string, unknown>,
    dto: AtualizarPreferenciasDto,
  ): Record<string, unknown> {
    const resultado: Record<string, unknown> = { ...guardadas };

    if (dto.aparencia !== undefined) {
      resultado.aparencia = {
        ...this.blocoGuardado(guardadas, 'aparencia'),
        ...dto.aparencia,
      };
    }

    if (dto.notificacoes !== undefined) {
      resultado.notificacoes = {
        ...this.blocoGuardado(guardadas, 'notificacoes'),
        ...dto.notificacoes,
      };
    }

    return resultado;
  }

  private blocoGuardado(
    guardadas: Record<string, unknown>,
    nome: string,
  ): Record<string, unknown> {
    const bloco = guardadas[nome];

    if (typeof bloco !== 'object' || bloco === null || Array.isArray(bloco)) {
      return {};
    }

    return bloco as Record<string, unknown>;
  }

  /**
   * Aplica os padrões e monta o catálogo de categorias para a tela.
   */
  private resolver(guardadas: Record<string, unknown>): PreferenciasResolvidas {
    const aparenciaGuardada = this.blocoGuardado(guardadas, 'aparencia');

    // Tema fora dos três valores cai no padrão em vez de ser devolvido como
    // está. Um valor estranho pode ter entrado por PATCH /users/me, que não
    // valida nada, e devolvê-lo deixaria a tela sem nenhuma opção marcada.
    const temaGuardado = aparenciaGuardada.tema;
    const tema: Tema = TEMAS.includes(temaGuardado as Tema)
      ? (temaGuardado as Tema)
      : TEMA_PADRAO;

    const notificacoes = {} as Record<CategoriaNotificacao, boolean>;
    const categorias: PreferenciasResolvidas['categorias'] = [];

    for (const chave of CATEGORIAS_NOTIFICACAO) {
      // A MESMA função que o backend usa na hora de decidir se grava a
      // notificação. Não é uma releitura da regra: é a regra. Se a tela
      // mostrasse "ligada" por uma conta própria e `criarSeQuiser` decidisse
      // por outra, a preferência exibida e a preferência obedecida seriam
      // duas coisas diferentes — que é exatamente o defeito que esta entrega
      // existe para não ter.
      const ligada = categoriaEstaLigada(guardadas, chave);
      notificacoes[chave] = ligada;

      categorias.push({
        chave,
        titulo: ROTULOS_CATEGORIA[chave].titulo,
        descricao: ROTULOS_CATEGORIA[chave].descricao,
        podeDesligar: chave !== CATEGORIA_OBRIGATORIA,
        ligada,
      });
    }

    return {
      // A aparência sai INTEIRA, com as chaves que o backend não conhece, e
      // só o `tema` é normalizado. É o lado de leitura da opacidade descrita
      // em `AparenciaValida`.
      aparencia: { ...aparenciaGuardada, tema },
      notificacoes,
      categorias,
      temas: TEMAS,
    };
  }
}
