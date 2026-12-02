import {
  BadRequestException,
  ForbiddenException,
  HttpException,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
  forwardRef,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { PagamentosService } from '../pagamentos/pagamentos.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';
import { NotificacoesService } from '../notificacoes/notificacoes.service';
import type { MensagemEvento } from '@prisma/client';
import { DefinirLogisticaDto } from './dto/definir-logistica.dto';
import {
  calcularFechamento,
  fechamentoEmReais,
  paraCentavos,
  paraReais,
  type TipoLogisticaFinanceiro,
} from '../comum/calculo-financeiro';
import { modoExato, type ModoTransporte } from '../comum/modo-transporte';

// ============================================================
// CONSTANTES CONFIGURÁVEIS — Fácil de alterar
// ============================================================
const TEMPO_LIMITE_COMPRA_MINUTOS = 30;
const TEMPO_LIMITE_COM_TRANSPORTE_MINUTOS: number | null = null; // null = sem limite
const MAX_RODADAS_NEGOCIACAO = 5;
const TEMPO_EXPIRACAO_PROPOSTA_HORAS = 48;

/**
 * Prazo do vendedor para aceitar ou recusar a compra depois que o comprador
 * escolhe data e hora.
 *
 * Os 30 minutos de `aceitarPrecoFixo` valem para o trecho em que a bola está
 * com o comprador. Mantê-los correndo durante a espera do vendedor mata
 * operação legítima: quem demora é o outro lado, e o comprador perde a compra
 * sem ter feito nada. 48 h é o mesmo prazo já usado para propostas.
 */
export const PRAZO_ACEITE_VENDEDOR_HORAS = 48;

/**
 * Mensagem única para quando a entrega é confirmada antes do pagamento.
 *
 * Fica em constante porque é ela que a tela mostra ao comprador, e o texto
 * precisa dizer para onde ir — "pagamento pendente" sozinho não ajuda ninguém.
 *
 * O texto diz explicitamente que a entrega já a caminho não impede o
 * pagamento: a compra que estava em trânsito quando este processo entrou no ar
 * não tem linha de pagamento nenhuma, e quem lesse "conclua o pagamento" sem
 * essa ressalva concluiria que perdeu a compra em vez de abrir a cobrança.
 */
const AVISO_PAGAMENTO_PENDENTE =
  'Esta compra ainda não tem pagamento concluído. Abra a cobrança em Minhas ' +
  'Compras e conclua o pagamento — mesmo que a entrega já esteja a caminho — ' +
  'para então confirmar o recebimento.';

/**
 * Por que a modalidade foi recusada, dito no modo da janela.
 *
 * Só as janelas cadastradas na regra de "Quem faz o transporte?" chegam aqui:
 * nelas a modalidade da compra TEM de ser uma das que a janela oferece (ver
 * `agendarColeta` e `definirLogistica`).
 */
const RECUSA_DO_MODO: Record<ModoTransporte, string> = {
  terceiro:
    'Neste horário o transporte é feito por uma transportadora. A forma de ' +
    'entrega desta compra é "Transportadora".',
  comprador:
    'Neste horário quem cuida do transporte é o comprador: escolha buscar o ' +
    'material com transporte próprio ou contratar uma transportadora.',
  vendedor:
    'Neste horário o vendedor entrega com transporte próprio. A forma de ' +
    'entrega desta compra é "O vendedor entrega".',
};

/**
 * AS FOTOS FICAM NO BANCO NAS LEITURAS DO FLUXO DE COMPRA.
 *
 * `coleta.fotos` (a prova de recebimento) e `material.fotos` (as fotos do
 * anúncio) são imagens em base64 de até 2 MB cada. Nenhum passo da compra lê
 * uma delas — a confirmação de entrega GRAVA a prova, não a lê —, mas toda
 * leitura sem recorte trazia as duas colunas inteiras do MySQL a cada clique
 * de aceitar, agendar ou pagar. Desde 02/12/2026 elas não vêm: `omit` nas
 * leituras e nas respostas das escritas, e `select: { id: true }` nas escritas
 * cujo resultado ninguém usa (o `update` do Prisma devolve a linha inteira).
 *
 * Quem precisa delas lê à parte: a leitura do card (para os participantes) e o
 * painel de administração, que conta as fotos de entrega no próprio banco.
 */
const SEM_FOTOS = { fotos: true } as const;
const MATERIAIS_SEM_FOTOS = { omit: SEM_FOTOS } as const;

/** "R$ 1.234,50": para os textos das notificações novas. */
function emReais(valor: unknown): string {
  const n = Number(valor);
  return (
    'R$ ' +
    (Number.isFinite(n) ? n : 0).toLocaleString('pt-BR', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    })
  );
}

@Injectable()
export class ComprasService {
  private readonly log = new Logger(ComprasService.name);

  constructor(
    private readonly prisma: PrismaService,
    // forwardRef porque os dois módulos se chamam: compras libera o pagamento
    // na confirmação do recebimento, e pagamentos manda criar o card de
    // transporte quando o valor entra em custódia.
    @Inject(forwardRef(() => PagamentosService))
    private readonly pagamentos: PagamentosService,
    // SEM forwardRef, de propósito: MensagensModule não importa módulo nenhum
    // (não tem sequer array `imports`), então não há como ele fechar ciclo com
    // compras. É o mesmo raciocínio já escrito em coletas.module.ts: usar
    // forwardRef onde não é preciso esconde o ciclo de verdade no dia em que
    // ele aparecer.
    //
    // O que entra aqui é SÓ o serviço de sistema, e não o MensagensService
    // inteiro. Compras não tem o que fazer com `create` nem `findByColeta`; o
    // único método que chega até aqui não lança e não devolve nada, então o
    // chat não consegue, por acidente, derrubar uma compra.
    private readonly mensagensSistema: MensagensSistemaService,
    // SEM forwardRef, e a verificação foi feita, não assumida:
    // NotificacoesModule não tem array `imports` — não importa módulo nenhum,
    // logo não pode fechar ciclo com este nem com qualquer outro. (O acesso
    // dele ao Prisma vem de PrismaModule, que é `@Global`.) Além disso
    // ComprasModule JÁ importava NotificacoesModule antes desta entrega.
    //
    // Mesmo critério de MensagensModule, algumas linhas acima: forwardRef onde
    // não é preciso esconde o ciclo de verdade no dia em que ele aparecer.
    private readonly notificacoes: NotificacoesService,
  ) {}

  /**
   * A rede de segurança entre este serviço e o chat.
   *
   * `MensagensSistemaService.registrar` JÁ promete nunca lançar, e ainda assim
   * toda chamada daqui passa por este try. O motivo é o mesmo já escrito em
   * pagamentos.service.ts sobre a emissão de documentos: a promessa é DO OUTRO
   * SERVIÇO e pode ser quebrada numa refatoração distante daqui, e o efeito de
   * quebrá-la seria derrubar um aceite, um cancelamento ou uma confirmação de
   * recebimento que JÁ estão gravados no banco. Depender da promessa alheia
   * para não derrubar uma operação dessas é frágil demais para o preço de um
   * try/catch.
   *
   * O catch é silencioso AQUI, e não no sistema: quem registra a falha no log
   * é o próprio MensagensSistemaService. Logar de novo só duplicaria o ruído.
   */
  private async registrarNaConversa(
    coletaId: number,
    evento: MensagemEvento,
    texto: string,
    atorId?: number | null,
  ) {
    try {
      await this.mensagensSistema.registrar(coletaId, evento, texto, atorId);
    } catch {
      // Intencionalmente engolido. Ver o bloco acima.
    }
  }

  // ============================================================
  // COMPRA DIRETA — Preço Fixo
  // ============================================================

  async aceitarPrecoFixo(coletaId: number, compradorId: number) {
    const coleta = await this.getColetaValidaParaCompra(coletaId, compradorId);

    if (!['fixo', 'fixo_negociavel'].includes(coleta.modeloPreco)) {
      throw new BadRequestException(
        'Esta coleta não tem preço fixo. Use o endpoint de proposta.',
      );
    }

    const expiraEm = new Date();
    expiraEm.setMinutes(expiraEm.getMinutes() + TEMPO_LIMITE_COMPRA_MINUTOS);

    const updated = await this.prisma.coleta.update({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      data: {
        compradorId,
        status: 'negociando',
        precoFinal: coleta.precoSugerido,
        expiraEm,
      },
      include: {
        gerador: { select: { id: true, nomeCompleto: true } },
        materiais: MATERIAIS_SEM_FOTOS,
      },
    });

    // Notificação para o gerador
    await this.criarNotificacao(
      coleta.geradorId,
      'compra_aceita',
      'Coleta aceita!',
      `O comprador aceitou sua coleta por R$ ${coleta.precoSugerido}. Aguardando agendamento.`,
      { coletaId, compradorId },
    );

    return updated;
  }

  // ============================================================
  // ENVIAR PROPOSTA — Modelo Variável ou Fixo+Negociável
  // ============================================================

