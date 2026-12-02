import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';
import { NotificacoesService } from '../notificacoes/notificacoes.service';

@Injectable()
export class TransporteService {
  constructor(
    private readonly prisma: PrismaService,
    // SEM forwardRef: MensagensModule não importa módulo nenhum, então não há
    // ciclo possível com transporte. Mesmo critério já escrito em
    // coletas.module.ts.
    private readonly mensagensSistema: MensagensSistemaService,
    // SEM forwardRef pela mesma razão, e ela foi conferida e não assumida:
    // NotificacoesModule também não tem array `imports`. O acesso dele ao
    // Prisma vem de PrismaModule, que é `@Global`.
    private readonly notificacoes: NotificacoesService,
  ) {}

  /**
   * A mesma linha de conversa para os DOIS jeitos de fechar o frete.
   *
   * São dois caminhos — a transportadora aceita o card de preço fixo
   * (`aceitarFixo`) e o comprador aceita a contraproposta dela
   * (`aceitarPropostaFrete`) — e para quem lê a conversa o desfecho é
   * idêntico: existe transportadora designada. Escrever o texto em dois
   * lugares é como os dois textos começam a divergir.
   *
   * VALE REGISTRAR UM EFEITO COLATERAL BOM: é este carimbo de
   * `coleta.transportadoraId` que faz a transportadora VIRAR participante da
   * conversa, porque `coletaDoParticipante` aceita gerador, comprador ou
   * transportadora. Então esta mensagem é, na prática, também a apresentação
   * dela — e por isso o texto diz que ela passa a acompanhar por aqui.
   */
  private async anunciarTransporteContratado(
    coletaId: number,
    // Aceita nulo em vez de um `?? 0` no chamador: id zero não existe em
    // usuário nenhum e gravaria um ator falso na linha da conversa. Sem ator
    // é a verdade — a mensagem continua valendo.
    transportadoraId: number | null,
  ) {
    // O try existe embora `registrar` JÁ prometa nunca lançar. A promessa é do
    // outro serviço e pode ser quebrada numa refatoração distante daqui; o
    // efeito de quebrá-la seria devolver erro à transportadora depois de o
    // frete JÁ estar fechado no banco — ela veria falha numa operação que deu
    // certo, e o comprador ficaria sem saber que há transporte. Mesmo
    // raciocínio já escrito em pagamentos.service.ts sobre a emissão de
    // documentos.
    try {
      await this.mensagensSistema.registrar(
        coletaId,
        'transporte_contratado',
        'Transporte contratado. A transportadora designada passa a acompanhar esta conversa e combina por aqui a retirada do material.',
        transportadoraId,
      );
    } catch {
      // Intencionalmente engolido: quem registra a falha no log é o próprio
      // MensagensSistemaService.
    }
  }

  // ============================================================
  // LISTAR CARDS DE TRANSPORTE DISPONÍVEIS (visão transportadora)
  // ============================================================

  async listarDisponiveis(transportadoraId: number) {
    const propostas = await this.prisma.propostaTransporte.findMany({
      where: {
        status: 'pendente',
        // Não mostrar propostas que a própria transportadora criou como solicitante
        solicitanteId: { not: transportadoraId },
      },
      include: {
        coleta: {
          select: {
            id: true,
            enderecoOrigem: true,
            latOrigem: true,
            lngOrigem: true,
            enderecoDestino: true,
            latDestino: true,
            lngDestino: true,
            agendadaPara: true,
            quantidadeEstimada: true,
            materiais: {
              select: { categoria: true, descricao: true, quantidadeEstimadaKg: true },
            },
            gerador: {
              select: { id: true, nomeCompleto: true, cidade: true, estado: true },
            },
          },
        },
      },
      orderBy: { criadoEm: 'desc' },
    });

    return {
      data: propostas.map((p) => ({
        ...p,
        modeloPreco: p.modeloPrecoTransporte,
        valorFreteDefinido: p.valorFrete ? Number(p.valorFrete) : null,
      })),
    };
  }

  // ============================================================
  // ACEITAR CARD COM PREÇO FIXO
  // ============================================================

