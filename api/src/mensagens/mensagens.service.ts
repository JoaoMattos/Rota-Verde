import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';
import type { Prisma } from '@prisma/client';
import {
  AnexoMensagemDto,
  EnviarMensagemDto,
  LIMITE_ANEXO_BYTES,
  TIPOS_ANEXO_ACEITOS,
  type TipoAnexoAceito,
} from './dto/enviar-mensagem.dto';

/**
 * Papel de quem aparece na lista lateral. São só os três vínculos que a coleta
 * guarda hoje: quem não é nenhum deles não tem conversa para ver.
 */
type PapelConversa = 'gerador' | 'comprador' | 'transportadora';

// A lista lateral é para conversar, não para arquivo morto: passar disso é
// rolagem que ninguém lê.
const LIMITE_CONVERSAS = 100;

/**
 * Teto defensivo de mensagens por abertura de conversa.
 *
 * NÃO É PAGINAÇÃO — é um freio. `findByColeta` continua carregando a conversa
 * de uma vez só, como antes; o que muda é que uma negociação de dois mil
 * recados não derruba mais a tela. Quando o corte pega, vêm as MAIS RECENTES
 * (ordem decrescente por id, invertida no fim): truncar o começo perde
 * contexto antigo, truncar o fim esconderia justamente o que acabou de ser
 * combinado. A resposta avisa com `truncado: true` para a tela poder dizer.
 * A paginação de verdade ficou fora desta entrega.
 */
const LIMITE_MENSAGENS = 500;

/** Teto de mensagens por ciclo de polling na rota de delta. */
const LIMITE_DELTA = 100;

// Só o que a lista lateral desenha de cada parte. Buscar o usuário inteiro
// traria e-mail e telefone para uma tela que não mostra nenhum dos dois.
const SELECAO_PARTE = { id: true, nomeCompleto: true, avatarUrl: true };

/**
 * O que sai do nome de arquivo do anexo: caracteres de controle, mais o que
 * atrapalha em cabeçalho HTTP e em nome de arquivo no Windows.
 *
 * Montada com `new RegExp` a partir de uma STRING, e não escrita como
 * literal /.../, DE PROPÓSITO: o Prettier decodifica um escape \u0000
 * dentro de um literal de expressão regular e grava o caractere de
 * controle DE VERDADE no arquivo .ts — que aí vira binário para o git e
 * ilegível em revisão. Dentro de uma string ele não mexe.
 */
const CARACTERES_PROIBIDOS_NO_NOME = new RegExp(
  // eslint-disable-next-line no-control-regex -- o intervalo de controle e justamente o alvo
  '[\\u0000-\\u001f\\u007f<>:"|?*]',
  'g',
);

/**
 * O que sai de uma mensagem em TODAS as rotas de leitura.
 *
 * Repare no que NÃO está aqui: `anexoConteudo`. Ele é uma data URL de até
 * 2 MB, e devolvê-lo junto com a conversa faria a abertura do chat baixar
 * dezenas de megabytes — e o polling REPETIRIA isso a cada poucos segundos.
 * O conteúdo sai por uma rota própria, GET /mensagens/anexo/:mensagemId, uma
 * imagem por vez e só quando a tela for desenhá-la. `anexoTipo` preenchido já
 * diz que existe anexo; `temAnexo` é esse mesmo fato, mastigado para a tela.
 */
const SELECAO_MENSAGEM = {
  id: true,
  coletaId: true,
  remetenteId: true,
  tipo: true,
  evento: true,
  texto: true,
  anexoTipo: true,
  anexoNome: true,
  criadoEm: true,
  remetente: { select: SELECAO_PARTE },
} satisfies Prisma.MensagemSelect;

type MensagemSelecionada = Prisma.MensagemGetPayload<{
  select: typeof SELECAO_MENSAGEM;
}>;