  /**
   * Uma proposta de preço numa coleta, em qualquer rodada da negociação.
   *
   * A rota é a mesma para os quatro casos, de propósito: o app já chamava
   * `POST /compras/:coletaId/proposta` com `negociacaoPaiId` para contrapropor
   * (`ComprasApi.contrapropor`), e uma rota por caso obrigaria as telas a
   * saberem de antemão em que caso estão. Quem decide é a negociação-pai:
   *
   *   sem pai                         primeira proposta do comprador (rodada 1)
   *   vendedor, pai = proposta        CONTRAPROPOSTA (RF23): a proposta vira
   *     pendente do comprador         `contra_proposta` e nasce a do vendedor
   *   comprador, pai = contraproposta nova proposta em resposta: a
   *     pendente do vendedor          contraproposta vira `contra_proposta`
   *   comprador, pai = proposta dele  nova rodada depois de uma recusa (o
   *     recusada ou expirada          caminho que já existia)
   *
   * `contra_proposta` quer dizer "respondida com outra proposta": o valor de
   * enum já existia no banco e nunca tinha sido gravado.
   *
   * As rodadas formam uma cadeia (`negociacaoPaiId`) de no máximo
   * MAX_RODADAS_NEGOCIACAO. Na última rodada não cabe outra proposta: só
   * aceitar ou recusar.
   */
  async enviarProposta(
    coletaId: number,
    proponenteId: number,
    data: { valorProposto: number; justificativa?: string; negociacaoPaiId?: number },
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    const ehVendedor = coleta.geradorId === proponenteId;

    // O vendedor só propõe em resposta a uma proposta: contraproposta. Sem
    // pai, continua valendo a regra de sempre.
    if (ehVendedor && !data.negociacaoPaiId) {
      throw new ForbiddenException('Você não pode fazer proposta na sua própria coleta');
    }

    if (!['disponivel', 'negociando'].includes(coleta.status)) {
      throw new BadRequestException(
        `Coleta não está disponível para propostas (status: ${coleta.status})`,
      );
    }

    if (coleta.modeloPreco === 'fixo') {
      throw new BadRequestException(
        'Esta coleta tem preço fixo e não aceita propostas. Use o endpoint de aceitar.',
      );
    }

    // As telas já recusam valor vazio ou zero antes de enviar; o servidor
    // passa a recusar também, porque um valor desses aceito viraria o preço
    // final da compra.
    const valor = Number(data.valorProposto);
    if (!Number.isFinite(valor) || valor <= 0) {
      throw new BadRequestException('Informe um valor de proposta maior que zero.');
    }

    // Quem é o comprador desta cadeia: o próprio proponente, menos na
    // contraproposta, em que é o dono da proposta respondida.
    let compradorDaCadeia: number = proponenteId;
    let tipo: 'inicial' | 'contraproposta' | 'resposta' | 'nova_rodada' = 'inicial';
    let pai: {
      id: number;
      coletaId: number;
      proponenteId: number;
      rodada: number;
      status: string;
      expiraEm: Date;
      negociacaoPai: { id: number; proponenteId: number } | null;
    } | null = null;

    if (data.negociacaoPaiId) {
      pai = await this.buscarNegociacaoComPai(data.negociacaoPaiId);

      if (!pai) {
        throw new NotFoundException('Negociação pai não encontrada');
      }

      if (pai.coletaId !== coletaId) {
        throw new BadRequestException('Esta negociação não pertence a esta coleta.');
      }

      if (pai.rodada >= MAX_RODADAS_NEGOCIACAO) {
        throw new BadRequestException(
          `Limite de ${MAX_RODADAS_NEGOCIACAO} rodadas de negociação atingido. ` +
            'Na última rodada só é possível aceitar ou recusar.',
        );
      }

      const paiDoVendedor = pai.proponenteId === coleta.geradorId;

      if (ehVendedor) {
        if (paiDoVendedor) {
          throw new BadRequestException(
            'Esta proposta é sua. A contraproposta responde a uma proposta do comprador.',
          );
        }
        await this.exigirPendenteNoPrazo(pai);
        compradorDaCadeia = pai.proponenteId;
        tipo = 'contraproposta';
      } else if (paiDoVendedor) {
        // Só o comprador a quem a contraproposta foi feita responde a ela.
        if (pai.negociacaoPai?.proponenteId !== proponenteId) {
          throw new ForbiddenException('Esta contraproposta não foi feita para você.');
        }
        await this.exigirPendenteNoPrazo(pai);
        tipo = 'resposta';
      } else if (pai.proponenteId === proponenteId) {
        // O caminho antigo: nova rodada depois de o vendedor recusar (ou de o
        // prazo vencer). Proposta ainda aberta, aceita ou já respondida com
        // contraproposta não abre rodada nova por aqui.
        if (pai.status === 'contra_proposta') {
          throw new BadRequestException(
            'O vendedor respondeu a esta proposta com outro valor. Responda à contraproposta dele.',
          );
        }
        if (!['recusada', 'expirada'].includes(pai.status)) {
          throw new BadRequestException(
            `Esta proposta não pode receber nova rodada (status: ${pai.status}).`,
          );
        }
        tipo = 'nova_rodada';
      } else {
        throw new ForbiddenException('Esta negociação não é sua.');
      }
    }

    // Coleta já fechada com outra pessoa (compra pelo preço anunciado) não
    // recebe proposta: aceitá-la depois trocaria o comprador de uma compra que
    // já tem dono.
    if (coleta.compradorId && coleta.compradorId !== compradorDaCadeia) {
      throw new BadRequestException('Esta coleta já foi fechada com outro comprador.');
    }

    const expiraEm = new Date();
    expiraEm.setHours(expiraEm.getHours() + TEMPO_EXPIRACAO_PROPOSTA_HORAS);
    const rodada = pai ? pai.rodada + 1 : 1;

    const negociacao = await this.prisma.$transaction(async (tx) => {
      // A proposta respondida fecha ANTES de a nova nascer, e só se ainda
      // estiver pendente: duas respostas ao mesmo tempo (dois cliques, duas
      // abas) não podem abrir duas rodadas a partir do mesmo pai.
      if (pai && (tipo === 'contraproposta' || tipo === 'resposta')) {
        const fechada = await tx.negociacao.updateMany({
          where: { id: pai.id, status: 'pendente' },
          data: { status: 'contra_proposta', respondidaEm: new Date() },
        });
        if (fechada.count === 0) {
          throw new BadRequestException('Esta proposta acabou de ser respondida.');
        }
      }

      return tx.negociacao.create({
        data: {
          coletaId,
          proponenteId,
          valorProposto: valor,
          justificativa: data.justificativa || null,
          negociacaoPaiId: pai ? pai.id : null,
          rodada,
          expiraEm,
        },
        include: {
          proponente: { select: { id: true, nomeCompleto: true } },
          coleta: { select: { id: true, enderecoOrigem: true } },
        },
      });
    });

    // Atualizar status da coleta se ainda estava disponível
    if (coleta.status === 'disponivel') {
      await this.prisma.coleta.update({
        where: { id: coletaId },
        select: { id: true },
        data: { status: 'negociando' },
      });
    }

    if (tipo === 'contraproposta') {
      // `nova_negociacao` é o tipo que já existe para "chegou proposta": a
      // contraproposta é exatamente isso, vista do outro lado.
      await this.criarNotificacao(
        compradorDaCadeia,
        'nova_negociacao',
        'Contraproposta do vendedor',
        `O vendedor sugeriu ${emReais(valor)} pela coleta. Aceite, recuse ou responda com outro valor` +
          (rodada >= MAX_RODADAS_NEGOCIACAO ? ' — esta é a última rodada.' : '.'),
        { coletaId, negociacaoId: negociacao.id, valorProposto: valor, rodada },
      );
    } else {
      // Notificação para o gerador
      await this.criarNotificacao(
        coleta.geradorId,
        'nova_negociacao',
        'Nova proposta recebida',
        `Você recebeu uma proposta de R$ ${data.valorProposto} para sua coleta.`,
        { coletaId, negociacaoId: negociacao.id, valorProposto: data.valorProposto, rodada },
      );
    }

    return negociacao;
  }

  /** A negociação com o proponente da negociação-pai (o comprador de uma contraproposta). */
  private buscarNegociacaoComPai(negociacaoId: number) {
    return this.prisma.negociacao.findUnique({
      where: { id: negociacaoId },
      include: { negociacaoPai: { select: { id: true, proponenteId: true } } },
    });
  }

  /**
   * A proposta precisa estar aberta para ser respondida. A vencida é gravada
   * como `expirada` na hora — o mesmo padrão de "verificar no request" do resto
   * do fluxo, porque não há agendador rodando.
   */
  private async exigirPendenteNoPrazo(negociacao: {
    id: number;
    status: string;
    expiraEm: Date;
  }) {
    if (negociacao.status !== 'pendente') {
      throw new BadRequestException(
        `Esta proposta já foi respondida (status: ${negociacao.status})`,
      );
    }

    if (new Date() > negociacao.expiraEm) {
      await this.prisma.negociacao.update({
        where: { id: negociacao.id },
        data: { status: 'expirada' },
      });
      throw new BadRequestException('Esta proposta expirou');
    }
  }

  // ============================================================
  // RESPONDER PROPOSTA (aceitar / recusar)
  // ============================================================

  /**
   * Aceita ou recusa uma rodada pendente.
   *
   * Responde quem NÃO propôs: o vendedor responde a proposta do comprador (o
   * caminho de sempre), e o comprador responde a contraproposta do vendedor.
   * As rotas são as mesmas para os dois lados — `PATCH
   * /compras/negociacao/:id/aceitar` e `/recusar` —, e o aceite tem um só
   * miolo (`aceitarNegociacao`): aceitar a contraproposta é o mesmo que o
   * vendedor aceitar uma proposta, com o preço da contraproposta.
   */
  async responderProposta(
    negociacaoId: number,
    userId: number,
    acao: 'aceitar' | 'recusar',
  ) {
    const negociacao = await this.prisma.negociacao.findUnique({
      where: { id: negociacaoId },
      include: {
        coleta: { omit: SEM_FOTOS },
        proponente: { select: { id: true, nomeCompleto: true } },
        negociacaoPai: { select: { id: true, proponenteId: true } },
      },
    });

    if (!negociacao) {
      throw new NotFoundException('Negociação não encontrada');
    }

    const vendedorId = negociacao.coleta.geradorId;
    const ehContraproposta = negociacao.proponenteId === vendedorId;
    const compradorId = ehContraproposta
      ? (negociacao.negociacaoPai?.proponenteId ?? null)
      : negociacao.proponenteId;

    if (ehContraproposta) {
      if (!compradorId || compradorId !== userId) {
        throw new ForbiddenException(
          'Só o comprador a quem a contraproposta foi feita pode respondê-la',
        );
      }
    } else if (vendedorId !== userId) {
      // Só o gerador (dono da coleta) responde a proposta do comprador.
      throw new ForbiddenException('Apenas o dono da coleta pode responder propostas');
    }

    await this.exigirPendenteNoPrazo(negociacao);

    if (acao === 'aceitar') {
      // Aceitar fecha a venda com este comprador. Coleta que já saiu da
      // negociação, ou que já tem outro comprador (compra pelo preço
      // anunciado), não pode ter o comprador trocado por um aceite tardio.
      if (!['disponivel', 'negociando'].includes(negociacao.coleta.status)) {
        throw new BadRequestException(
          `Coleta não está mais em negociação (status: ${negociacao.coleta.status})`,
        );
      }
      if (
        negociacao.coleta.compradorId &&
        negociacao.coleta.compradorId !== compradorId
      ) {
        throw new BadRequestException('Esta coleta já foi fechada com outro comprador.');
      }
      return this.aceitarNegociacao(negociacao, compradorId!, ehContraproposta);
    } else {
      return this.recusarNegociacao(negociacao, ehContraproposta);
    }
  }

