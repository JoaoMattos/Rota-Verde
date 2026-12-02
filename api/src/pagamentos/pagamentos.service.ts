import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
  forwardRef,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { ComprasService } from '../compras/compras.service';
import {
  calcularFechamento,
  paraCentavos,
  paraReais,
  type TipoLogisticaFinanceiro,
} from '../comum/calculo-financeiro';
import { CriarPagamentoDto } from './dto/criar-pagamento.dto';
import {
  PROVEDOR_PAGAMENTO,
  ProvedorPagamento,
} from './provedores/provedor-pagamento';
import { DocumentosService } from '../documentos/documentos.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';
import { NotificacoesService } from '../notificacoes/notificacoes.service';
import type { MensagemEvento } from '@prisma/client';

/**
 * As situações do pagamento, iguais ao ENUM do banco.
 *
 * `em_custodia` não é `liberado` de propósito: o comprador paga antes de
 * receber, e o valor só segue para o vendedor quando ele confirma o
 * recebimento. Sem essa parada o comprador pagaria e ficaria sem garantia
 * nenhuma.
 */
type SituacaoPagamento =
  | 'aguardando'
  | 'em_custodia'
  | 'liberado'
  | 'recusado'
  | 'expirado'
  | 'estornado'
  | 'cancelado';

type AtorPagamento = 'comprador' | 'vendedor' | 'provedor' | 'sistema';

/** Situações em que a cobrança ainda está de pé e bloqueia uma segunda. */
const SITUACOES_VIVAS: SituacaoPagamento[] = ['aguardando', 'em_custodia'];

/** Situações que provam que o dinheiro desta coleta já passou pela custódia. */
const SITUACOES_PAGAS: SituacaoPagamento[] = ['em_custodia', 'liberado'];

/**
 * Os status de coleta em que cabe abrir uma cobrança.
 *
 * `agendada` é a fase normal de pagamento. `em_transito` entra por exceção, e
 * só para a compra que já estava em voo quando o pagamento virou portão do
 * processo: ela andou sem cobrança nenhuma e agora a confirmação de
 * recebimento exige valor em custódia. Sem esta porta essa compra não teria
 * como ser paga nem como terminar — ficaria presa em trânsito para sempre.
 *
 * A exceção é fechada em `criar`, que só a aceita enquanto nenhum pagamento
 * daquela coleta chegou à custódia.
 */
const STATUS_COBRAVEIS: string[] = ['agendada', 'em_transito'];

/** TINYINT não passa de 127, e a coluna `tentativa` é TINYINT. */
const MAX_TENTATIVA = 127;

/** A recusa da corrida entre duas abas do comprador. */
const MSG_COBRANCA_CONCORRENTE =
  'Já existe uma cobrança em aberto para esta compra. Conclua ou cancele essa cobrança antes de abrir outra.';

/**
 * Reconhece a violação de `uk_pagamento_vivo`, o índice único que o banco
 * mantém sobre a coleta enquanto a cobrança está viva.
 *
 * O erro é lido pelo código (`P2002`), e não por `instanceof` de uma classe do
 * Prisma, porque o `instanceof` depende do client gerado — e este serviço roda
 * em teste com um dublê de Prisma que não carrega o client.
 */
function ehViolacaoDeCobrancaViva(erro: unknown): boolean {
  return (erro as any)?.code === 'P2002';
}

@Injectable()
export class PagamentosService {
  constructor(
    private readonly prisma: PrismaService,
    // O adaptador entra por token: trocar de provedor é trocar uma linha no
    // módulo, sem que nada deste serviço mude.
    @Inject(PROVEDOR_PAGAMENTO)
    private readonly provedor: ProvedorPagamento,
    // forwardRef porque os dois módulos se chamam: a entrada em custódia manda
    // registrar a comissão e abrir o card de transporte, e a confirmação do
    // recebimento manda liberar o pagamento.
    @Inject(forwardRef(() => ComprasService))
    private readonly compras: ComprasService,
    // SEM forwardRef, de propósito: documentos depende do Prisma e do provedor
    // de emissão, e de mais nada. Não há ciclo com pagamentos, e usar
    // forwardRef onde não é preciso esconde o ciclo de verdade no dia em que
    // ele aparecer — é o mesmo raciocínio já escrito em coletas.module.ts.
    private readonly documentos: DocumentosService,
    // Também SEM forwardRef, pela razão mais forte que existe: MensagensModule
    // não tem array `imports`. Ele não importa módulo nenhum, logo não pode
    // fechar ciclo com ninguém. Se um dia isto só compilar com forwardRef, a
    // leitura certa não é acrescentá-lo — é procurar a dependência de volta
    // que alguém criou do chat para o pagamento.
    private readonly mensagensSistema: MensagensSistemaService,
    // SEM forwardRef, e a verificação foi feita, não assumida:
    // NotificacoesModule não tem array `imports` — não importa módulo nenhum,
    // logo não pode fechar ciclo com pagamentos. O acesso dele ao Prisma vem
    // de PrismaModule, que é `@Global`.
    private readonly notificacoes: NotificacoesService,
  ) {}

  // ============================================================
  // PROVEDOR ATIVO (rota pública)
  // ============================================================

  /**
   * Quem está processando o dinheiro.
   *
   * É público porque a advertência de simulação não pode depender de ter conta:
   * qualquer pessoa, inclusive quem avalia o trabalho, confere em um clique que
   * nenhum pagamento real acontece aqui.
   */
  descreverProvedor() {
    return this.provedor.descrever();
  }