  async aceitarFixo(propostaId: number, transportadoraId: number) {
    const proposta = await this.getProposta(propostaId);

    if (proposta.modeloPrecoTransporte !== 'fixo') {
      throw new BadRequestException(
        'Esta proposta não tem preço fixo. Use o endpoint de proposta-preco.',
      );
    }

    if (proposta.solicitanteId === transportadoraId) {
      throw new ForbiddenException('Você não pode aceitar sua própria solicitação de transporte');
    }

    // Atualizar proposta
    const updated = await this.prisma.propostaTransporte.update({
      where: { id: propostaId },
      data: {
        transportadoraId,
        status: 'aceita',
        respondidaEm: new Date(),
      },
    });

    // Atualizar coleta com transportadora
    await this.prisma.coleta.update({
      where: { id: proposta.coletaId },
      data: { transportadoraId },
      // Só a escrita importa: sem isto o Prisma devolveria a linha inteira,
      // com a prova de recebimento junto.
      select: { id: true },
    });

    await this.carimbarTransportadoraNaTransacao(proposta.coletaId, transportadoraId);

    // Logo após o carimbo, e ANTES das notificações: o efeito principal (a
    // transportadora na coleta e na transação) já está gravado, e assim uma
    // falha em `criarNotificacao` não leva junto o registro da conversa.
    await this.anunciarTransporteContratado(
      dadosDaProposta(proposta).coletaId,
      transportadoraId,
    );

    // Notificar comprador (solicitante)
    await this.criarNotificacao(
      proposta.solicitanteId,
      'transporte_aceito',
      'Transportadora encontrada!',
      `Uma transportadora aceitou o frete de R$ ${proposta.valorFrete} para sua coleta.`,
      { coletaId: proposta.coletaId, propostaId },
    );

    // Notificar gerador
    await this.criarNotificacao(
      proposta.coleta.geradorId,
      'transporte_aceito',
      'Transporte confirmado',
      `Uma transportadora foi designada para a coleta.`,
      { coletaId: proposta.coletaId, propostaId },
    );

    return {
      message: 'Transporte aceito com sucesso',
      proposta: updated,
    };
  }

  // ============================================================
  // ENVIAR PROPOSTA DE PREÇO (modelo negociável)
  // ============================================================

  async enviarPropostaPreco(
    propostaId: number,
    transportadoraId: number,
    data: { valorFrete: number; prazoEstimado?: string; observacoes?: string },
  ) {
    const proposta = await this.getProposta(propostaId);

    if (proposta.modeloPrecoTransporte !== 'negociavel') {
      throw new BadRequestException(
        'Esta proposta tem preço fixo. Use o endpoint aceitar-fixo.',
      );
    }

    if (proposta.solicitanteId === transportadoraId) {
      throw new ForbiddenException('Você não pode enviar proposta para sua própria solicitação');
    }

    if (!data.valorFrete || data.valorFrete <= 0) {
      throw new BadRequestException('Informe um valor de frete válido');
    }

    // Atualizar proposta com os dados da transportadora
    const updated = await this.prisma.propostaTransporte.update({
      where: { id: propostaId },
      data: {
        transportadoraId,
        valorFretePropostos: data.valorFrete,
        prazoEstimado: data.prazoEstimado || null,
        observacoes: data.observacoes || null,
        // Status permanece 'pendente' até o comprador aceitar
      },
    });

    // Notificar comprador (solicitante)
    await this.criarNotificacao(
      proposta.solicitanteId,
      'proposta_transporte',
      'Nova proposta de frete',
      `Uma transportadora propôs frete de R$ ${data.valorFrete} para sua coleta.`,
      { coletaId: proposta.coletaId, propostaId, valorFrete: data.valorFrete },
    );

    return {
      message: 'Proposta de frete enviada',
      proposta: updated,
    };
  }

  // ============================================================
  // COMPRADOR RESPONDE PROPOSTA DE FRETE (aceitar / recusar)
  // ============================================================

  async responderPropostaFrete(
    propostaId: number,
    compradorId: number,
    acao: 'aceitar' | 'recusar',
  ) {
    const proposta = await this.prisma.propostaTransporte.findUnique({
      where: { id: propostaId },
      include: {
        coleta: { omit: { fotos: true } },
        transportadora: { select: { id: true, nomeCompleto: true } },
      },
    });

    if (!proposta) {
      throw new NotFoundException('Proposta de transporte não encontrada');
    }

    // Só o solicitante (comprador) pode responder
    if (proposta.solicitanteId !== compradorId) {
      throw new ForbiddenException('Apenas o solicitante pode responder propostas de frete');
    }

    if (!proposta.transportadoraId) {
      throw new BadRequestException('Nenhuma transportadora enviou proposta ainda');
    }

    if (acao === 'aceitar') {
      return this.aceitarPropostaFrete(proposta);
    } else {
      return this.recusarPropostaFrete(proposta);
    }
  }

  private async aceitarPropostaFrete(proposta: any) {
    const valorFinal = proposta.valorFretePropostos || proposta.valorFrete;

    // Atualizar proposta
    await this.prisma.propostaTransporte.update({
      where: { id: proposta.id },
      data: {
        status: 'aceita',
        valorFrete: valorFinal,
        respondidaEm: new Date(),
      },
    });

    // Atualizar coleta com transportadora
    await this.prisma.coleta.update({
      where: { id: proposta.coletaId },
      data: { transportadoraId: proposta.transportadoraId },
      select: { id: true },
    });

    await this.carimbarTransportadoraNaTransacao(
      proposta.coletaId,
      proposta.transportadoraId,
    );

    // Mesma posição e mesma razão do outro caminho, em `aceitarFixo`.
    const dados = dadosDaProposta(proposta);
    await this.anunciarTransporteContratado(
      dados.coletaId,
      dados.transportadoraId,
    );

    // Notificar transportadora
    await this.criarNotificacao(
      proposta.transportadoraId,
      'transporte_aceito',
      'Proposta de frete aceita!',
      `Sua proposta de frete de R$ ${valorFinal} foi aceita.`,
      { coletaId: proposta.coletaId, propostaId: proposta.id },
    );

    // Notificar gerador
    await this.criarNotificacao(
      proposta.coleta.geradorId,
      'transporte_aceito',
      'Transporte confirmado',
      `Uma transportadora foi designada para a coleta.`,
      { coletaId: proposta.coletaId, propostaId: proposta.id },
    );

    return {
      message: 'Proposta de frete aceita',
      valorFrete: valorFinal,
    };
  }