  private async aceitarNegociacao(
    negociacao: any,
    compradorId: number,
    ehContraproposta: boolean,
  ) {
    const expiraEm = new Date();
    expiraEm.setMinutes(expiraEm.getMinutes() + TEMPO_LIMITE_COMPRA_MINUTOS);

    // Atualizar negociação
    await this.prisma.negociacao.update({
      where: { id: negociacao.id },
      data: {
        status: 'aceita',
        respondidaEm: new Date(),
      },
    });

    // Atualizar coleta. O comprador é sempre o da cadeia — numa contraproposta
    // quem propôs foi o vendedor, e gravá-lo como comprador seria vender a
    // coleta para o próprio dono.
    const coleta = await this.prisma.coleta.update({
      where: { id: negociacao.coletaId },
      omit: SEM_FOTOS,
      data: {
        compradorId,
        precoFinal: negociacao.valorProposto,
        expiraEm,
      },
      include: {
        materiais: MATERIAIS_SEM_FOTOS,
        gerador: { select: { id: true, nomeCompleto: true } },
      },
    });

    // As demais propostas se encerram aqui, e cada proponente é avisado.
    // Antes elas eram recusadas em massa sem notificação nenhuma: quem tinha
    // proposta em aberto ficava esperando indefinidamente uma resposta que o
    // sistema já sabia que não viria.
    const perdedores = await this.encerrarPropostasPerdedoras(
      negociacao.coletaId,
      compradorId,
    );

    if (ehContraproposta) {
      await this.criarNotificacao(
        negociacao.coleta.geradorId,
        'negociacao_aceita',
        'Contraproposta aceita!',
        `O comprador aceitou sua contraproposta de ${emReais(negociacao.valorProposto)}. ` +
          'Agora ele escolhe a data e o horário da coleta.',
        { coletaId: negociacao.coletaId, negociacaoId: negociacao.id },
      );
    } else {
      // Notificação para o comprador
      await this.criarNotificacao(
        negociacao.proponenteId,
        'negociacao_aceita',
        'Proposta aceita!',
        `Sua proposta de R$ ${negociacao.valorProposto} foi aceita! Escolha a data para agendamento.`,
        { coletaId: negociacao.coletaId, negociacaoId: negociacao.id },
      );
    }

    return {
      message: ehContraproposta
        ? 'Contraproposta aceita. Escolha a data e o horário da coleta.'
        : 'Proposta aceita com sucesso',
      coleta,
      expiraEm,
      propostasEncerradas: perdedores,
    };
  }

  /**
   * Encerra as propostas que ainda estavam pendentes numa coleta já fechada e
   * avisa cada proponente.
   *
   * O aviso é acolhedor de propósito: ninguém foi recusado por ter proposto
   * mal — a coleta simplesmente foi fechada com outra pessoa, e quem chegou
   * até aqui é exatamente o público que a plataforma quer de volta amanhã.
   *
   * Contraproposta pendente do vendedor para outro comprador também se
   * encerra, e quem é avisado é esse comprador (o dono da proposta que ela
   * respondia), nunca o vendedor.
   *
   * @returns quantos compradores foram avisados
   */
  private async encerrarPropostasPerdedoras(
    coletaId: number,
    vencedorId: number | null,
  ): Promise<number> {
    const pendentes = await this.prisma.negociacao.findMany({
      where: { coletaId, status: 'pendente' },
      select: {
        id: true,
        proponenteId: true,
        coleta: { select: { geradorId: true } },
        negociacaoPai: { select: { proponenteId: true } },
      },
    });

    if (pendentes.length === 0) return 0;

    // Fecha todas as pendências, inclusive as rodadas antigas de quem ganhou:
    // proposta em aberto numa coleta já vendida continuaria aparecendo como
    // "aguardando resposta" para sempre.
    await this.prisma.negociacao.updateMany({
      where: { id: { in: pendentes.map((n) => n.id) } },
      data: { status: 'recusada', respondidaEm: new Date() },
    });

    // O aviso vai só para quem não ficou com a coleta. Um mesmo comprador pode
    // ter mais de uma proposta em aberto (rodadas de negociação), então avisa
    // uma vez por pessoa.
    const avisados = new Set<number>();
    for (const proposta of pendentes) {
      const geradorId = proposta.coleta?.geradorId;
      const comprador =
        proposta.proponenteId === geradorId
          ? proposta.negociacaoPai?.proponenteId
          : proposta.proponenteId;
      if (!comprador || comprador === vencedorId || comprador === geradorId) continue;
      if (avisados.has(comprador)) continue;
      avisados.add(comprador);

      await this.criarNotificacao(
        comprador,
        'venda_fechada_outro',
        'Esta coleta foi fechada',
        'Obrigado pelo interesse nesta coleta — ela acabou de ser fechada com ' +
          'outro comprador. Seu interesse conta, e material novo aparece no ' +
          'mapa todo dia. Vale dar uma olhada por lá.',
        { coletaId, negociacaoId: proposta.id },
      );
    }

    return avisados.size;
  }

  private async recusarNegociacao(negociacao: any, ehContraproposta = false) {
    await this.prisma.negociacao.update({
      where: { id: negociacao.id },
      data: {
        status: 'recusada',
        respondidaEm: new Date(),
      },
    });

    // Verificar se há outras negociações pendentes
    const outrasPendentes = await this.prisma.negociacao.count({
      where: {
        coletaId: negociacao.coletaId,
        status: 'pendente',
      },
    });

    // Só devolve a coleta ao mercado se ela ainda não tiver comprador.
    //
    // Antes a devolução era incondicional: recusar uma proposta perdida numa
    // coleta já vendida por preço fixo apagava a compra fechada — zerava o
    // compradorId de quem tinha pago o preço cheio. A leitura é feita agora,
    // e não no snapshot de `responderProposta`, porque a compra pode ter
    // fechado entre uma coisa e outra.
    const coletaAgora = await this.prisma.coleta.findUnique({
      where: { id: negociacao.coletaId },
      select: { compradorId: true },
    });

    if (outrasPendentes === 0 && coletaAgora && !coletaAgora.compradorId) {
      await this.prisma.coleta.update({
        where: { id: negociacao.coletaId },
        select: { id: true },
        data: {
          status: 'disponivel',
          compradorId: null,
        },
      });
    }

    if (ehContraproposta) {
      // O comprador recusou o valor do vendedor: a negociação termina aqui. Se
      // quisesse continuar, ele teria respondido com outra proposta.
      await this.criarNotificacao(
        negociacao.coleta.geradorId,
        'negociacao_recusada',
        'Contraproposta recusada',
        `O comprador recusou sua contraproposta de ${emReais(negociacao.valorProposto)}.`,
        { coletaId: negociacao.coletaId, negociacaoId: negociacao.id },
      );

      return {
        message: 'Contraproposta recusada',
        podeReenviar: false,
        rodadaAtual: negociacao.rodada,
        maxRodadas: MAX_RODADAS_NEGOCIACAO,
      };
    }

    // Notificação para o comprador
    await this.criarNotificacao(
      negociacao.proponenteId,
      'negociacao_recusada',
      'Proposta recusada',
      `Sua proposta de R$ ${negociacao.valorProposto} foi recusada. Você pode enviar uma nova proposta.`,
      { coletaId: negociacao.coletaId, negociacaoId: negociacao.id },
    );

    return {
      message: 'Proposta recusada',
      podeReenviar: negociacao.rodada < MAX_RODADAS_NEGOCIACAO,
      rodadaAtual: negociacao.rodada,
      maxRodadas: MAX_RODADAS_NEGOCIACAO,
    };
  }

  // ============================================================
  // LISTAR NEGOCIAÇÕES
  // ============================================================

  /**
   * Grava como `expirada` a proposta pendente cujo prazo já passou.
   *
   * Sem agendador rodando, a lista mostraria "aguardando resposta" numa
   * proposta que ninguém mais pode aceitar — e a tela ofereceria botões que o
   * servidor ia recusar.
   */
  private async expirarVencidas(where: Record<string, unknown>) {
    await this.prisma.negociacao.updateMany({
      where: { ...where, status: 'pendente', expiraEm: { lt: new Date() } },
      data: { status: 'expirada' },
    });
  }

  /** Os campos de uma rodada que as telas mostram. */
  private static readonly CAMPOS_DA_RODADA = {
    id: true,
    rodada: true,
    proponenteId: true,
    valorProposto: true,
    justificativa: true,
    status: true,
    expiraEm: true,
    criadoEm: true,
    respondidaEm: true,
  } as const;

  /**
   * A contraproposta do vendedor a uma proposta, se houver: a filha cujo
   * proponente é outro. A filha do próprio comprador é a nova rodada depois de
   * uma recusa, e aparece na lista como item próprio.
   */
  private contrapropostaDe(proposta: {
    proponenteId: number;
    negociacoesFilhas?: Array<{ proponenteId: number } & Record<string, unknown>>;
  }) {
    const filha = (proposta.negociacoesFilhas ?? []).find(
      (f) => f.proponenteId !== proposta.proponenteId,
    );
    if (!filha) return null;
    const { proponenteId: _quem, ...rodada } = filha;
    return rodada;
  }