  // ============================================================
  // ABRIR COBRANÇA
  // ============================================================

  async criar(coletaId: number, compradorId: number, dto: CriarPagamentoDto) {
    // O DTO ja garante que `meio` veio e que e um dos tres valores conhecidos.
    // A conferencia que sobra aqui e outra: o provedor LIGADO pode aceitar menos
    // meios do que o enum conhece.
    const meio = dto.meio;
    const cartaoTeste = dto.cartaoTeste;

    if (!this.provedor.meios.includes(meio)) {
      throw new BadRequestException(
        `O provedor ativo não aceita "${meio}". Meios aceitos: ${this.provedor.meios.join(', ')}.`,
      );
    }

    // Cartão sem cenário escolhido não tem como ser processado, e a saída não é
    // pedir o número: esta tela não recebe dado de cartão.
    if (meio !== 'pix' && !cartaoTeste) {
      throw new BadRequestException(
        'Escolha um dos cartões de teste publicados pelo provedor. Esta tela não aceita número de cartão.',
      );
    }

    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      // A cobrança não usa a prova de recebimento (base64 de até 2 MB por
      // foto): ela fica no banco.
      omit: { fotos: true },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador desta coleta');
    }

    if (!STATUS_COBRAVEIS.includes(coleta.status)) {
      throw new BadRequestException(
        `Esta compra não está em fase de pagamento (status: ${coleta.status}).`,
      );
    }

    // A porta do `em_transito` só vale para a compra que atravessou o deploy
    // sem cobrança. Ela abre enquanto nenhum pagamento desta coleta chegou à
    // custódia: no dia da migração isso é exatamente "nenhuma linha em
    // pagamento", e continua valendo depois de uma recusa de cartão — do
    // contrário a única saída da compra em voo se fecharia na primeira
    // tentativa frustrada. Quem já pagou e está a caminho não passa por aqui:
    // o que falta a essa compra é confirmar o recebimento, não pagar de novo.
    if (coleta.status === 'em_transito') {
      const jaPassouPelaCustodia = await this.prisma.pagamento.count({
        where: { coletaId, situacao: { in: SITUACOES_PAGAS as any } },
      });

      if (jaPassouPelaCustodia > 0) {
        throw new BadRequestException(
          'Esta compra já foi paga e está a caminho. Confirme o recebimento quando o material chegar.',
        );
      }
    }

    // Sem modalidade escolhida o valor não existe: o frete entra ou não entra na
    // conta conforme o comprador retire, receba do vendedor ou contrate
    // transportadora. Cobrar antes disso seria cobrar um número inventado.
    if (!coleta.tipoLogistica) {
      throw new BadRequestException(
        'Escolha antes como o material vai ser transportado: retirada, entrega pelo vendedor ou transportadora. O valor a pagar depende dessa escolha.',
      );
    }

    // Frete zero na terceirizada é a transportadora viajando de graça: o
    // comprador pagaria só o material e quem carregasse não receberia nada.
    // Quem cai aqui é a coleta antiga, criada antes de o frete morar no card do
    // vendedor — a migração copia o valor da proposta aceita, e o que sobrar sem
    // valor precisa voltar para o vendedor definir, e não virar cobrança errada.
    if (
      coleta.tipoLogistica === 'terceirizada' &&
      paraCentavos(coleta.precoFrete) <= 0
    ) {
      throw new BadRequestException(
        'Esta compra é por transportadora, mas não tem valor de frete definido. Peça ao vendedor para informar o frete antes de pagar: cobrar frete zero deixaria a transportadora sem receber.',
      );
    }

    // Pix vencido é verificado na leitura, no mesmo padrão que o resto da
    // compra usa: não há agendador rodando, e sem isto uma cobrança morta
    // bloquearia a próxima para sempre.
    await this.expirarPixVencidos(coletaId);

    const vivo = await this.prisma.pagamento.findFirst({
      where: { coletaId, situacao: { in: SITUACOES_VIVAS as any } },
      orderBy: { id: 'desc' },
    });

    // Um pagamento vivo por coleta. Quem garante isso é o índice
    // `uk_pagamento_vivo` do banco; esta consulta existe porque ela sabe o meio
    // da cobrança aberta e dá a mensagem certa no caso comum.
    //
    // A escolha é recusar, e não devolver o que já existe: quem chama esta rota
    // está pedindo um meio de pagamento específico, e responder com a cobrança
    // Pix anterior a quem pediu cartão seria devolver outra coisa com cara de
    // sucesso. Para trocar de meio a tela cancela a cobrança aberta antes.
    if (vivo) {
      if (vivo.situacao === 'em_custodia') {
        throw new BadRequestException(
          'Esta compra já está paga. O valor fica em custódia até você confirmar o recebimento do material.',
        );
      }

      throw new BadRequestException(
        `Já existe uma cobrança em aberto para esta compra (${vivo.meio}). Conclua ou cancele essa cobrança antes de abrir outra.`,
      );
    }

    const tipoLogistica = coleta.tipoLogistica as TipoLogisticaFinanceiro;
    const fechamento = calcularFechamento(
      coleta.precoFinal,
      coleta.precoFrete,
      tipoLogistica,
    );

    if (fechamento.totalComprador <= 0) {
      throw new BadRequestException(
        'Esta compra não tem valor fechado. Combine o preço com o vendedor antes de pagar.',
      );
    }