  private async recusarPropostaFrete(proposta: any) {
    // Resetar proposta para pendente (sem transportadora)
    await this.prisma.propostaTransporte.update({
      where: { id: proposta.id },
      data: {
        transportadoraId: null,
        valorFretePropostos: null,
        prazoEstimado: null,
        observacoes: null,
        // Status volta a pendente para outras transportadoras
      },
    });

    // Notificar transportadora
    if (proposta.transportadoraId) {
      await this.criarNotificacao(
        proposta.transportadoraId,
        'transporte_recusado',
        'Proposta de frete recusada',
        `Sua proposta de frete foi recusada. O comprador aguarda novas propostas.`,
        { coletaId: proposta.coletaId, propostaId: proposta.id },
      );
    }

    return {
      message: 'Proposta de frete recusada. Aguardando novas propostas.',
    };
  }

  // ============================================================
  // MINHAS PROPOSTAS (visão transportadora)
  // ============================================================

  async listarMinhasPropostas(transportadoraId: number) {
    const propostas = await this.prisma.propostaTransporte.findMany({
      where: { transportadoraId },
      include: {
        coleta: {
          select: {
            id: true,
            enderecoOrigem: true,
            enderecoDestino: true,
            agendadaPara: true,
            status: true,
            materiais: { select: { categoria: true, descricao: true } },
          },
        },
      },
      orderBy: { criadoEm: 'desc' },
    });

    return { data: propostas };
  }

  // ============================================================
  // HELPERS
  // ============================================================

  /**
   * Carimba na `Transacao` da coleta quem é a transportadora que vai receber.
   *
   * A `Transacao` nasce quando o valor entra em custódia, e naquele instante
   * ninguém aceitou o frete ainda — o registro contábil da modalidade
   * terceirizada dizia que alguém recebe o frete menos a comissão, sem dizer
   * quem. O aceite é o primeiro momento em que a transportadora se identifica,
   * então é aqui que o nome entra.
   *
   * `updateMany` de propósito, e não `update`: coleta de retirada ou de entrega
   * pelo gerador não tem terceiro a pagar, e coleta cujo pagamento ainda não
   * entrou em custódia não tem `Transacao` nenhuma. Nesses casos nada casa, o
   * método não faz nada e o aceite do frete segue — um registro contábil que
   * talvez nem exista não pode derrubar a transportadora que acabou de aceitar
   * a corrida.
   */
  private async carimbarTransportadoraNaTransacao(
    coletaId: number,
    transportadoraId: number,
  ) {
    await this.prisma.transacao.updateMany({
      where: { coletaId },
      data: { transportadoraId },
    });
  }

  private async getProposta(propostaId: number) {
    const proposta = await this.prisma.propostaTransporte.findUnique({
      where: { id: propostaId },
      include: {
        coleta: { select: { id: true, geradorId: true, enderecoOrigem: true } },
      },
    });

    if (!proposta) {
      throw new NotFoundException('Proposta de transporte não encontrada');
    }

    if (proposta.status !== 'pendente') {
      throw new BadRequestException(
        `Esta proposta já foi respondida (status: ${proposta.status})`,
      );
    }

    return proposta;
  }

  /**
   * DELEGA para `NotificacoesService.criarSeQuiser` (issue #31).
   *
   * Este método era uma cópia literal do mesmo `prisma.notificacao.create`
   * que existia em compras, pagamentos e documentos. Agora ele é só a ponte,
   * e a assinatura ficou IGUAL de propósito: nenhuma das chamadas deste
   * arquivo mudou.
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

/**
 * Lê os dois campos da proposta com TIPO, em vez de direto do `any`.
 *
 * Os métodos deste arquivo recebem `proposta: any`, herdado de quando não
 * havia tipo gerado. Ler `proposta.coletaId` direto devolve `any` e leva esse
 * `any` para dentro de uma função que espera `number`: o compilador para de
 * conferir justamente no ponto em que um `undefined` viraria uma mensagem
 * escrita na conversa da coleta errada.
 *
 * Isto não converte nada em tempo de execução — é só um recorte de tipo sobre
 * o que já está ali. Foi acrescentado para não AUMENTAR a dívida de `any` do
 * arquivo; o conserto de verdade é tipar `proposta` na origem, em
 * `getProposta`, e isso é maior do que este lote.
 */
function dadosDaProposta(proposta: unknown) {
  return proposta as { coletaId: number; transportadoraId: number | null };
}