  /**
   * As propostas que o usuário fez como comprador, cada uma com a
   * contraproposta do vendedor (`contraproposta`), quando houver.
   *
   * A contraproposta vem ANINHADA, e não como item solto, de propósito: os
   * builds antigos do app e a web publicada leem cada item como "a minha
   * proposta" — um item do vendedor ali apareceria como proposta que o
   * comprador nunca fez. Aninhada, quem não a conhece só vê a proposta dele
   * com o status `contra_proposta`, que já tinha texto pronto nas telas.
   */
  async listarMinhasPropostas(userId: number) {
    await this.expirarVencidas({
      OR: [{ proponenteId: userId }, { negociacaoPai: { proponenteId: userId } }],
    });

    const propostas = await this.prisma.negociacao.findMany({
      where: { proponenteId: userId },
      include: {
        coleta: {
          select: {
            id: true,
            enderecoOrigem: true,
            status: true,
            modeloPreco: true,
            precoSugerido: true,
            quantidadeEstimada: true,
            materiais: { select: { categoria: true, descricao: true } },
            gerador: { select: { id: true, nomeCompleto: true, avatarUrl: true } },
          },
        },
        negociacoesFilhas: {
          select: ComprasService.CAMPOS_DA_RODADA,
          orderBy: { criadoEm: 'desc' },
        },
      },
      orderBy: { criadoEm: 'desc' },
    });

    return {
      data: propostas.map(({ negociacoesFilhas, ...proposta }) => ({
        ...proposta,
        contraproposta: this.contrapropostaDe({ ...proposta, negociacoesFilhas }),
      })),
      maxRodadas: MAX_RODADAS_NEGOCIACAO,
    };
  }

  /**
   * As propostas que compradores fizeram nas coletas do usuário, cada uma com
   * a contraproposta que ele mesmo fez (`contraproposta`), quando houver.
   *
   * As contrapropostas do vendedor NÃO entram como itens: a web publicada e os
   * builds antigos do app mostrariam a proposta do próprio vendedor com os
   * botões de aceitar e recusar — que o servidor recusaria, porque quem
   * responde a contraproposta é o comprador.
   */
  async listarPropostasRecebidas(userId: number) {
    await this.expirarVencidas({ coleta: { geradorId: userId } });

    const propostas = await this.prisma.negociacao.findMany({
      where: {
        coleta: { geradorId: userId },
        proponenteId: { not: userId },
      },
      include: {
        coleta: {
          select: {
            id: true,
            enderecoOrigem: true,
            status: true,
            quantidadeEstimada: true,
            materiais: { select: { categoria: true, descricao: true } },
          },
        },
        proponente: {
          select: { id: true, nomeCompleto: true, avatarUrl: true, cidade: true, estado: true },
        },
        negociacoesFilhas: {
          select: ComprasService.CAMPOS_DA_RODADA,
          orderBy: { criadoEm: 'desc' },
        },
      },
      orderBy: { criadoEm: 'desc' },
    });

    return {
      data: propostas.map(({ negociacoesFilhas, ...proposta }) => ({
        ...proposta,
        contraproposta: this.contrapropostaDe({ ...proposta, negociacoesFilhas }),
      })),
      maxRodadas: MAX_RODADAS_NEGOCIACAO,
    };
  }

  /**
   * As rodadas de uma negociação, em ordem (RF23: "registrando as rodadas da
   * negociação").
   *
   * Aceita o id de QUALQUER rodada: sobe pela `negociacaoPaiId` até a
   * primeira proposta e desce pelas filhas até a última. Só as duas partes
   * veem — o comprador da cadeia e o dono da coleta —, porque ali estão os
   * valores que cada um aceitou ou recusou.
   *
   * `podeResponder` diz se quem pergunta é quem deve responder a rodada
   * pendente, para a tela não oferecer botão que o servidor recusaria.
   */
  async listarRodadas(negociacaoId: number, userId: number) {
    const alvo = await this.prisma.negociacao.findUnique({
      where: { id: negociacaoId },
      include: { coleta: { select: { id: true, geradorId: true, status: true } } },
    });

    if (!alvo) {
      throw new NotFoundException('Negociação não encontrada');
    }

    // Uma consulta só, e a cadeia montada em memória: a coleta tem poucas
    // negociações, e subir e descer com uma consulta por rodada custaria até
    // dez idas ao banco.
    const todas = await this.prisma.negociacao.findMany({
      where: { coletaId: alvo.coletaId },
      include: { proponente: { select: { id: true, nomeCompleto: true } } },
      orderBy: [{ rodada: 'asc' }, { criadoEm: 'asc' }],
    });
    const porId = new Map(todas.map((n) => [n.id, n]));
    const doAlvo = porId.get(alvo.id);
    if (!doAlvo) {
      throw new NotFoundException('Negociação não encontrada');
    }

    const acima: typeof todas = [];
    let atual = doAlvo;
    // O limite de passos protege de um laço num dado corrompido à mão.
    for (let i = 0; i < todas.length && atual.negociacaoPaiId; i++) {
      const pai = porId.get(atual.negociacaoPaiId);
      if (!pai) break;
      acima.unshift(pai);
      atual = pai;
    }

    const abaixo: typeof todas = [];
    atual = doAlvo;
    for (let i = 0; i < todas.length; i++) {
      const filhas = todas.filter((n) => n.negociacaoPaiId === atual.id);
      if (filhas.length === 0) break;
      atual = filhas[filhas.length - 1];
      abaixo.push(atual);
    }

    const cadeia = [...acima, doAlvo, ...abaixo];
    const vendedorId = alvo.coleta.geradorId;
    const compradorId =
      cadeia[0].proponenteId !== vendedorId ? cadeia[0].proponenteId : null;

    if (userId !== vendedorId && userId !== compradorId) {
      throw new ForbiddenException('Você não participa desta negociação');
    }

    // A rodada vencida aparece como vencida, e fica gravada assim.
    const agora = new Date();
    const vencidas = cadeia.filter(
      (n) => n.status === 'pendente' && n.expiraEm < agora,
    );
    if (vencidas.length > 0) {
      await this.prisma.negociacao.updateMany({
        where: { id: { in: vencidas.map((n) => n.id) }, status: 'pendente' },
        data: { status: 'expirada' },
      });
      for (const n of vencidas) n.status = 'expirada';
    }

    const rodadas = cadeia.map((n) => ({
      id: n.id,
      rodada: n.rodada,
      proponenteId: n.proponenteId,
      papel: n.proponenteId === vendedorId ? 'vendedor' : 'comprador',
      proponente: n.proponente,
      valorProposto: n.valorProposto,
      justificativa: n.justificativa,
      status: n.status,
      criadoEm: n.criadoEm,
      respondidaEm: n.respondidaEm,
      expiraEm: n.expiraEm,
    }));

    const pendente = rodadas.find((r) => r.status === 'pendente') ?? null;
    const coletaAberta = ['disponivel', 'negociando'].includes(alvo.coleta.status);
    const podeResponder =
      !!pendente && coletaAberta && pendente.proponenteId !== userId;

    return {
      negociacaoId: alvo.id,
      coletaId: alvo.coletaId,
      compradorId,
      vendedorId,
      maxRodadas: MAX_RODADAS_NEGOCIACAO,
      rodadaAtual: rodadas[rodadas.length - 1].rodada,
      rodadas,
      pendente,
      podeResponder,
      podeContrapropor:
        podeResponder && pendente!.rodada < MAX_RODADAS_NEGOCIACAO,
    };
  }

  // ============================================================
  // AGENDAMENTO (Sprint 2)
  // ============================================================