    // A tentativa é numerada por coleta: recusa de cartão é comum, e sem o
    // número o extrato viraria uma pilha de linhas sem ordem entre elas.
    const anteriores = await this.prisma.pagamento.count({ where: { coletaId } });
    const tentativa = Math.min(anteriores + 1, MAX_TENTATIVA);

    const saida = await this.provedor.criarCobranca({
      referencia: `coleta-${coletaId}-t${tentativa}`,
      meio,
      valorCentavos: fechamento.totalComprador,
      descricao: `Compra de resíduo — coleta #${coletaId}`,
      parcelas: dto.parcelas,
      cartaoTeste,
    });

    const situacao: SituacaoPagamento =
      saida.resultado === 'aprovado'
        ? 'em_custodia'
        : saida.resultado === 'recusado'
          ? 'recusado'
          : 'aguardando';

    const pagamento = await this.gravarCobrancaExclusiva(coletaId, {
      coletaId,
      compradorId,
      vendedorId: coleta.geradorId,
      meio: meio as any,
      situacao: situacao as any,
      // Sai do provedor, não de constante daqui: no dia do provedor real o
      // aviso some da tela sozinho.
      simulado: this.provedor.simulado,
      provedor: this.provedor.nome,
      aviso: this.provedor.aviso,
      valorMaterial: paraReais(fechamento.valorMaterial),
      valorFrete:
        fechamento.freteCobrado > 0
          ? paraReais(fechamento.freteCobrado)
          : null,
      comissaoComprador: paraReais(fechamento.comissaoComprador),
      valorTotal: paraReais(fechamento.totalComprador),
      tipoLogistica: tipoLogistica as any,
      idExterno: saida.idExterno,
      pixCopiaECola: saida.pix?.copiaECola ?? null,
      pixExpiraEm: saida.pix?.expiraEm ?? null,
      cartaoBandeira: saida.cartao?.bandeira ?? null,
      cartaoFinal: saida.cartao?.final ?? null,
      cartaoParcelas: saida.cartao?.parcelas ?? null,
      autorizacao: saida.autorizacao ?? null,
      motivoRecusa: saida.motivoRecusa ?? null,
      tentativa,
      pagoEm: situacao === 'em_custodia' ? new Date() : null,
      encerradoEm: situacao === 'recusado' ? new Date() : null,
    });

    // A cobrança nasce da mão do comprador; o desfecho, quando vem na hora, é
    // do provedor. Duas linhas na trilha porque são dois atores diferentes.
    await this.registrarEvento(
      pagamento.id,
      null,
      'aguardando',
      'comprador',
      compradorId,
      `Cobrança aberta (${meio}), tentativa ${tentativa}.`,
    );

    if (situacao !== 'aguardando') {
      await this.registrarEvento(
        pagamento.id,
        'aguardando',
        situacao,
        'provedor',
        null,
        saida.motivoRecusa ?? saida.autorizacao ?? null,
      );
    }

    if (situacao === 'em_custodia') {
      await this.aoEntrarEmCustodia(pagamento);
    } else if (situacao === 'recusado') {
      await this.criarNotificacao(
        compradorId,
        'pagamento_recusado',
        'Pagamento recusado',
        saida.motivoRecusa ??
          'O provedor recusou a cobrança. Tente outro meio de pagamento.',
        { coletaId, pagamentoId: pagamento.id },
      );
    } else {
      // Quem está esperando é o vendedor: o transporte não sai do lugar até o
      // valor entrar em custódia.
      await this.criarNotificacao(
        coleta.geradorId,
        'pagamento_pendente',
        'Pagamento iniciado',
        'O comprador abriu a cobrança desta venda. O transporte segue assim que o pagamento for confirmado.',
        { coletaId, pagamentoId: pagamento.id },
      );
    }

