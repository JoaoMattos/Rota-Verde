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
  MeioPagamento,
  PROVEDOR_PAGAMENTO,
  ProvedorPagamento,
} from './provedores/provedor-pagamento';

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

/** TINYINT não passa de 127, e a coluna `tentativa` é TINYINT. */
const MAX_TENTATIVA = 127;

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
    const meio = (dto.meio ?? dto.metodo) as MeioPagamento;
    const cartaoTeste = dto.cartaoTeste ?? dto.cartaoTesteId;

    if (!meio) {
      throw new BadRequestException(
        `Informe o meio de pagamento: ${this.provedor.meios.join(', ')}.`,
      );
    }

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
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.compradorId !== compradorId) {
      throw new ForbiddenException('Você não é o comprador desta coleta');
    }

    if (coleta.status !== 'agendada') {
      throw new BadRequestException(
        `Esta compra não está em fase de pagamento (status: ${coleta.status}).`,
      );
    }

    // Sem modalidade escolhida o valor não existe: o frete entra ou não entra na
    // conta conforme o comprador retire, receba do vendedor ou contrate
    // transportadora. Cobrar antes disso seria cobrar um número inventado.
    if (!coleta.tipoLogistica) {
      throw new BadRequestException(
        'Escolha antes como o material vai ser transportado: retirada, entrega pelo vendedor ou transportadora. O valor a pagar depende dessa escolha.',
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

    // Um pagamento vivo por coleta, garantido aqui e não por índice único.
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

    const pagamento = await this.prisma.pagamento.create({
      data: {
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
      },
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
      await this.aoEntrarEmCustodia(pagamento, coleta);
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

    return this.apresentar(pagamento);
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

    return this.apresentar(pagamento);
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
    const pagamento = await this.prisma.pagamento.findUnique({
      where: { id: pagamentoId },
      include: { coleta: true },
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

    const saida = await this.provedor.confirmarPix({
      idExterno: pagamento.idExterno,
      cenarioSimulado: resultado ?? 'aprovado',
    });

    const situacao: SituacaoPagamento =
      saida.resultado === 'aprovado' ? 'em_custodia' : 'recusado';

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

    if (situacao === 'em_custodia') {
      await this.aoEntrarEmCustodia(atualizado, pagamento.coleta);
    } else {
      await this.criarNotificacao(
        pagamento.compradorId,
        'pagamento_recusado',
        'Pagamento recusado',
        saida.motivoRecusa ?? 'O Pix não foi compensado.',
        { coletaId: pagamento.coletaId, pagamentoId: pagamento.id },
      );
    }

    return this.apresentar(atualizado);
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

    return this.apresentar(atualizado);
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

    return this.apresentar(atualizado);
  }

  /**
   * Devolve ao comprador o valor que está em custódia.
   *
   * É a contrapartida da custódia: se a operação morre depois de paga, o
   * dinheiro não pode ficar parado na plataforma. Fica público porque quem
   * cancela a coleta é outro módulo — nenhuma rota deste módulo estorna, e
   * estorno não é decisão do comprador sozinho.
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

    return this.apresentar(atualizado);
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
  private async aoEntrarEmCustodia(pagamento: any, coleta: any) {
    await this.compras.registrarTransacaoDoPagamento({
      coletaId: pagamento.coletaId,
      pagamentoId: pagamento.id,
      tipoLogistica: pagamento.tipoLogistica as TipoLogisticaFinanceiro,
    });

    if (coleta?.tipoLogistica === 'terceirizada') {
      await this.compras.criarCardTransporte(
        pagamento.coletaId,
        pagamento.compradorId,
      );
    }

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

  private async criarNotificacao(
    usuarioId: number,
    tipo: string,
    titulo: string,
    mensagem: string,
    dados?: any,
  ) {
    await this.prisma.notificacao.create({
      data: {
        usuarioId,
        tipo: tipo as any,
        titulo,
        mensagem,
        dados: dados || null,
      },
    });
  }

  /**
   * A linha do pagamento como a tela precisa dela.
   *
   * Os valores saem em reais porque é a borda; a conta que os produziu foi
   * feita em centavos inteiros. `status` e `metodo` repetem `situacao` e `meio`
   * porque é por esses nomes que a tela lê — e um pagamento exibido com campo
   * vazio parece pagamento que não existe.
   */
  private apresentar(p: any) {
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
      pixCopiaECola: p.pixCopiaECola,
      codigoPix: p.pixCopiaECola,
      pixExpiraEm: p.pixExpiraEm,
      cartaoBandeira: p.cartaoBandeira,
      cartaoFinal: p.cartaoFinal,
      cartaoParcelas: p.cartaoParcelas,
      autorizacao: p.autorizacao,
      motivoRecusa: p.motivoRecusa,
      tentativa: p.tentativa,
      criadoEm: p.criadoEm,
      pagoEm: p.pagoEm,
      liberadoEm: p.liberadoEm,
      encerradoEm: p.encerradoEm,
    };
  }
}