  /**
   * O comprador escolhe data, hora E COMO O MATERIAL SAI, de uma vez só.
   *
   * O `tipoLogistica` passou a entrar aqui em 20/09/2026. Antes a escolha
   * acontecia só depois do aceite do vendedor, numa segunda tela, e o autor
   * relatou o efeito ao usar o sistema: ele escolhia a modalidade no card,
   * esperava o vendedor aceitar, e o sistema perguntava de novo — como se a
   * primeira resposta não tivesse existido.
   *
   * Quando a janela reservada oferece uma modalidade só, ela é adotada sem
   * perguntar nada: não há escolha a fazer, e transformar isso numa pergunta
   * é fabricar trabalho para o usuário.
   */
  async agendarColeta(
    coletaId: number,
    compradorId: number,
    disponibilidadeId: number,
    tipoLogistica?: string | null,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Verificar se o comprador é o dono da compra
    if (coleta.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador desta coleta');
    }

    // Verificar status válido para agendamento
    if (coleta.status !== 'negociando') {
      throw new BadRequestException(
        `Coleta não está em fase de agendamento (status: ${coleta.status})`,
      );
    }

    // Verificar expiração
    if (coleta.expiraEm && new Date() > coleta.expiraEm) {
      await this.verificarExpiracao(coletaId);
      throw new BadRequestException('Esta compra expirou por tempo limite');
    }

    // Buscar disponibilidade
    const disponibilidade = await this.prisma.disponibilidade.findUnique({
      where: { id: disponibilidadeId },
    });

    if (!disponibilidade) {
      throw new NotFoundException('Disponibilidade não encontrada');
    }

    if (disponibilidade.coletaId !== coletaId) {
      throw new BadRequestException('Esta disponibilidade não pertence a esta coleta');
    }

    if (disponibilidade.reservado) {
      throw new BadRequestException('Este horário já foi reservado');
    }

    // A leitura endurecida vem ANTES da reserva de propósito: janela antiga
    // pode ter `tiposLogistica` nulo, e ler direto como array quebrava com 500
    // depois de o slot já estar preso — o horário ficava reservado para uma
    // compra que a etapa da logística ia recusar de qualquer jeito.
    const tiposLogistica = this.lerTiposLogistica(disponibilidade.tiposLogistica);

    if (tiposLogistica.length === 0) {
      throw new BadRequestException(
        'Este horário foi cadastrado sem nenhuma forma de entrega. Escolha ' +
          'outro horário ou peça ao vendedor para revisar as datas do anúncio.',
      );
    }

    // A modalidade escolhida tem de pertencer à janela quando a janela foi
    // cadastrada na regra de "Quem faz o transporte?" (30/11/2026). Ali a
    // combinação É a decisão do vendedor — numa janela "Eu, o vendedor", uma
    // retirada pelo comprador seria outra operação, com outro valor. Recusar
    // aqui não prende ninguém: a conferência vem ANTES da reserva, e as telas
    // só oferecem o que a janela tem.
    //
    // Janela antiga (combinação fora das três) segue a regra de antes,
    // descrita mais abaixo: escolha fora dela é ignorada, não recusada.
    const escolhido = (tipoLogistica ?? '').trim();
    const modoDaJanela = modoExato(tiposLogistica);
    if (modoDaJanela && escolhido && !tiposLogistica.includes(escolhido)) {
      throw new BadRequestException(
        'Esta forma de transporte não é oferecida no horário escolhido. ' +
          RECUSA_DO_MODO[modoDaJanela],
      );
    }

    // Reservar o slot
    await this.prisma.disponibilidade.update({
      where: { id: disponibilidadeId },
      data: {
        reservado: true,
        reservadoPor: compradorId,
        reservadoEm: new Date(),
      },
    });

    // Montar data/hora do agendamento
    const dia = disponibilidade.dia;
    const horaInicio = disponibilidade.horaInicio;
    const agendadaPara = new Date(dia);
    agendadaPara.setHours(horaInicio.getHours(), horaInicio.getMinutes(), 0, 0);

    // A escolha da data NAO fecha mais a venda.
    //
    // Pelo processo reescrito, o vendedor precisa aceitar a compra depois que o
    // comprador escolhe data e hora — ele pode olhar o destino e concluir que
    // nao compensa. O status segue em 'negociando' com agendadaPara preenchido,
    // o que representa "aguardando aceite do vendedor", e so o aceite dele leva
    // a 'agendada'.
    //
    // O relogio e regravado aqui porque a partir deste ponto quem precisa agir
    // e o vendedor: o prazo de 30 minutos do comprador nao pode continuar
    // correndo contra uma espera que nao depende dele.
    const expiraEm = new Date();
    expiraEm.setHours(expiraEm.getHours() + PRAZO_ACEITE_VENDEDOR_HORAS);

    // A modalidade fica gravada JÁ AQUI, para não haver segunda pergunta.
    //
    // Duas fontes, nesta ordem: a que o comprador escolheu no card, e — se
    // ele não escolheu — a única que a janela oferece. Se a janela oferece
    // mais de uma e nada veio, aí sim fica nulo e a tela de Minhas Compras
    // pergunta, porque aí existe uma escolha de verdade a fazer.
    //
    // Na janela antiga, escolha fora do que ela oferece é IGNORADA, não
    // recusada: o agendamento segue, e a modalidade fica para a etapa
    // seguinte. Recusar o agendamento inteiro por causa disso travava o
    // comprador numa tela sem saída. (Nas janelas da regra nova a escolha
    // fora já foi recusada acima, antes da reserva.)
    //
    // Janela "O comprador" (retirada ou transportadora) sem escolha: fica
    // nula, e Minhas Compras faz a pergunta "Você tem transporte próprio?".
    const modalidadeDefinida =
      escolhido && tiposLogistica.includes(escolhido)
        ? escolhido
        : tiposLogistica.length === 1
          ? tiposLogistica[0]
          : null;

    const updated = await this.prisma.coleta.update({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      data: {
        agendadaPara,
        expiraEm,
        ...(modalidadeDefinida
          ? { tipoLogistica: modalidadeDefinida as any }
          : {}),
      },
      include: {
        materiais: MATERIAIS_SEM_FOTOS,
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
      },
    });

    // Notificação para o gerador
    await this.criarNotificacao(
      coleta.geradorId,
      'coleta_agendada',
      'Compra aguardando sua resposta',
      `Um comprador escolheu ${dia.toLocaleDateString('pt-BR')} para a coleta. ` +
        'Aceite ou recuse a compra.',
      { coletaId, disponibilidadeId, agendadaPara },
    );

    // Retornar com info dos tipos de logística disponíveis no slot
    return {
      message: 'Data enviada. Aguardando o vendedor aceitar a compra.',
      coleta: updated,
      expiraEm,
      prazoAceiteHoras: PRAZO_ACEITE_VENDEDOR_HORAS,
      agendamento: {
        dia: disponibilidade.dia,
        horaInicio: disponibilidade.horaInicio,
        horaFim: disponibilidade.horaFim,
        tiposLogistica,
        tipoUnico: tiposLogistica.length === 1 ? tiposLogistica[0] : null,
      },
    };
  }

  // ============================================================
  // TIPO DE ENTREGA / LOGÍSTICA (Sprint 3)
  // ============================================================

  /**
   * As cobrancas desta coleta que ainda prendem dinheiro.
   *
   * 'aguardando' e 'em_custodia' sao as duas situacoes vivas: na primeira o
   * comprador ainda pode pagar, na segunda ja pagou e o valor esta retido.
   * Qualquer outra situacao ja se encerrou e nao prende nada.
   */
  private async buscarPagamentosVivos(coletaId: number) {
    return this.prisma.pagamento.findMany({
      where: {
        coletaId,
        situacao: { in: ['aguardando', 'em_custodia'] as any },
      },
      orderBy: { id: 'desc' },
    });
  }

  /**
   * Encerra o dinheiro vivo de uma coleta que esta saindo do fluxo de compra.
   *
   * Em custodia o valor ja saiu do bolso do comprador, entao a volta e por
   * estorno; aguardando e cobranca que ninguem pagou, entao basta cancelar.
   */
  private async encerrarPagamentosVivos(
    coletaId: number,
    motivo: string,
    atorId?: number,
  ) {
    const vivos = await this.buscarPagamentosVivos(coletaId);
    if (vivos.length === 0) return;

    // O estorno resolve a linha em custodia da coleta inteira, entao roda uma
    // vez so — mesmo que alguma coleta antiga tenha mais de uma.
    if (vivos.some((p) => p.situacao === 'em_custodia')) {
      await this.pagamentos.estornar(coletaId, motivo, atorId);
    }

    for (const pendente of vivos.filter((p) => p.situacao === 'aguardando')) {
      // `cancelar` confere o dono da cobranca, e quem reverte aqui pode ser o
      // vendedor ou o proprio sistema na expiracao. Passar o comprador gravado
      // na propria linha mantem a conferencia de pe em vez de abrir uma porta
      // sem dono no modulo de pagamentos.
      await this.pagamentos.cancelar(pendente.id, pendente.compradorId);
    }
  }

  /**
   * `tipos_logistica` e coluna JSON: o Prisma devolve o array convertido, mas
   * linha gravada como texto volta string e janela antiga volta nula. Ler
   * direto como array derrubava a requisicao com erro 500 — e como definir a
   * logistica e hoje o unico caminho ate o pagamento, que e o portao de tudo, a
   * compra nao avancava de jeito nenhum. Mesma leitura endurecida de
   * coletas.service.
   */
  private lerTiposLogistica(valor: unknown): string[] {
    let bruto = valor;
    if (typeof bruto === 'string') {
      try {
        bruto = JSON.parse(bruto);
      } catch {
        return [];
      }
    }
    if (!Array.isArray(bruto)) return [];
    return bruto.filter((t): t is string => typeof t === 'string');
  }

  /**
   * Devolve a coleta ao mercado, desfazendo uma compra que nao se concluiu.
   *
   * Usado tanto pela desistencia do comprador quanto pela recusa do vendedor.
   * Libera a janela reservada: sem isso o horario ficava preso para sempre,
   * porque listarDisponibilidades filtra reservado = false.
   *
   * Encerrar o dinheiro vivo faz parte da reversao, e nao fica a cargo de quem
   * chama: a coleta volta ao mercado sem comprador, e uma cobranca aberta ou um
   * valor em custodia apontando para ela ficariam orfaos — ninguem mais teria
   * tela para cancelar nem contrapartida para entregar. Nenhuma coleta pode
   * voltar ao mercado com dinheiro preso atras dela.
   */
  private async reverterParaDisponivel(
    coletaId: number,
    motivo: string,
    atorId?: number,
  ) {
    await this.encerrarPagamentosVivos(coletaId, motivo, atorId);

    return this.prisma.$transaction(async (tx) => {
      await tx.disponibilidade.updateMany({
        where: { coletaId, reservado: true },
        data: { reservado: false, reservadoPor: null, reservadoEm: null },
      });

      return tx.coleta.update({
        where: { id: coletaId },
        omit: SEM_FOTOS,
        data: {
          status: 'disponivel',
          compradorId: null,
          precoFinal: null,
          agendadaPara: null,
          expiraEm: null,
          tipoLogistica: null,
        },
      });
    });
  }

  /**
   * Comprador desiste de uma compra ainda nao aceita pelo vendedor.
   *
   * Existe porque interromper a compra deixava a coleta presa: o comprador
   * ficava gravado e o card sumia do mercado sem que ninguem tivesse fechado
   * negocio. O comportamento esperado e o de qualquer marketplace — abandonou,
   * a oferta volta para todos.
   */
  async desistirCompra(coletaId: number, compradorId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador desta coleta');
    }

    if (coleta.status !== 'negociando') {
      throw new BadRequestException(
        'Só é possível desistir enquanto o vendedor não aceitou a compra.',
      );
    }