    // Quem abre a cobrança é sempre o comprador, e é ele quem precisa do
    // copia-e-cola do Pix para pagar.
    return this.apresentar(pagamento, true);
  }

  /**
   * Grava a cobrança garantindo que ela é a única viva da coleta.
   *
   * A releitura acontece dentro da transação porque entre a consulta feita lá
   * em cima e este create cabe a segunda aba do comprador — e duas cobranças
   * aprovadas na mesma coleta são o comprador pagando duas vezes.
   *
   * Quem de fato garante a exclusividade é o índice `uk_pagamento_vivo`: a
   * consulta prévia ainda pode perder a corrida, o índice não. O `P2002` vira
   * recusa de negócio porque, deixado vazar, ele chegaria ao comprador como
   * erro 500 — e um 500 no botão "Pagar" convida exatamente a clicar de novo.
   */
  private async gravarCobrancaExclusiva(coletaId: number, dados: any) {
    try {
      return await this.prisma.$transaction(async (tx) => {
        const concorrente = await tx.pagamento.findFirst({
          where: { coletaId, situacao: { in: SITUACOES_VIVAS as any } },
          orderBy: { id: 'desc' },
        });

        if (concorrente) {
          throw new BadRequestException(MSG_COBRANCA_CONCORRENTE);
        }

        return tx.pagamento.create({ data: dados });
      });
    } catch (erro) {
      if (ehViolacaoDeCobrancaViva(erro)) {
        throw new BadRequestException(MSG_COBRANCA_CONCORRENTE);
      }

      throw erro;
    }
  }

  // ============================================================
  // CONSULTA
  // ============================================================

  /**
   * A cobrança mais recente da coleta, ou `null` quando ainda não houve
   * nenhuma.
   *
   * Devolve a última e não só a viva porque a tela precisa mostrar a recusa
   * para o comprador poder tentar outro meio.
   */
  async consultarPorColeta(coletaId: number, usuarioId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      select: {
        id: true,
        compradorId: true,
        geradorId: true,
        transportadoraId: true,
      },
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (
      coleta.compradorId !== usuarioId &&
      coleta.geradorId !== usuarioId &&
      coleta.transportadoraId !== usuarioId
    ) {
      throw new ForbiddenException(
        'Você não participa desta compra e não pode ver o pagamento dela.',
      );
    }

    await this.expirarPixVencidos(coletaId);

    const pagamento = await this.prisma.pagamento.findFirst({
      where: { coletaId },
      orderBy: { id: 'desc' },
    });

    if (!pagamento) {
      return null;
    }

    // Vendedor e transportadora veem a situação e os valores; o copia-e-cola e
    // o código de autorização saem da resposta deles em `apresentar`.
    return this.apresentar(pagamento, coleta.compradorId === usuarioId);
  }

  // ============================================================
  // CONFIRMAÇÃO DO PIX SIMULADO
  // ============================================================

  /**
   * Fecha o ciclo do Pix.
   *
   * Existe porque não há banco avisando que o dinheiro caiu. Num provedor real
   * quem chama o equivalente disto é o webhook dele, e esta rota sai da tela.
   */
  async confirmarSimulado(
    pagamentoId: number,
    compradorId: number,
    resultado?: 'aprovado' | 'recusado',
  ) {
    // A rota tem de deixar de existir sozinha no dia do provedor real.
    //
    // Ela aprova um pagamento a pedido do cliente: isso é aceitável enquanto
    // nenhum dinheiro se move, e é forjar cobrança no minuto seguinte à troca
    // do adaptador. 404, e não 403, porque não é permissão que falta — a rota
    // simplesmente não existe fora da simulação, e ninguém precisa descobrir
    // que ela existiu.
    if (!this.provedor.simulado) {
      throw new NotFoundException('Rota não encontrada.');
    }

    // A coleta vem junto porque é aqui que ela é reconferida: entre a abertura
    // do Pix e esta confirmação passam até trinta minutos, e nesse intervalo a
    // compra pode ter expirado e voltado ao mercado.
    const pagamento = await this.prisma.pagamento.findUnique({
      where: { id: pagamentoId },
      include: { coleta: { omit: { fotos: true } } },
    });

    if (!pagamento) {
      throw new NotFoundException('Pagamento não encontrado');
    }

    if (pagamento.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador deste pagamento');
    }

    if (pagamento.meio !== 'pix') {
      throw new BadRequestException(
        'Só a cobrança Pix é confirmada por aqui. O cartão responde na hora da cobrança.',
      );
    }

    if (pagamento.situacao !== 'aguardando') {
      throw new BadRequestException(
        `Esta cobrança não está aguardando pagamento (situação: ${pagamento.situacao}).`,
      );
    }

    if (pagamento.pixExpiraEm && new Date() > pagamento.pixExpiraEm) {
      await this.expirar(pagamento.id);
      throw new BadRequestException(
        'O código Pix venceu. Abra uma nova cobrança para pagar.',
      );
    }

    // A compra é reconferida antes de o valor entrar em custódia.
    //
    // A cobrança fica aberta meia hora, e nesse intervalo a coleta pode ter
    // expirado e voltado ao mercado, trocado de comprador ou perdido a
    // modalidade escolhida. Aprovar sem reconferir prenderia dinheiro numa
    // compra que não existe mais — e é justamente a custódia que faz esse
    // dinheiro ficar parado até alguém reclamar.
    const coleta = pagamento.coleta;

    if (!coleta || !coleta.ativo) {
      throw new BadRequestException(
        'Esta compra não está mais ativa e a cobrança não pode ser confirmada. Peça o cancelamento para não pagar por ela.',
      );
    }

    if (coleta.compradorId !== pagamento.compradorId) {
      throw new BadRequestException(
        'Esta compra não é mais sua: o prazo caiu e a coleta voltou ao mercado. Não confirme o pagamento.',
      );
    }

    // Os mesmos status que autorizam abrir a cobrança: barrar `em_transito`
    // aqui deixaria a compra antiga sem saída pelo Pix, que é o caminho que a
    // exceção existe para reabrir.
    if (!STATUS_COBRAVEIS.includes(coleta.status)) {
      throw new BadRequestException(
        `Esta compra não está mais em fase de pagamento (status: ${coleta.status}).`,
      );
    }

    if (!coleta.tipoLogistica) {
      throw new BadRequestException(
        'A modalidade de transporte desta compra foi desfeita. Escolha o transporte de novo antes de confirmar o pagamento.',
      );
    }

    const saida = await this.provedor.confirmarPix({
      idExterno: pagamento.idExterno,
      cenarioSimulado: resultado ?? 'aprovado',
    });

    const situacao: SituacaoPagamento =
      saida.resultado === 'aprovado' ? 'em_custodia' : 'recusado';

    // A contrapartida vem ANTES da aprovação.
    //
    // Gravar `em_custodia` primeiro e só então registrar a comissão e abrir o
    // transporte deixava, quando o efeito colateral estourava, um pagamento
    // aprovado sem nada do outro lado: dinheiro retido sem transação no extrato
    // e sem viagem contratada. Nesta ordem, um erro ali derruba a requisição com
    // a cobrança ainda `aguardando`, e o comprador confirma de novo sem que
    // ninguém precise consertar linha de banco na mão.
    if (situacao === 'em_custodia') {
      await this.contrapartidaDaCustodia(pagamento);
    }

    const atualizado = await this.prisma.pagamento.update({
      where: { id: pagamento.id },
      data: {
        situacao: situacao as any,
        autorizacao: saida.autorizacao ?? pagamento.autorizacao,
        motivoRecusa: saida.motivoRecusa ?? null,
        pagoEm: situacao === 'em_custodia' ? new Date() : null,
        encerradoEm: situacao === 'recusado' ? new Date() : null,
      },
    });

    await this.registrarEvento(
      pagamento.id,
      'aguardando',
      situacao,
      'provedor',
      null,
      saida.motivoRecusa ?? saida.autorizacao ?? null,
    );

    // O aviso sai depois da gravação: avisar "pagamento confirmado" e a linha
    // continuar `aguardando` seria pior do que não avisar.
    if (situacao === 'em_custodia') {
      await this.avisarCustodia(atualizado);
    } else {
      await this.criarNotificacao(
        pagamento.compradorId,
        'pagamento_recusado',
        'Pagamento recusado',
        saida.motivoRecusa ?? 'O Pix não foi compensado.',
        { coletaId: pagamento.coletaId, pagamentoId: pagamento.id },
      );
    }

    // Quem confirma é o comprador — a checagem de `compradorId` acima garante.
    return this.apresentar(atualizado, true);
  }

  // ============================================================
  // CANCELAMENTO PELO COMPRADOR
  // ============================================================

  /**
   * Desiste de uma cobrança que ainda não foi paga.
   *
   * É o caminho para trocar de meio de pagamento: sem isto a cobrança anterior
   * continuaria viva e bloquearia a nova.
   */
  async cancelar(pagamentoId: number, compradorId: number) {
    const pagamento = await this.prisma.pagamento.findUnique({
      where: { id: pagamentoId },
    });

    if (!pagamento) {
      throw new NotFoundException('Pagamento não encontrado');
    }

    if (pagamento.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador deste pagamento');
    }

    // Valor já em custódia não se cancela, se estorna: o dinheiro saiu da conta
    // do comprador e precisa voltar por onde entrou.
    if (pagamento.situacao !== 'aguardando') {
      throw new BadRequestException(
        `Só uma cobrança aguardando pagamento pode ser cancelada (situação: ${pagamento.situacao}).`,
      );
    }

    const atualizado = await this.prisma.pagamento.update({
      where: { id: pagamento.id },
      data: { situacao: 'cancelado' as any, encerradoEm: new Date() },
    });

    await this.registrarEvento(
      pagamento.id,
      'aguardando',
      'cancelado',
      'comprador',
      compradorId,
      'Cobrança cancelada pelo comprador.',
    );

    return this.apresentar(atualizado, true);
  }

  // ============================================================
  // PORTA PARA O MÓDULO DE COMPRAS
  // ============================================================

  /**
   * Confirma que existe valor em custódia nesta coleta.
   *
   * O pagamento é o portão do processo: sem ele a entrega não pode ser
   * confirmada, porque não haveria o que liberar para o vendedor.
   *
   * Devolve a linha do pagamento e lança `BadRequest` quando não há nenhuma.
   */
  async exigirPagamentoEmCustodia(coletaId: number) {
    await this.expirarPixVencidos(coletaId);

    const pagamento = await this.prisma.pagamento.findFirst({
      where: { coletaId, situacao: 'em_custodia' as any },
      orderBy: { id: 'desc' },
    });

    if (!pagamento) {
      throw new BadRequestException(
        'Esta compra não tem pagamento em custódia. Conclua o pagamento antes de seguir.',
      );
    }

    return pagamento;
  }

  /**
   * Solta a custódia quando o comprador confirma o recebimento.
   *
   * Só o comprador chega aqui de propósito: enquanto o dinheiro está retido é
   * ele quem tem algo a perder, e deixar o vendedor liberar o próprio repasse
   * apagaria a garantia inteira da custódia.
   */
  async liberarPorEntregaConfirmada(coletaId: number, compradorId: number) {
    const pagamento = await this.exigirPagamentoEmCustodia(coletaId);

    if (pagamento.compradorId !== compradorId) {
      throw new ForbiddenException(
        'Quem libera o valor da custódia é o comprador, ao confirmar o recebimento.',
      );
    }

    await this.provedor.liberar({
      idExterno: pagamento.idExterno,
      valorCentavos: paraCentavos(pagamento.valorTotal),
    });

    const agora = new Date();
    const atualizado = await this.prisma.pagamento.update({
      where: { id: pagamento.id },
      data: {
        situacao: 'liberado' as any,
        liberadoEm: agora,
        encerradoEm: agora,
      },
    });

    await this.registrarEvento(
      pagamento.id,
      'em_custodia',
      'liberado',
      'comprador',
      compradorId,
      'Recebimento confirmado pelo comprador.',
    );

    await this.criarNotificacao(
      pagamento.vendedorId,
      'pagamento_liberado',
      'Pagamento liberado',
      `O comprador confirmou o recebimento e o valor de R$ ${this.emReais(pagamento.valorTotal)} foi liberado.`,
      { coletaId, pagamentoId: pagamento.id },
    );

    // Só o comprador chega aqui, pela checagem de `compradorId` acima.
    return this.apresentar(atualizado, true);
  }

  /**
   * Devolve ao comprador o valor que está em custódia.
   *
   * É a contrapartida da custódia: se a operação morre depois de paga, o
   * dinheiro não pode ficar parado na plataforma. Fica público porque quem
   * cancela a coleta é outro módulo — nenhuma rota deste módulo estorna, e
   * estorno não é decisão do comprador sozinho.
   *
   * Sai de `em_custodia`, e só dali: cobrança ainda `aguardando` não teve
   * dinheiro nenhum retido e o caminho dela é `cancelar`; cobrança já
   * `liberado` virou repasse do vendedor e voltar atrás nisso é disputa, não
   * estorno automático.
   *
   * Devolve `null` quando não há nada em custódia — é o caso comum de cancelar
   * uma compra que nunca chegou a ser paga, e não é erro. Quem chama pode
   * ignorar o retorno; o que importa é que, havendo valor retido, ele volta.
   *
   * @param coletaId coleta cuja operação morreu
   * @param motivo   texto mostrado ao comprador e gravado na trilha (255 chars)
   * @param atorId   quem provocou o cancelamento, para a trilha; opcional
   */
  async estornar(coletaId: number, motivo: string, atorId?: number) {
    const pagamento = await this.prisma.pagamento.findFirst({
      where: { coletaId, situacao: 'em_custodia' as any },
      orderBy: { id: 'desc' },
    });

    if (!pagamento) {
      return null;
    }

    await this.provedor.estornar({
      idExterno: pagamento.idExterno,
      valorCentavos: paraCentavos(pagamento.valorTotal),
      motivo,
    });

    const atualizado = await this.prisma.pagamento.update({
      where: { id: pagamento.id },
      data: { situacao: 'estornado' as any, encerradoEm: new Date() },
    });

    await this.registrarEvento(
      pagamento.id,
      'em_custodia',
      'estornado',
      'sistema',
      atorId ?? null,
      motivo,
    );

    await this.criarNotificacao(
      pagamento.compradorId,
      'pagamento_estornado',
      'Pagamento estornado',
      `O valor desta compra foi devolvido. Motivo: ${motivo}`,
      { coletaId, pagamentoId: pagamento.id },
    );

    // Quem dispara o estorno é outro módulo, e o cancelamento pode ter partido
    // do vendedor: a resposta sai sem os campos do pagador. Eles não servem
    // mais para nada numa cobrança encerrada, e não é o vendedor quem precisa
    // deles.
    return this.apresentar(atualizado, false);
  }

  // ============================================================
  // INTERNO
  // ============================================================

  /**
   * O que acontece quando o dinheiro entra em custódia.
   *
   * A comissão é apurada aqui, com os valores que o comprador de fato pagou, e
   * não na entrega: era na entrega que ela rodava, e ali os números já podiam
   * não ser mais os mesmos da cobrança.
   *
   * O card de transporte também nasce aqui. Chamar transportadora antes do
   * pagamento mobilizaria um terceiro para uma operação que ainda pode não ser
   * paga.
   */
  private async aoEntrarEmCustodia(pagamento: any) {
    await this.contrapartidaDaCustodia(pagamento);
    await this.avisarCustodia(pagamento);
  }

  /**
   * O que precisa existir do outro lado do dinheiro retido: a comissão apurada
   * e, quando o frete foi cobrado de terceiro, a viagem contratada.
   *
   * Tudo decidido por `pagamento.tipoLogistica`, nunca pela coleta.
   *
   * A modalidade da coleta ainda pode mudar depois da cobrança; a que ficou
   * congelada na linha do pagamento é a que o comprador efetivamente pagou.
   * Olhar a coleta deixava os dois discordarem — e aí ou se contratava um frete
   * que ninguém cobrou, ou se deixava de contratar o frete que foi cobrado. A
   * modalidade congelada é a única fonte da verdade do dinheiro.
   *
   * A EMISSÃO DOS DOCUMENTOS TAMBÉM ENTRA AQUI, E POR UM MOTIVO DE ROTA.
   *
   * Há DOIS caminhos de entrada em custódia, e os dois passam por esta função:
   * `criar`, quando o cartão é aprovado na hora (chama `aoEntrarEmCustodia`), e
   * `confirmarSimulado`, quando o Pix é compensado (chama esta função direto).
   * Pendurar a emissão nos dois chamadores obrigaria a lembrar dos dois toda
   * vez, e o caminho esquecido só apareceria como "a compra paga de cartão não
   * tem nota" muito depois. Um ponto só, no lugar por onde o dinheiro sempre
   * passa.
   */
  private async contrapartidaDaCustodia(pagamento: any) {
    await this.compras.registrarTransacaoDoPagamento({
      coletaId: pagamento.coletaId,
      pagamentoId: pagamento.id,
      tipoLogistica: pagamento.tipoLogistica as TipoLogisticaFinanceiro,
    });

    if (pagamento.tipoLogistica === 'terceirizada') {
      await this.compras.criarCardTransporte(
        pagamento.coletaId,
        pagamento.compradorId,
      );
    }

    // A conversa recebe o marco do pagamento AQUI, e a posição é escolhida.
    //
    // Depois da contrapartida financeira: comissão e card de transporte já
    // estão gravados, então esta chamada não tem como atrapalhar nenhum dos
    // dois — e, se ela sumisse, o que se perde é um recado.
    //
    // E ANTES da emissão documental, que é o ponto menos óbvio: a emissão
    // escreve o próprio evento `documentos_emitidos` na mesma conversa, e a
    // ordem das linhas do chat é a ordem dos ids. Registrar o pagamento depois
    // da emissão faria a conversa mostrar "documentos emitidos" ACIMA de
    // "pagamento confirmado", contando a história ao contrário para quem lê.
    //
    // Isso NÃO desfaz a regra escrita logo abaixo. O que aquele bloco protege
    // é que a emissão seja a última coisa que pode FALHAR antes do `update` de
    // custódia; esta linha aqui não falha, por contrato do próprio serviço.
    const dados = dadosDoPagamento(pagamento);
    await this.registrarNaConversa(
      dados.coletaId,
      'pagamento_confirmado',
      'Pagamento confirmado. O valor fica guardado pela plataforma até o comprador confirmar que recebeu o material, e o transporte já pode seguir.',
      dados.compradorId ?? null,
    );

    // ------------------------------------------------------------
    // DAQUI PARA BAIXO A REGRA DESTA FUNÇÃO SE INVERTE.
    // ------------------------------------------------------------
    //
    // Tudo acima roda ANTES do `update` que grava `em_custodia` justamente para
    // que uma falha derrube a requisição com a cobrança ainda `aguardando` (o
    // porquê está escrito em `confirmarSimulado`). Essa garantia vale para a
    // contrapartida FINANCEIRA: comissão não apurada e viagem não contratada
    // deixariam dinheiro retido sem nada do outro lado, e desfazer é o certo.
    //
    // Para a emissão documental o certo é o oposto. Se a SEFAZ ou a FEAM
    // estiverem fora do ar, se faltar credencial que a plataforma nunca teve,
    // ou se o cadastro fiscal do vendedor estiver incompleto, nada disso é
    // culpa de quem pagou — e nada disso se resolve cobrando o comprador de
    // novo. Documento é consequência do pagamento, não condição dele.
    //
    // Daí as duas coisas abaixo, que não são zelo repetido:
    //
    //   1. A chamada é a ÚLTIMA da função. Se um dia ela passar a lançar,
    //      pelo menos a comissão e o card de transporte já estarão gravados.
    //   2. Ela está dentro de um `try` VAZIO de propósito, embora o
    //      `DocumentosService` já prometa nunca lançar. A promessa é dele e
    //      pode ser quebrada numa refatoração distante daqui; o efeito de
    //      quebrá-la seria estornar o pagamento de um comprador por causa de
    //      um XML. Depender da promessa de outro serviço para não derrubar um
    //      pagamento é frágil demais para o preço de um try/catch.
    //
    // O catch é silencioso aqui e não em silêncio no sistema: quem registra a
    // falha, grava a linha do documento e avisa as partes é o próprio
    // `DocumentosService`. Logar de novo neste ponto só duplicaria o ruído.
    try {
      await this.documentos.emitirPorPagamento(pagamento);
    } catch {
      // Intencionalmente engolido. Ver o bloco acima.
    }
  }

  /**
   * A rede de segurança entre este serviço e o chat.
   *
   * `MensagensSistemaService.registrar` JÁ promete nunca lançar, e ainda assim
   * toda chamada daqui passa por este try. O motivo é o mesmo já escrito em
   * pagamentos.service.ts sobre a emissão de documentos: a promessa é DO OUTRO
   * SERVIÇO e pode ser quebrada numa refatoração distante daqui, e o efeito de
   * quebrá-la seria estornar o pagamento de um comprador por causa
   * de um recado no chat. Depender da promessa alheia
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

  /** Os dois lados sabendo que o valor entrou e que ele não está solto. */
  private async avisarCustodia(pagamento: any) {
    await this.criarNotificacao(
      pagamento.vendedorId,
      'pagamento_confirmado',
      'Pagamento confirmado',
      'O comprador pagou. O valor fica em custódia até a confirmação do recebimento, e o transporte já pode seguir.',
      { coletaId: pagamento.coletaId, pagamentoId: pagamento.id },
    );

    await this.criarNotificacao(
      pagamento.compradorId,
      'pagamento_confirmado',
      'Pagamento confirmado',
      'O valor fica em custódia até você confirmar o recebimento do material.',
      { coletaId: pagamento.coletaId, pagamentoId: pagamento.id },
    );
  }

  /**
   * Vence as cobranças Pix na leitura.
   *
   * Não há agendador rodando nesta API. Verificar em tempo de requisição é o
   * mesmo padrão que a expiração da compra já usa, e sem isto um Pix morto
   * bloquearia para sempre a próxima cobrança da coleta.
   */
  private async expirarPixVencidos(coletaId: number) {
    const vencidos = await this.prisma.pagamento.findMany({
      where: {
        coletaId,
        situacao: 'aguardando' as any,
        pixExpiraEm: { lt: new Date() },
      },
      select: { id: true },
    });

    for (const p of vencidos) {
      await this.expirar(p.id);
    }
  }

  private async expirar(pagamentoId: number) {
    await this.prisma.pagamento.update({
      where: { id: pagamentoId },
      data: { situacao: 'expirado' as any, encerradoEm: new Date() },
    });

    // Sem notificação: o ENUM de notificação não tem valor para expiração de
    // pagamento, e inventar um valor novo no meio dele remapearia as linhas já
    // gravadas. A trilha de eventos registra o que houve.
    await this.registrarEvento(
      pagamentoId,
      'aguardando',
      'expirado',
      'sistema',
      null,
      'Código Pix vencido.',
    );
  }

  private async registrarEvento(
    pagamentoId: number,
    de: SituacaoPagamento | null,
    para: SituacaoPagamento,
    ator: AtorPagamento,
    atorId?: number | null,
    detalhe?: string | null,
  ) {
    await this.prisma.pagamentoEvento.create({
      data: {
        pagamentoId,
        de,
        para,
        ator: ator as any,
        atorId: atorId ?? null,
        // A trilha herda a marca do provedor: um dump antigo precisa dizer
        // sozinho que aquela movimentação não foi dinheiro de verdade.
        simulado: this.provedor.simulado,
        detalhe: detalhe ? detalhe.slice(0, 255) : null,
      },
    });
  }

  /** Valor para texto de notificação, no formato que o brasileiro lê. */
  private emReais(valor: unknown): string {
    return paraReais(paraCentavos(valor)).toFixed(2).replace('.', ',');
  }

  /**
   * DELEGA para `NotificacoesService.criarSeQuiser` (issue #31).
   *
   * Este método era uma cópia literal do mesmo `prisma.notificacao.create`
   * que existia em compras, transporte e documentos. Agora ele é só a ponte,
   * e a assinatura ficou IGUAL de propósito: nenhuma das chamadas deste
   * arquivo mudou.
   *
   * Vale a nota para quem mexer no dinheiro: `criarSeQuiser` NÃO LANÇA. Isso
   * é o que já valia na prática aqui — toda chamada acontece depois de o
   * pagamento já ter mudado de situação no banco, e uma exceção vinda do
   * aviso derrubaria a resposta de uma cobrança que já foi processada.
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

  /**
   * A linha do pagamento como a tela precisa dela.
   *
   * Os valores saem em reais porque é a borda; a conta que os produziu foi
   * feita em centavos inteiros. `status` e `metodo` repetem `situacao` e `meio`
   * porque é por esses nomes que a tela lê — e um pagamento exibido com campo
   * vazio parece pagamento que não existe.
   *
   * `ehComprador` decide os dois campos que são do pagador e de mais ninguém.
   * O copia-e-cola do Pix é uma ordem de pagamento: quem o tiver na mão paga
   * aquela cobrança. O código de autorização é o comprovante da operação. O
   * vendedor e a transportadora precisam saber se o valor entrou e quanto é —
   * e isso continua na resposta deles. O instrumento de pagamento alheio, não.
   *
   * Os campos saem como `null` em vez de sumirem porque a tela é a mesma para
   * os três papéis: chave ausente viraria `undefined` no meio de um `if`, e o
   * vazamento voltaria na primeira vez que alguém trocasse a checagem.
   */
  private apresentar(p: any, ehComprador: boolean) {
    return {
      id: p.id,
      coletaId: p.coletaId,
      situacao: p.situacao,
      status: p.situacao,
      meio: p.meio,
      metodo: p.meio,
      simulado: p.simulado,
      provedor: p.provedor,
      aviso: p.aviso,
      valorMaterial: paraReais(paraCentavos(p.valorMaterial)),
      valorFrete:
        p.valorFrete === null || p.valorFrete === undefined
          ? null
          : paraReais(paraCentavos(p.valorFrete)),
      comissaoComprador: paraReais(paraCentavos(p.comissaoComprador)),
      taxaComprador: paraReais(paraCentavos(p.comissaoComprador)),
      valorTotal: paraReais(paraCentavos(p.valorTotal)),
      tipoLogistica: p.tipoLogistica,
      pixCopiaECola: ehComprador ? p.pixCopiaECola : null,
      codigoPix: ehComprador ? p.pixCopiaECola : null,
      pixExpiraEm: p.pixExpiraEm,
      cartaoBandeira: p.cartaoBandeira,
      cartaoFinal: p.cartaoFinal,
      cartaoParcelas: p.cartaoParcelas,
      autorizacao: ehComprador ? p.autorizacao : null,
      motivoRecusa: p.motivoRecusa,
      tentativa: p.tentativa,
      criadoEm: p.criadoEm,
      pagoEm: p.pagoEm,
      liberadoEm: p.liberadoEm,
      encerradoEm: p.encerradoEm,
    };
  }
}

/**
 * Lê da linha de pagamento os dois campos que a conversa precisa, COM TIPO.
 *
 * Este arquivo recebe `pagamento: any` em toda a cadeia da custódia, herdado
 * de antes dos tipos gerados. Ler `pagamento.coletaId` direto devolve `any`, e
 * esse `any` entraria numa função que espera `number` sem o compilador
 * conferir nada — que é exatamente onde um `undefined` viraria mensagem
 * escrita na conversa de outra coleta.
 *
 * Não converte nada em tempo de execução: é recorte de tipo sobre o que já
 * está ali. Existe para não AUMENTAR a dívida de `any` do arquivo; o conserto
 * de verdade é tipar a cadeia da custódia, e isso é maior do que este lote.
 */
function dadosDoPagamento(pagamento: unknown) {
  return pagamento as { coletaId: number; compradorId: number | null };
}