/**
 * O que quem bloqueou alguém PODE ver numa conversa: tudo, menos as mensagens
 * de gente escritas pelas pessoas bloqueadas.
 *
 * Escrito como OR explícito, e não como `NOT { tipo: 'usuario', remetenteId:
 * { in: ids } }`: com `remetente_id` NULO (autor removido) o NOT daria NULL
 * no SQL e a mensagem sumiria junto. As linhas de evento do sistema (marcos da
 * compra) ficam: o bloqueio é só de mensagem, e a compra segue.
 *
 * Sem ninguém bloqueado devolve `undefined`, e a consulta fica exatamente como
 * era antes do bloqueio existir.
 */
function visiveisParaQuemBloqueou(
  bloqueados: number[],
): Prisma.MensagemWhereInput | undefined {
  if (bloqueados.length === 0) return undefined;
  return {
    OR: [
      { tipo: 'sistema' },
      { remetenteId: null },
      { remetenteId: { notIn: bloqueados } },
    ],
  };
}

@Injectable()
export class MensagensService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly bloqueios: BloqueiosService,
  ) {}

  /**
   * Carrega a coleta garantindo que o usuário participa dela AGORA.
   *
   * O chat trata de negociação comercial entre partes identificadas. Sem esta
   * verificação, qualquer autenticado lia e escrevia em qualquer conversa.
   *
   * Aqui já existiu uma segunda chance para quem um dia escreveu na coleta,
   * pensada para o comprador que desiste não perder o combinado de horário e
   * carga. Ela foi retirada de propósito: como a coleta desfeita volta ao
   * mercado e pode ser comprada por outra pessoa, "já escreveu" deixava o
   * comprador antigo lendo — e respondendo — a negociação do comprador novo.
   * A troca é deliberada e custa o histórico de quem saiu: a privacidade da
   * conversa do comprador atual vale mais do que a conveniência de o comprador
   * anterior reler o que combinou.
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
      throw new ForbiddenException(
        'Apenas os participantes da coleta têm acesso a esta conversa',
      );
    }

    return coleta;
  }

  /**
   * Lista lateral do chat: uma linha por conversa, com selo de novidade.
   *
   * Entra só quem é parte da coleta hoje. A porta de "já escreveu nela" saiu
   * daqui junto com a de coletaDoParticipante, e pelo mesmo motivo: ela
   * mostrava a conversa do comprador atual para o comprador anterior.
   */
  async listarConversas(usuarioId: number) {
    const bloqueados = await this.bloqueios.idsBloqueadosPor(usuarioId);
    const visiveis = visiveisParaQuemBloqueou(bloqueados);

    const todas = await this.prisma.coleta.findMany({
      where: {
        OR: [
          { geradorId: usuarioId },
          { compradorId: usuarioId },
          { transportadoraId: usuarioId },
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
          // A prévia da lista não mostra o que a pessoa bloqueada escreveu.
          where: visiveis,
          orderBy: { id: 'desc' },
          take: 1,
          // `tipo`, `evento` e `anexoTipo` entraram na prévia porque `texto`
          // agora pode ser nulo: mensagem só de imagem e linha de evento do
          // sistema deixariam a lista lateral com a prévia em branco.
          select: {
            texto: true,
            criadoEm: true,
            remetenteId: true,
            tipo: true,
            evento: true,
            anexoTipo: true,
          },
        },
        // Linha só deste leitor: é ela que diz se a conversa ainda é novidade
        // e de onde em diante contar o que não foi lido.
        conversaLeituras: {
          where: { usuarioId },
          select: { ultimaLeituraEm: true },
        },
      },
    });

    // A conversa SAI da lista de quem bloqueou quando todas as outras partes
    // foram bloqueadas. Com três partes e só uma bloqueada ela fica, porque
    // ainda há com quem conversar; a parte bloqueada some do cabeçalho.
    const coletas = todas.filter((coleta) => {
      if (bloqueados.length === 0) return true;
      const outras = [
        coleta.geradorId,
        coleta.compradorId,
        coleta.transportadoraId,
      ].filter((id): id is number => id !== null && id !== usuarioId);
      return outras.length === 0 || outras.some((id) => !bloqueados.includes(id));
    });

    if (coletas.length === 0) {
      return { data: [] };
    }

    const naoLidasPorColeta = await this.contarNaoLidas(
      coletas,
      usuarioId,
      visiveis,
    );

    const itens = coletas.flatMap((coleta) => {
      const papel = this.papelNaColeta(coleta, usuarioId);

      // A consulta acima só traz coleta em que o leitor é uma das três partes,
      // então isto não deve acontecer. Se acontecer, não desenhar a linha é
      // melhor do que rotular de qualquer jeito quem não é parte.
      if (!papel) {
        return [];
      }

      const ultimaMensagem = coleta.mensagens[0] ?? null;

      return [
        {
          // Conversa sem mensagem nenhuma não tem data de mensagem para
          // ordenar, e é justamente a conversa recém-aberta ao concluir a
          // compra.
          ordenadoEm: ultimaMensagem?.criadoEm ?? coleta.atualizadoEm,
          conversa: {
            coletaId: coleta.id,
            papel,
            statusColeta: coleta.status,
            resumoMaterial: this.resumoDosMateriais(coleta.materiais),
            outrasPartes: this.outrasPartes(coleta, usuarioId, bloqueados),
            ultimaMensagem,
            naoLidas: naoLidasPorColeta.get(coleta.id) ?? 0,
            // A ausência da linha de leitura é o selo: vale inclusive para a
            // conversa vazia, porque aí a novidade é a conversa em si.
            novo: coleta.conversaLeituras.length === 0,
          },
        },
      ];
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
    visiveis?: Prisma.MensagemWhereInput,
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
      where: {
        AND: [
          // `remetenteId` virou NULÁVEL na issue #40, e isso muda a conta:
          // `{ not: usuarioId }` sozinho vira `remetente_id != X` no SQL, e
          // `NULL != X` é NULL, não verdadeiro — as linhas de evento do
          // sistema sem ator sumiriam da contagem e o selo nunca subiria por
          // "pagamento confirmado". O OR explícito traz essas de volta.
          { OR: [{ remetenteId: null }, { remetenteId: { not: usuarioId } }] },
          { OR: cortes },
          // O que a pessoa bloqueada escreveu não conta como novidade.
          ...(visiveis ? [visiveis] : []),
        ],
      },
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
  ): PapelConversa | null {
    if (coleta.geradorId === usuarioId) return 'gerador';
    if (coleta.compradorId === usuarioId) return 'comprador';
    if (coleta.transportadoraId === usuarioId) return 'transportadora';

    // Quem não é parte da coleta hoje não tem papel nenhum nela. O papel de
    // antes não está gravado em lugar nenhum, e inventar 'comprador' seria
    // afirmar o que não se sabe.
    return null;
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
    bloqueados: number[] = [],
  ) {
    const partes = [
      { usuario: coleta.gerador, papel: 'gerador' as const },
      { usuario: coleta.comprador, papel: 'comprador' as const },
      { usuario: coleta.transportadora, papel: 'transportadora' as const },
    ];

    return partes.flatMap(({ usuario, papel }) =>
      usuario && usuario.id !== usuarioId && !bloqueados.includes(usuario.id)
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

  /**
   * Abre a conversa inteira — ou filtra dentro dela, quando vem `q`.
   *
   * A BUSCA NÃO MARCA LEITURA. Quem digita no campo de busca está procurando
   * o endereço que combinou semana passada, não necessariamente lendo o que
   * chegou agora: apagar o selo de não lida nesse momento esconderia a
   * novidade que o usuário ainda não viu.
   */
  async findByColeta(coletaId: number, usuarioId: number, q?: string) {
    const coleta = await this.coletaDoParticipante(coletaId, usuarioId);

    const termo = q?.trim() ?? '';
    const buscando = termo.length > 0;

    if (!buscando) {
      // Registra antes de ler: mensagem que chegar no meio do caminho volta a
      // aparecer como não lida, o que é melhor do que sumir sem ter sido vista.
      await this.registrarLeitura(coletaId, usuarioId);
    }

    const bloqueados = await this.bloqueios.idsBloqueadosPor(usuarioId);
    const visiveis = visiveisParaQuemBloqueou(bloqueados);

    // Pede uma a mais do que o teto só para saber se sobrou alguma: é mais
    // barato do que um `count` separado sobre a mesma condição.
    const encontradas = await this.prisma.mensagem.findMany({
      where: {
        ...(buscando
          ? // `contains` vira LIKE '%termo%'. A insensibilidade a maiúsculas vem
            // da collation utf8mb4_unicode_ci das tabelas; `mode: 'insensitive'`
            // do Prisma é exclusivo do PostgreSQL e nem compila no MySQL.
            { coletaId, texto: { contains: termo } }
          : { coletaId }),
        // Quem bloqueou alguém não lê o que essa pessoa escreveu.
        ...(visiveis ? { AND: [visiveis] } : {}),
      },
      select: SELECAO_MENSAGEM,
      // Por id, e não por criadoEm: DATETIME(0) tem resolução de segundo e
      // duas mensagens do mesmo segundo sairiam em ordem indefinida.
      orderBy: { id: 'desc' },
      take: LIMITE_MENSAGENS + 1,
    });

    const truncado = encontradas.length > LIMITE_MENSAGENS;
    const mensagens = (
      truncado ? encontradas.slice(0, LIMITE_MENSAGENS) : encontradas
    ).reverse();

    return {
      data: mensagens.map((m) => this.mapearMensagem(m)),
      leitura: await this.recibosDeLeitura(coleta, usuarioId, bloqueados),
      truncado,
      // Eco do termo: a tela sabe que está vendo um recorte, não a conversa.
      busca: buscando ? termo : null,
    };
  }

  /**
   * Delta do polling: só o que entrou depois do id que o cliente já tem.
   *
   * ESTA ROTA NÃO PODE MARCAR A CONVERSA COMO LIDA — é a armadilha central
   * desta entrega. O polling roda a cada poucos segundos enquanto a aba
   * existir. Se ele fizesse o upsert de ConversaLeitura, a conversa ficaria
   * eternamente "lida" mesmo com a aba esquecida em segundo plano: o
   * `ultimaLeituraEm` andaria sozinho, a contagem de não lidas da lista
   * lateral nunca subiria e o recibo mostrado para a outra parte diria
   * "visto" sobre mensagens que ninguém olhou. Quem marca leitura é
   * `findByColeta` (abertura da conversa) e `marcarLida` (a aba voltou a
   * ficar visível) — os dois momentos em que há um humano olhando.
   *
   * Vai junto o bloco `leitura` para o cliente não precisar de uma segunda
   * chamada por ciclo só para atualizar os recibos.
   *
   * Isto atende o critério "mensagem nova aparece sem recarregar" e NÃO fecha
   * a issue #13 (infraestrutura de tempo real): não há WebSocket aqui, nem
   * `@nestjs/websockets` instalado. Instalar o gateway por baixo do pano
   * seria entregar a #13 sem a decisão de arquitetura que ela pede.
   */
  async novasMensagens(coletaId: number, usuarioId: number, depoisDe = 0) {
    const coleta = await this.coletaDoParticipante(coletaId, usuarioId);

    const bloqueados = await this.bloqueios.idsBloqueadosPor(usuarioId);
    const visiveis = visiveisParaQuemBloqueou(bloqueados);

    const mensagens = await this.prisma.mensagem.findMany({
      where: {
        coletaId,
        id: { gt: depoisDe },
        ...(visiveis ? { AND: [visiveis] } : {}),
      },
      select: SELECAO_MENSAGEM,
      orderBy: { id: 'asc' },
      take: LIMITE_DELTA,
    });

    return {
      data: mensagens.map((m) => this.mapearMensagem(m)),
      leitura: await this.recibosDeLeitura(coleta, usuarioId, bloqueados),
      // O cliente manda este valor de volta no próximo ciclo. Quando o lote
      // encheu o limite, ainda há mensagem sobrando: o cliente vê `completo:
      // false` e pede outro ciclo já, sem esperar o intervalo.
      ultimoId:
        mensagens.length > 0 ? mensagens[mensagens.length - 1].id : depoisDe,
      completo: mensagens.length < LIMITE_DELTA,
    };
  }

  /**
   * Leitura explícita. É o que o cliente chama quando a aba volta a ficar
   * visível — o único sinal barato de que existe alguém olhando a tela.
   */
  async marcarLida(coletaId: number, usuarioId: number) {
    const coleta = await this.coletaDoParticipante(coletaId, usuarioId);

    const leitura = await this.registrarLeitura(coletaId, usuarioId);
    const bloqueados = await this.bloqueios.idsBloqueadosPor(usuarioId);

    return {
      ultimaLeituraEm: leitura.ultimaLeituraEm,
      leitura: await this.recibosDeLeitura(coleta, usuarioId, bloqueados),
    };
  }

  /**
   * Marca a conversa como lida agora.
   *
   * O `upsert` do Prisma NÃO é atômico no MySQL: ele consulta, não acha, e
   * insere. Duas chamadas simultâneas para o mesmo par (coleta, usuário) veem
   * as duas "não existe", as duas tentam inserir, e a que perde a corrida bate
   * no índice `uk_conversa_leitura` e vira erro 500.
   *
   * Isso não é hipótese: em 20/09/2026 o HAR da sessão do autor mostrou três
   * erros 500 em `/mensagens/:id` e `/mensagens/:id/lida` disparados NO MESMO
   * MILISSEGUNDO, um par por conversa aberta. Era aleatório porque dependia de
   * quem chegasse primeiro, e "tentar de novo" resolvia porque na segunda vez
   * a linha já existia e o caminho virava UPDATE.
   *
   * A correção é tratar o `P2002` como o que ele é aqui — outra requisição já
   * criou a linha, o que é exatamente o resultado desejado — e seguir com o
   * update. Mesmo tratamento que `pagamentos.service.ts` dá ao índice de
   * cobrança viva, e pela mesma razão: quem garante a unicidade é o índice, e
   * a consulta prévia sempre pode perder a corrida.
   *
   * Comparação por `erro.code`, e não `instanceof`, porque os testes rodam com
   * um dublê de Prisma sem o client gerado.
   */
  private async registrarLeitura(coletaId: number, usuarioId: number) {
    const agora = new Date();

    try {
      return await this.prisma.conversaLeitura.upsert({
        where: { coletaId_usuarioId: { coletaId, usuarioId } },
        // primeiroAcessoEm e ultimaLeituraEm já nascem com a hora de agora.
        create: { coletaId, usuarioId },
        // primeiroAcessoEm fica congelado; só a última leitura anda.
        update: { ultimaLeituraEm: agora },
      });
    } catch (erro: any) {
      if (erro?.code !== 'P2002') throw erro;

      // A linha nasceu entre a consulta e o insert. Só resta andar a leitura.
      return this.prisma.conversaLeitura.update({
        where: { coletaId_usuarioId: { coletaId, usuarioId } },
        data: { ultimaLeituraEm: agora },
      });
    }
  }

  /**
   * RECIBO DE LEITURA — uma linha POR PARTE, não um booleano.
   *
   * De onde sai: ConversaLeitura, nunca as colunas `lida`/`lidaEm` de
   * Mensagem. Aquelas duas estão MORTAS (nenhum UPDATE no código inteiro) e
   * continuam mortas de propósito: um booleano por mensagem não sabe
   * responder "lida por quem", e a coleta pode ter TRÊS partes — gerador,
   * comprador e transportadora. Ressuscitá-las custaria uma escrita por
   * mensagem por destinatário; ConversaLeitura custa uma linha por
   * participante e já alimenta a contagem de não lidas da lista lateral.
   *
   * O QUE "VISTO" SIGNIFICA, ja que a decisão é minha e precisa ficar escrita:
   * uma mensagem foi vista POR UMA PARTE quando existe linha de
   * ConversaLeitura daquela parte com `ultimaLeituraEm >= mensagem.criadoEm`.
   * O backend NÃO reduz isso a um booleano por mensagem, porque com três
   * partes "visto" é ambíguo (visto por todos? por alguém? pela parte que me
   * interessa?) e a resposta certa depende da tela. O que vai daqui é o dado
   * cru por parte — usuarioId, nome, papel e a data — e quem desenha decide:
   * duas partes viram um "visto" simples, três viram um por avatar.
   *
   * RESSALVA HONESTA: `ultima_leitura_em` é DATETIME(0). A comparação tem
   * resolução de segundo, então mensagem e leitura no MESMO segundo contam
   * como vista. O erro dura um segundo e sempre para o lado otimista; mudar
   * isso custaria alterar a coluna e não vale o ALTER.
   */
  private async recibosDeLeitura(
    coleta: {
      id: number;
      geradorId: number;
      compradorId: number | null;
      transportadoraId: number | null;
    },
    usuarioId: number,
    bloqueados: number[] = [],
  ) {
    // Quem foi bloqueado não aparece nos recibos: o "visto" dele diria a quem
    // bloqueou que a conversa ainda existe do outro lado.
    const outras: { id: number; papel: PapelConversa }[] = [
      { id: coleta.geradorId, papel: 'gerador' as const },
      { id: coleta.compradorId, papel: 'comprador' as const },
      { id: coleta.transportadoraId, papel: 'transportadora' as const },
    ].flatMap((p) =>
      p.id !== null && p.id !== usuarioId && !bloqueados.includes(p.id)
        ? [{ id: p.id, papel: p.papel }]
        : [],
    );

    // Nada a informar quando o usuário está sozinho na coleta — conversa de
    // coleta ainda sem comprador nem transportadora.
    if (outras.length === 0) {
      return [];
    }

    const ids = [...new Set(outras.map((p) => p.id))];

    const [usuarios, leituras] = await Promise.all([
      // O nome vem do usuário, e não da linha de leitura, porque quem NUNCA
      // abriu a conversa não tem linha de leitura — e é justamente essa parte
      // que a tela precisa mostrar como "ainda não viu".
      this.prisma.usuario.findMany({
        where: { id: { in: ids } },
        select: SELECAO_PARTE,
      }),
      this.prisma.conversaLeitura.findMany({
        where: { coletaId: coleta.id, usuarioId: { in: ids } },
        select: { usuarioId: true, ultimaLeituraEm: true },
      }),
    ]);

    const nomePorId = new Map(usuarios.map((u) => [u.id, u]));
    const leituraPorId = new Map(
      leituras.map((l) => [l.usuarioId, l.ultimaLeituraEm]),
    );

    // Dedupe por id: nada impede que o gerador também seja a transportadora
    // da própria coleta, e duas linhas do mesmo usuário virariam dois recibos
    // contraditórios na tela.
    const vistos = new Set<number>();

    return outras.flatMap((parte) => {
      if (vistos.has(parte.id)) return [];
      vistos.add(parte.id);

      const usuario = nomePorId.get(parte.id);

      return [
        {
          usuarioId: parte.id,
          nome: usuario?.nomeCompleto ?? 'Usuário removido',
          avatarUrl: usuario?.avatarUrl ?? null,
          papel: parte.papel,
          // null = nunca abriu esta conversa.
          ultimaLeituraEm: leituraPorId.get(parte.id) ?? null,
        },
      ];
    });
  }

  /**
   * Envio de mensagem do usuário: texto, imagem, ou os dois.
   *
   * A assinatura trocou `texto: string` por um DTO. Quem chamava com string
   * solta quebra na compilação — que é o sinal certo, porque a validação de
   * anexo mora no DTO e passar por fora dela é exatamente o que não pode.
   */
  async create(coletaId: number, remetenteId: number, dto: EnviarMensagemDto) {
    const texto = dto?.texto?.trim() ?? '';
    const anexo = dto?.anexo ? this.validarAnexo(dto.anexo) : null;

    // Pelo menos um dos dois. Mensagem vazia não é mensagem, e gravá-la
    // deixaria um balão em branco que ninguém consegue apagar.
    if (texto.length === 0 && !anexo) {
      throw new BadRequestException(
        'Escreva uma mensagem ou anexe uma imagem.',
      );
    }

    await this.coletaDoParticipante(coletaId, remetenteId);

    const mensagem = await this.prisma.mensagem.create({
      data: {
        coletaId,
        remetenteId,
        // Explícito, mesmo com @default no schema: é este campo que separa o
        // recado de gente da linha de evento escrita pelo sistema.
        tipo: 'usuario',
        // null, e não '', quando só veio imagem: a coluna é nulável desde a
        // issue #40 justamente para a tela saber que não há legenda.
        texto: texto.length > 0 ? texto : null,
        anexoTipo: anexo?.tipo ?? null,
        anexoNome: anexo?.nome ?? null,
        anexoConteudo: anexo?.conteudo ?? null,
      },
      select: SELECAO_MENSAGEM,
    });

    // Volta sem o conteúdo do anexo, igual às rotas de leitura: quem acabou de
    // enviar já tem a imagem na mão, e devolvê-la dobraria o tráfego do envio.
    return this.mapearMensagem(mensagem);
  }

  /**
   * Anexo de UMA mensagem, com a mesma porta de participante das outras
   * rotas — via mensagem -> coleta. Sem isto, o id sequencial da mensagem
   * seria uma chave para varrer as imagens de todas as conversas do sistema.
   */
  async anexoDaMensagem(mensagemId: number, usuarioId: number) {
    const mensagem = await this.prisma.mensagem.findUnique({
      where: { id: mensagemId },
      select: {
        coletaId: true,
        tipo: true,
        remetenteId: true,
        anexoTipo: true,
        anexoNome: true,
        anexoConteudo: true,
      },
    });

    if (!mensagem) {
      throw new NotFoundException('Mensagem não encontrada');
    }

    // Autorização ANTES de olhar se há anexo: responder "essa mensagem não tem
    // anexo" para quem não é da conversa já confirmaria que a mensagem existe.
    await this.coletaDoParticipante(mensagem.coletaId, usuarioId);

    // A imagem de uma pessoa bloqueada não sai, nem pelo id direto.
    if (mensagem.tipo === 'usuario' && mensagem.remetenteId !== null) {
      const bloqueados = await this.bloqueios.idsBloqueadosPor(usuarioId);
      if (bloqueados.includes(mensagem.remetenteId)) {
        throw new NotFoundException('Mensagem não encontrada');
      }
    }

    if (!mensagem.anexoConteudo || !mensagem.anexoTipo) {
      throw new NotFoundException('Esta mensagem não tem anexo');
    }

    return {
      tipo: mensagem.anexoTipo,
      nome: mensagem.anexoNome,
      conteudo: mensagem.anexoConteudo,
    };
  }

  /**
   * VALIDAÇÃO DE ANEXO NO SERVIDOR.
   *
   * O cliente já redimensiona e confere antes de mandar (o padrão de
   * `prepararImagem`, em MinhasCompras.jsx), mas cliente é sugestão: quem
   * chama a rota direto não passa por nenhuma dessas linhas. É critério de
   * aceite da issue #3 e vale aqui.
   */
  private validarAnexo(anexo: AnexoMensagemDto) {
    const tipo = anexo.tipo;

    // A conferencia e de RUNTIME: o tipo do TypeScript diz que 'tipo' ja e um
    // dos aceitos, mas quem chama por fora da rota HTTP nao passou pelo DTO.
    // O 'as readonly string[]' e no ARRAY, para poder comparar com o que
    // chegou de verdade sem o compilador estreitar a comparacao a nada.
    if (!(TIPOS_ANEXO_ACEITOS as readonly string[]).includes(tipo)) {
      throw new BadRequestException(
        `O anexo deve ser uma imagem ${TIPOS_ANEXO_ACEITOS.join(', ')}.`,
      );
    }

    const conteudo = (anexo.conteudo ?? '').trim();
    const prefixo = `data:${tipo};base64,`;

    // O PREFIXO TEM DE BATER COM O TIPO DECLARADO. Aceitar qualquer data URL
    // deixaria alguém declarar 'image/png' e mandar 'data:text/html;base64,'
    // — e a tela, que confia no campo `anexoTipo` para montar a tag <img>,
    // serviria HTML de volta para o navegador da outra parte.
    if (!conteudo.startsWith(prefixo)) {
      throw new BadRequestException(
        'O conteúdo do anexo não confere com o tipo informado.',
      );
    }

    const base64 = conteudo.slice(prefixo.length);

    // Base64 canônico: só o alfabeto padrão, comprimento múltiplo de 4 e no
    // máximo dois '=' no fim. Sem esta conferência a conta de tamanho abaixo
    // mente, porque ela deriva o tamanho do comprimento da string.
    if (base64.length === 0 || base64.length % 4 !== 0) {
      throw new BadRequestException('O anexo não é um base64 válido.');
    }

    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(base64)) {
      throw new BadRequestException('O anexo não é um base64 válido.');
    }

    // TAMANHO CALCULADO, NÃO MEDIDO. Um Buffer.from(base64, 'base64') só para
    // ler `.length` alocaria os megabytes inteiros na memória do processo —
    // que é justamente o que um envio malicioso quer. A conta é exata: cada 4
    // caracteres viram 3 bytes, menos o preenchimento do fim.
    const preenchimento = base64.endsWith('==')
      ? 2
      : base64.endsWith('=')
        ? 1
        : 0;
    const bytes = (base64.length / 4) * 3 - preenchimento;

    if (bytes > LIMITE_ANEXO_BYTES) {
      throw new BadRequestException(
        'A imagem deve ter no máximo 2 MB. Reduza a resolução e tente novamente.',
      );
    }

    return {
      tipo,
      nome: this.sanitizarNome(anexo.nome, tipo),
      conteudo,
    };
  }

  /**
   * O nome do arquivo é só rótulo e nome de download — mas é um rótulo que
   * veio de fora. Fica só o nome-base: caminho, separador e '..' saem, para o
   * dia em que a issue #3 trocar a data URL por arquivo em disco e este mesmo
   * campo virar nome de arquivo de verdade.
   */
  private sanitizarNome(nome: string, tipo: TipoAnexoAceito) {
    const semCaminho = (nome ?? '').split(/[\\/]/).pop() ?? '';

    const limpo = semCaminho
      // Controle, aspas e o resto do que atrapalha em cabeçalho HTTP e em
      // nome de arquivo no Windows.
      .replace(CARACTERES_PROIBIDOS_NO_NOME, '')
      .replace(/\.{2,}/g, '.')
      .trim()
      .slice(0, 200);

    if (limpo.length > 0 && limpo !== '.') {
      return limpo;
    }

    // Nome que sobrou vazio depois da limpeza ainda precisa de um rótulo.
    const extensao = tipo.split('/')[1] ?? 'img';
    return `imagem.${extensao}`;
  }

  /**
   * Achata a mensagem para a tela. `temAnexo` existe porque `anexoConteudo`
   * nunca sai destas rotas: sem ele, o cliente não teria como saber que vale
   * a pena chamar GET /mensagens/anexo/:id.
   */
  private mapearMensagem(m: MensagemSelecionada) {
    return {
      id: m.id,
      coletaId: m.coletaId,
      remetenteId: m.remetenteId,
      tipo: m.tipo,
      evento: m.evento,
      texto: m.texto,
      temAnexo: m.anexoTipo !== null,
      anexoTipo: m.anexoTipo,
      anexoNome: m.anexoNome,
      criadoEm: m.criadoEm,
      remetente: m.remetente,
    };
  }
}