    await this.reverterParaDisponivel(
      coletaId,
      'Compra desfeita pelo comprador antes do aceite do vendedor.',
      compradorId,
    );

    return { message: 'Compra cancelada. A coleta voltou a ficar disponível.' };
  }

  /**
   * Vendedor aceita ou recusa a compra depois da escolha de data e hora.
   *
   * Etapa 4 do processo reescrito. A decisao e dele: pode olhar o destino e
   * concluir que e longe demais, que nao compensa o frete, ou qualquer outro
   * motivo.
   */
  async responderCompra(
    coletaId: number,
    geradorId: number,
    aceitar: boolean,
    motivo?: string,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.geradorId !== geradorId) {
      throw new ForbiddenException('Apenas o dono da coleta responde a compra');
    }

    if (coleta.status !== 'negociando' || !coleta.compradorId) {
      throw new BadRequestException('Não há compra aguardando resposta nesta coleta.');
    }

    if (!coleta.agendadaPara) {
      throw new BadRequestException(
        'O comprador ainda não escolheu data e hora.',
      );
    }

    const compradorId = coleta.compradorId;

    if (!aceitar) {
      await this.reverterParaDisponivel(
        coletaId,
        motivo
          ? `Compra recusada pelo vendedor: ${motivo}`
          : 'Compra recusada pelo vendedor.',
        geradorId,
      );

      await this.criarNotificacao(
        compradorId,
        'coleta_cancelada',
        'Compra não aceita',
        motivo
          ? `O vendedor não pôde aceitar esta compra: ${motivo}`
          : 'O vendedor não pôde aceitar esta compra desta vez. A coleta voltou a ficar disponível.',
        { coletaId },
      );

      // A conversa registra o desfecho depois de a coleta já ter voltado ao
      // mercado e de o comprador já ter sido avisado. Se a escrita falhar, o
      // que se perde é uma linha informativa — a recusa em si está feita.
      await this.registrarNaConversa(
        coletaId,
        'compra_cancelada',
        motivo
          ? `O vendedor não aceitou esta compra. Motivo: ${motivo}`
          : 'O vendedor não aceitou esta compra. A coleta voltou a ficar disponível para outros compradores.',
        geradorId,
      );

      return { message: 'Compra recusada. A coleta voltou a ficar disponível.' };
    }

    // O relógio morre no aceite.
    //
    // `expiraEm` foi gravado em agendarColeta como prazo DO VENDEDOR para
    // responder. Ele acabou de responder: o que sobrasse desse prazo passaria a
    // correr contra o comprador, e a compra já aceita expiraria no meio da
    // escolha da logística ou do pagamento — devolvendo ao mercado uma coleta
    // que já tem dono. A partir daqui quem manda é o fluxo de pagamento, não um
    // relógio herdado de outra etapa.
    const atualizada = await this.prisma.coleta.update({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      data: { status: 'agendada', expiraEm: null },
      include: {
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
        materiais: MATERIAIS_SEM_FOTOS,
      },
    });

    // A venda está fechada: nenhuma outra proposta desta coleta pode continuar
    // esperando resposta, e quem estava na fila merece saber disso.
    const propostasEncerradas = await this.encerrarPropostasPerdedoras(
      coletaId,
      compradorId,
    );

    await this.criarNotificacao(
      compradorId,
      'compra_aceita',
      'Compra aceita!',
      'O vendedor aceitou sua compra. Escolha agora como o material será retirado ou entregue.',
      { coletaId },
    );

    // O MARCO QUE ABRE A CONVERSA.
    //
    // Antes do aceite as duas partes nem são participantes uma da outra; é
    // daqui para a frente que o chat da coleta passa a fazer sentido, e esta
    // linha é a primeira coisa que os dois leem lá dentro. Fica DEPOIS do
    // update de status e das notificações, de propósito: o aceite já está
    // gravado e nada abaixo desta linha pode desfazê-lo.
    await this.registrarNaConversa(
      coletaId,
      'compra_aceita',
      'Compra aceita pelo vendedor. O próximo passo é o comprador escolher como o material será retirado ou entregue e fazer o pagamento.',
      geradorId,
    );

    // O comprador ainda não escolheu a modalidade, então o frete ainda não
    // entrou na conta: este é o piso da cobrança, o que ele pagaria buscando o
    // material. `definirLogistica` devolve o valor definitivo.
    const previa = fechamentoEmReais(
      calcularFechamento(coleta.precoFinal, coleta.precoFrete, 'retirada'),
    );

    return {
      message: 'Compra aceita.',
      coleta: atualizada,
      propostasEncerradas,
      pagamentoPendente: true,
      valorAPagar: previa.totalComprador,
      resumoFinanceiro: previa,
      proximaEtapa: 'definir_logistica',
    };
  }

  /**
   * Etapa 5: o comprador escolhe como o material chega até ele.
   *
   * Não cria mais o card de transporte. Pelo processo vigente o pagamento é o
   * portão: chamar transportadora antes dele seria mobilizar um terceiro para
   * uma operação que ainda pode não ser paga. Quem cria o card é a entrada do
   * pagamento em custódia, via `criarCardTransporte`.
   */
  async definirLogistica(
    coletaId: number,
    compradorId: number,
    data: DefinirLogisticaDto,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      include: { disponibilidades: { where: { reservadoPor: compradorId } } },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador desta coleta');
    }

    if (coleta.status !== 'agendada') {
      throw new BadRequestException(
        `Coleta não está em fase de definição de logística (status: ${coleta.status})`,
      );
    }

    // O status 'agendada' sozinho não segura nada: ele continua valendo
    // enquanto o Pix espera e continua valendo depois de pago. Trocar a
    // modalidade nesse intervalo muda o valor devido — o frete entra ou sai da
    // conta — e a cobrança aberta ficaria valendo para a modalidade errada.
    const agora = new Date();
    const cobrancaDePe = (await this.buscarPagamentosVivos(coletaId)).find(
      (p) => {
        if (p.situacao === 'em_custodia') return true;
        // Pix vencido segue gravado como 'aguardando' até alguém ler a coleta
        // de novo. Ele não cobra mais nada, então não pode travar a escolha.
        return !p.pixExpiraEm || p.pixExpiraEm > agora;
      },
    );

    // Reescolher a MESMA modalidade não muda valor nenhum, então passa: quem
    // recarrega a tela do pagamento não pode ficar preso por um clique repetido.
    if (cobrancaDePe && coleta.tipoLogistica !== data.tipoLogistica) {
      if (cobrancaDePe.situacao === 'em_custodia') {
        throw new BadRequestException(
          'Esta compra já foi paga e o valor está em custódia para a forma de ' +
            'entrega escolhida. Não é possível trocá-la depois do pagamento.',
        );
      }

      throw new BadRequestException(
        'Existe uma cobrança em aberto para esta compra. Cancele o pagamento ' +
          'em Minhas Compras antes de trocar a forma de entrega — o valor ' +
          'cobrado muda com ela.',
      );
    }

    // Verificar expiração
    if (coleta.expiraEm && new Date() > coleta.expiraEm) {
      if (coleta.tipoLogistica !== 'terceirizada') {
        await this.verificarExpiracao(coletaId);
        throw new BadRequestException('Esta compra expirou por tempo limite');
      }
    }

    // Validar tipo de logística contra o slot reservado
    const slotReservado = coleta.disponibilidades[0];
    if (slotReservado) {
      // `tiposLogistica` é coluna JSON e volta nula em janela antiga. Ler
      // direto como array estourava 500 bem aqui, no único caminho que leva ao
      // pagamento — e como o pagamento é o portão de tudo, a compra não
      // avançava de jeito nenhum.
      const tiposDisponiveis = this.lerTiposLogistica(
        slotReservado.tiposLogistica,
      );

      if (tiposDisponiveis.length === 0) {
        throw new BadRequestException(
          'O horário reservado não tem nenhuma forma de entrega cadastrada. ' +
            'Peça ao vendedor para revisar as datas do anúncio ou desista da ' +
            'compra para escolher outro horário.',
        );
      }

      // A janela NÃO barra mais a escolha da modalidade.
      //
      // Barrava, e o autor topou com isso em 20/09/2026: a compra parava com
      // "Tipo de logística 'retirada' não está disponível neste horário", sem
      // caminho nenhum para frente — a tela oferecia as três, o servidor
      // recusava depois, e o comprador ficava preso.
      //
      // A decisão dele, e é a certa: o horário cadastrado pelo vendedor diz
      // em que condições ELE consegue atender, e isso é motivo para impedir a
      // CONFIRMAÇÃO de uma retirada fora de hora — não para impedir o
      // comprador de escolher e seguir. A operação continua; a divergência
      // fica registrada para quem for executá-la resolver com a outra parte.
      //
      // EXCETO nas janelas da regra de "Quem faz o transporte?" (30/11/2026,
      // também decisão dele): ali a combinação é o que o vendedor decidiu
      // sobre o transporte e sobre o valor, e a modalidade da compra tem de
      // ser uma das dela — numa janela "O comprador" só cabem retirada ou
      // transportadora. A janela antiga continua com o aviso de sempre. As
      // telas publicadas não chegam aqui com escolha fora da janela nova: elas
      // gravam a modalidade já no agendamento, a partir da própria janela.
      const modoDaJanela = modoExato(tiposDisponiveis);
      if (modoDaJanela && !tiposDisponiveis.includes(data.tipoLogistica)) {
        throw new BadRequestException(RECUSA_DO_MODO[modoDaJanela]);
      }

      if (!tiposDisponiveis.includes(data.tipoLogistica)) {
        this.log.warn(
          `Coleta ${coletaId}: modalidade '${data.tipoLogistica}' fora do que a ` +
            `janela reservada oferece (${tiposDisponiveis.join(', ')}). ` +
            'Seguindo assim mesmo, por decisão de produto.',
        );
      }
    }

    // Contratar transportadora exige preço de frete, e quem informa esse preço
    // é o vendedor na criação do card. Anúncio publicado antes desta regra não
    // tem o valor, e zero aqui seria prometer frete grátis a um terceiro que
    // não concordou com isso.
    if (
      data.tipoLogistica === 'terceirizada' &&
      paraCentavos(coleta.precoFrete) <= 0
    ) {
      throw new BadRequestException(
        'O vendedor não informou um preço de frete neste anúncio, então não é ' +
          'possível contratar transporte por ele. Escolha retirar o material no ' +
          'local ou combinar a entrega com o vendedor.',
      );
    }

    // Atualizar coleta com tipo de logística
    const updateData: any = {
      tipoLogistica: data.tipoLogistica,
    };

    // Se terceirizada, estender/remover timer de expiração
    if (data.tipoLogistica === 'terceirizada') {
      updateData.expiraEm = null; // Remove limite (configurável via TEMPO_LIMITE_COM_TRANSPORTE_MINUTOS)
    }

    const updated = await this.prisma.coleta.update({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      data: updateData,
      include: {
        materiais: MATERIAIS_SEM_FOTOS,
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
      },
    });

    // A conta sai daqui pronta, em reais, para a tela só exibir. Recalcular
    // frete e comissão no front abriria espaço para a tela mostrar um valor e
    // a cobrança usar outro.
    const fechamento = calcularFechamento(
      coleta.precoFinal,
      coleta.precoFrete,
      data.tipoLogistica,
    );

    return {
      message: `Tipo de entrega definido: ${data.tipoLogistica}`,
      coleta: updated,
      resumoFinanceiro: fechamentoEmReais(fechamento),
      pagamentoPendente: true,
      valorAPagar: paraReais(fechamento.totalComprador),
      proximaEtapa: 'pagamento',
    };
  }

  /**
   * Cria a solicitação de transporte que as transportadoras enxergam.
   *
   * Público porque quem dispara isto agora é a entrada do pagamento em
   * custódia, e não mais a escolha da modalidade: chamar transportadora antes
   * do pagamento mobilizaria um terceiro para uma operação que ainda pode não
   * ser paga.
   */
  async criarCardTransporte(coletaId: number, solicitanteId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Idempotente de propósito: a confirmação do pagamento pode chegar mais de
    // uma vez (retentativa do provedor, reenvio da tela), e duas propostas para
    // a mesma coleta apareceriam como duas viagens no painel da transportadora.
    const existente = await this.prisma.propostaTransporte.findFirst({
      where: { coletaId, status: { in: ['pendente', 'aceita'] } },
    });

    if (existente) {
      return existente;
    }

    const proposta = await this.prisma.propostaTransporte.create({
      data: {
        coletaId,
        solicitanteId,
        // O valor já foi definido pelo vendedor e já foi pago pelo comprador:
        // não há o que negociar com a transportadora nesta etapa.
        modeloPrecoTransporte: 'fixo',
        valorFrete: coleta.precoFrete,
        status: 'pendente',
      },
    });

    // Notificar transportadoras (por enquanto, notificação genérica)
    // Em produção, filtrar por região/área de atuação
    await this.criarNotificacao(
      coleta.geradorId,
      'proposta_transporte',
      'Transporte solicitado',
      'O pagamento foi confirmado e a solicitação de transporte desta coleta já está no ar.',
      { coletaId, propostaTransporteId: proposta.id },
    );

    return proposta;
  }

  // ============================================================
  // FINALIZAÇÃO DA ENTREGA E PAGAMENTO (Sprint 4)
  // ============================================================

  /**
   * Confirmação de recebimento (etapa 9).
   *
   * Deixou de criar a `Transacao` — ela nasce no pagamento, com os valores que
   * o comprador efetivamente pagou. O que acontece aqui é a liberação da
   * custódia: o dinheiro parado desde a etapa 6 segue para o vendedor.
   */
  async finalizarEntrega(
    coletaId: number,
    userId: number,
    data: {
      quantidadeRealKg?: number;
      observacoes?: string;
      fotos?: string[];
    },
  ) {
    // A proposta de transporte deixou de ser carregada aqui: o frete já vem do
    // card do vendedor, e quem apura a comissão é o pagamento.
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      include: { materiais: MATERIAIS_SEM_FOTOS },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Só o comprador confirma o recebimento.
    //
    // Antes o vendedor também podia, e a foto só era exigida do comprador —
    // ou seja, o vendedor liberava o próprio repasse sem prova nenhuma de que
    // a entrega aconteceu. Com o valor em custódia isso é a garantia inteira
    // do comprador indo embora.
    if (coleta.compradorId !== userId) {
      throw new ForbiddenException(
        'Quem confirma o recebimento é o comprador, com a foto do material.',
      );
    }

    if (!['agendada', 'em_transito'].includes(coleta.status)) {
      throw new BadRequestException(
        `Não é possível finalizar entrega no status atual (${coleta.status})`,
      );
    }

    // O pagamento é o portão do processo: sem valor em custódia não há o que
    // liberar, e confirmar o recebimento antes dele deixaria o vendedor sem
    // garantia de receber. A mensagem é normalizada aqui porque é ela que a
    // tela mostra ao comprador, e precisa dizer para onde ele deve ir.
    try {
      await this.pagamentos.exigirPagamentoEmCustodia(coletaId);
    } catch (erro) {
      if (erro instanceof HttpException) {
        throw new BadRequestException(AVISO_PAGAMENTO_PENDENTE);
      }
      throw erro;
    }

    // A confirmação precisa de prova. Sem evidência ela vira palavra contra
    // palavra, e é ela que solta o dinheiro da custódia.
    const fotos = (data.fotos ?? []).filter(
      (f) => typeof f === 'string' && f.trim().length > 0,
    );

    if (fotos.length === 0) {
      throw new BadRequestException(
        'Anexe ao menos uma imagem comprovando o recebimento do material.',
      );
    }

    // Guardadas como data URL na propria coleta: o disco da hospedagem e
    // efemero e nao ha provedor de armazenamento ainda. O limite evita que um
    // anexo grande inche a linha.
    const LIMITE_POR_FOTO = 2 * 1024 * 1024;
    const excedente = fotos.find((f) => f.length > LIMITE_POR_FOTO);
    if (excedente) {
      throw new BadRequestException(
        'Cada imagem deve ter no máximo 2 MB. Reduza a resolução e tente novamente.',
      );
    }

    // Atualizar quantidade real nos materiais (se informado)
    if (data.quantidadeRealKg && coleta.materiais.length > 0) {
      await this.prisma.material.update({
        where: { id: coleta.materiais[0].id },
        data: { quantidadeRealKg: data.quantidadeRealKg },
      });
    }

    // Finalizar coleta
    const updated = await this.prisma.coleta.update({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      data: {
        status: 'finalizada',
        finalizadaEm: new Date(),
        expiraEm: null, // Remove timer
        ...(fotos.length > 0 ? { fotos } : {}),
      },
      include: {
        materiais: MATERIAIS_SEM_FOTOS,
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
        transportadora: { select: { id: true, nomeCompleto: true } },
      },
    });

    // Solta o dinheiro da custódia. A comissão já foi calculada e gravada no
    // pagamento; aqui só se confirma que a contrapartida chegou.
    const pagamento = await this.pagamentos.liberarPorEntregaConfirmada(
      coletaId,
      userId,
    );

    // Rede de segurança: a `Transacao` deveria ter nascido na aprovação do
    // pagamento. Se por algum motivo ela não existe, a compra não pode terminar
    // sem registro de comissão — o extrato ficaria com um buraco.
    let transacao = await this.prisma.transacao.findUnique({
      where: { coletaId },
    });

    if (!transacao) {
      await this.registrarTransacaoDoPagamento({
        coletaId,
        pagamentoId: (pagamento as any)?.id ?? null,
        tipoLogistica: coleta.tipoLogistica as TipoLogisticaFinanceiro,
      });
      transacao = await this.prisma.transacao.findUnique({ where: { coletaId } });
    }

    // Só o comprador chega aqui, então o vendedor é sempre quem precisa saber.
    await this.criarNotificacao(
      coleta.geradorId,
      'coleta_finalizada',
      'Coleta finalizada!',
      'O comprador confirmou o recebimento. O valor da venda foi liberado para você.',
      { coletaId },
    );

    // Último marco da conversa. Fica depois da liberação da custódia e do
    // registro da transação: o dinheiro já mudou de lado quando esta linha é
    // escrita, e uma falha aqui não pode voltar atrás nisso.
    await this.registrarNaConversa(
      coletaId,
      'entrega_confirmada',
      'O comprador confirmou o recebimento do material. O valor que estava guardado foi liberado para o vendedor e a compra está concluída.',
      userId,
    );

    return {
      message: 'Entrega finalizada com sucesso',
      coleta: updated,
      pagamento,
      transacao,
    };
  }

  // ============================================================
  // CÁLCULO DE COMISSÃO
  // ============================================================

  /**
   * Grava a `Transacao` da coleta com a conta fechada do dinheiro.
   *
   * Público para que o módulo de pagamentos chame na entrada em custódia: pelo
   * processo vigente a comissão é apurada no pagamento, com os valores que o
   * comprador de fato pagou, e não na entrega.
   *
   * A aritmética inteira vem de `calculo-financeiro`. Refazê-la aqui deixaria
   * o sistema livre para cobrar um valor e registrar outro, que foi exatamente
   * o que aconteceu enquanto a conta estava repetida em três lugares.
   *
   * É idempotente por `coletaId`: uma confirmação de pagamento repetida não
   * pode duplicar a comissão da plataforma.
   */
  async registrarTransacaoDoPagamento(params: {
    coletaId: number;
    pagamentoId?: number | null;
    tipoLogistica?: TipoLogisticaFinanceiro | null;
  }) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: params.coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (!coleta.compradorId) {
      throw new BadRequestException(
        'Esta coleta não tem comprador definido: não há transação a registrar.',
      );
    }

    // Na ausência da modalidade vale 'retirada', que é a única sem frete: supor
    // frete onde ninguém escolheu modalidade cobraria por um transporte que não
    // vai acontecer.
    const tipoLogistica: TipoLogisticaFinanceiro =
      params.tipoLogistica ??
      (coleta.tipoLogistica as TipoLogisticaFinanceiro) ??
      'retirada';

    const f = calcularFechamento(
      coleta.precoFinal,
      coleta.precoFrete,
      tipoLogistica,
    );

    const dados = {
      compradorId: coleta.compradorId,
      vendedorId: coleta.geradorId,
      transportadoraId: coleta.transportadoraId || null,
      pagamentoId: params.pagamentoId ?? null,
      tipoLogistica,
      valorCompra: paraReais(f.valorMaterial),
      comissaoComprador: paraReais(f.comissaoComprador),
      comissaoVendedor: paraReais(f.comissaoVendedor),
      // Só a modalidade terceirizada tem frete pago a terceiro; o frete que o
      // vendedor banca fica em coluna própria para a comissão de transporte
      // não ser cobrada duas vezes.
      valorFrete:
        f.fretePagoTerceiro > 0 ? paraReais(f.fretePagoTerceiro) : null,
      freteAbsorvidoVendedor:
        f.freteAbsorvidoVendedor > 0
          ? paraReais(f.freteAbsorvidoVendedor)
          : null,
      comissaoTransporte:
        f.comissaoTransporte > 0 ? paraReais(f.comissaoTransporte) : null,
      totalPlataforma: paraReais(f.totalPlataforma),
    };

    // Chamada repetida sem o id do pagamento não pode apagar o vínculo já
    // gravado: perder qual pagamento valeu obrigaria a adivinhar entre as
    // tentativas na hora de auditar o dinheiro.
    const atualizacao: any = { ...dados };
    if (params.pagamentoId === null || params.pagamentoId === undefined) {
      delete atualizacao.pagamentoId;
    }

    const transacao = await this.prisma.transacao.upsert({
      where: { coletaId: params.coletaId },
      create: { coletaId: params.coletaId, ...dados },
      update: atualizacao,
    });

    return {
      id: transacao.id,
      coletaId: transacao.coletaId,
      pagamentoId: transacao.pagamentoId,
      ...fechamentoEmReais(f),
    };
  }

  // ============================================================
  // CONSULTAR TRANSAÇÃO
  // ============================================================

  async getTransacao(coletaId: number, userId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      select: { compradorId: true, geradorId: true, transportadoraId: true },
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Só participantes podem ver a transação
    if (coleta.compradorId !== userId && coleta.geradorId !== userId && coleta.transportadoraId !== userId) {
      throw new ForbiddenException('Você não tem acesso a esta transação');
    }

    const transacao = await this.prisma.transacao.findUnique({
      where: { coletaId },
    });

    if (!transacao) {
      throw new NotFoundException('Transação não encontrada. A compra ainda não foi finalizada.');
    }

    // Os valores gravados são a verdade histórica desta compra: refazer o
    // cálculo aqui reescreveria, na tela, compras fechadas sob a regra antiga
    // de comissão. O que se faz é somar em centavos o que já está gravado, para
    // os derivados não nascerem com sobra de ponto flutuante.
    const valorCompra = paraCentavos(transacao.valorCompra);
    const comissaoComprador = paraCentavos(transacao.comissaoComprador);
    const comissaoVendedor = paraCentavos(transacao.comissaoVendedor);
    const comissaoTransporte = paraCentavos(transacao.comissaoTransporte);
    const fretePagoTerceiro = paraCentavos(transacao.valorFrete);
    const freteAbsorvidoVendedor = paraCentavos(transacao.freteAbsorvidoVendedor);

    // Nas duas modalidades com frete quem paga é sempre o comprador; o que
    // muda é quem recebe. Só uma das duas colunas vem preenchida por linha,
    // então a soma é o frete cobrado.
    const freteCobrado = fretePagoTerceiro + freteAbsorvidoVendedor;

    return {
      ...transacao,
      valorCompra: paraReais(valorCompra),
      comissaoComprador: paraReais(comissaoComprador),
      comissaoVendedor: paraReais(comissaoVendedor),
      valorFrete: transacao.valorFrete ? paraReais(fretePagoTerceiro) : null,
      freteAbsorvidoVendedor: transacao.freteAbsorvidoVendedor
        ? paraReais(freteAbsorvidoVendedor)
        : null,
      freteCobrado: paraReais(freteCobrado),
      comissaoTransporte: transacao.comissaoTransporte
        ? paraReais(comissaoTransporte)
        : null,
      totalPlataforma: paraReais(paraCentavos(transacao.totalPlataforma)),
      liquidoVendedor: paraReais(
        valorCompra -
          comissaoVendedor +
          (freteAbsorvidoVendedor > 0
            ? freteAbsorvidoVendedor - comissaoTransporte
            : 0),
      ),
      liquidoTransportadora: paraReais(
        fretePagoTerceiro > 0 ? fretePagoTerceiro - comissaoTransporte : 0,
      ),
      totalComprador: paraReais(valorCompra + comissaoComprador + freteCobrado),
    };
  }

  // ============================================================
  // VERIFICAÇÃO DE EXPIRAÇÃO (chamada em requests)
  // ============================================================

  async verificarExpiracao(coletaId: number): Promise<boolean> {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
    });

    if (!coleta || !coleta.expiraEm) return false;

    const agora = new Date();

    // Se tem transporte terceirizado e o limite é null (sem limite), não expira
    if (coleta.tipoLogistica === 'terceirizada' && TEMPO_LIMITE_COM_TRANSPORTE_MINUTOS === null) {
      return false;
    }

    if (agora > coleta.expiraEm) {
      // Compra paga não expira. O valor já saiu do bolso do comprador e está
      // em custódia: devolver a coleta ao mercado aqui criaria uma coleta
      // disponível com dinheiro parado atrás dela.
      const pago = await this.prisma.pagamento.count({
        where: {
          coletaId,
          situacao: { in: ['em_custodia', 'liberado'] },
        },
      });

      if (pago > 0) {
        return false;
      }

      // Expirou — cancelar.
      //
      // Reaproveita reverterParaDisponivel porque a limpeza manual que estava
      // aqui esquecia duas coisas: a janela reservada continuava presa (e
      // listarDisponibilidades só mostra reservado = false, então o horário
      // sumia para sempre) e agendadaPara ficava apontando para uma data que
      // ninguém mais tinha marcado.
      //
      // A cobrança ainda aberta (Pix que ninguém pagou) é cancelada dentro da
      // reversão: deixá-la viva devolveria a coleta ao mercado com um código de
      // pagamento válido nas mãos de quem já perdeu a compra.
      await this.reverterParaDisponivel(
        coletaId,
        'Compra expirada por tempo limite.',
      );

      // Notificar comprador
      if (coleta.compradorId) {
        await this.criarNotificacao(
          coleta.compradorId,
          'coleta_expirada',
          'Compra expirada',
          'Sua compra expirou por tempo limite. A coleta voltou a ficar disponível.',
          { coletaId },
        );
      }

      // Sem ator: ninguém cancelou, o prazo venceu sozinho. Passar o comprador
      // aqui diria que ele desistiu, que é outra coisa e tem outra tela.
      await this.registrarNaConversa(
        coletaId,
        'compra_cancelada',
        'A compra expirou por falta de resposta dentro do prazo. A coleta voltou a ficar disponível para outros compradores.',
        null,
      );

      return true;
    }

    return false;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  private async getColetaValidaParaCompra(coletaId: number, compradorId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      omit: SEM_FOTOS,
      include: { materiais: MATERIAIS_SEM_FOTOS },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.geradorId === compradorId) {
      throw new ForbiddenException('Você não pode comprar sua própria coleta');
    }

    // Permitir compra se está disponível ou negociando (propostas em andamento não bloqueiam compra direta)
    if (!['disponivel', 'negociando'].includes(coleta.status)) {
      throw new BadRequestException(
        `Coleta não está disponível para compra (status: ${coleta.status})`,
      );
    }

    // Uma coleta com comprador definido esta fechada, qualquer que seja o
    // status. A condicao anterior exigia status FORA de disponivel/negociando,
    // mas a guarda acima ja garantira que esta dentro — nunca disparava.
    //
    // Coleta em 'negociando' com compradorId nulo segue aberta de proposito:
    // sao apenas propostas em aberto, e o vendedor ainda vai escolher entre
    // elas. Varios compradores podem concorrer pela mesma coleta.
    if (coleta.compradorId && coleta.compradorId !== compradorId) {
      throw new BadRequestException(
        'Esta coleta já foi fechada com outro comprador.',
      );
    }

    return coleta;
  }

  /**
   * DELEGA para `NotificacoesService.criarSeQuiser` (issue #31).
   *
   * Este método era uma cópia literal do mesmo `prisma.notificacao.create`
   * que existia em pagamentos, transporte e documentos — quatro cópias da
   * mesma gravação. Agora ele é só a ponte: a assinatura ficou IGUAL de
   * propósito, e por isso as chamadas deste arquivo não mudaram nenhuma.
   *
   * Era esse o ponto. A preferência de notificação passou a ser respeitada em
   * 30 chamadas espalhadas por quatro serviços com quatro edições pequenas, em
   * vez de trinta.
   *
   * O método continua existindo, em vez de as chamadas irem direto ao serviço
   * novo: assim `this.notificacoes` tem um só ponto de uso por arquivo, e o
   * dia em que a criação precisar de mais alguma coisa (um lote, um
   * de-duplicador) tem um lugar óbvio para recebê-la.
   */
  private async criarNotificacao(
    usuarioId: number,
    tipo: string,
    titulo: string,
    mensagem: string,
    dados?: any,
  ) {
    await this.notificacoes.criarSeQuiser(
      usuarioId,
      tipo,
      titulo,
      mensagem,
      dados,
    );
  }
}
