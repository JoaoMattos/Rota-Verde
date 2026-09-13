import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

// ============================================================
// CONSTANTES CONFIGURÁVEIS — Fácil de alterar
// ============================================================
const TEMPO_LIMITE_COMPRA_MINUTOS = 30;
const TEMPO_LIMITE_COM_TRANSPORTE_MINUTOS: number | null = null; // null = sem limite
const MAX_RODADAS_NEGOCIACAO = 5;
const TEMPO_EXPIRACAO_PROPOSTA_HORAS = 48;

@Injectable()
export class ComprasService {
  constructor(private readonly prisma: PrismaService) {}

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
      data: {
        compradorId,
        status: 'negociando',
        precoFinal: coleta.precoSugerido,
        expiraEm,
      },
      include: {
        gerador: { select: { id: true, nomeCompleto: true } },
        materiais: true,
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

  async enviarProposta(
    coletaId: number,
    proponenteId: number,
    data: { valorProposto: number; justificativa?: string; negociacaoPaiId?: number },
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.geradorId === proponenteId) {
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

    // Verificar limite de rodadas
    if (data.negociacaoPaiId) {
      const negociacaoPai = await this.prisma.negociacao.findUnique({
        where: { id: data.negociacaoPaiId },
      });

      if (!negociacaoPai) {
        throw new NotFoundException('Negociação pai não encontrada');
      }

      if (negociacaoPai.rodada >= MAX_RODADAS_NEGOCIACAO) {
        throw new BadRequestException(
          `Limite de ${MAX_RODADAS_NEGOCIACAO} rodadas de negociação atingido`,
        );
      }
    }

    const expiraEm = new Date();
    expiraEm.setHours(expiraEm.getHours() + TEMPO_EXPIRACAO_PROPOSTA_HORAS);

    // Calcular rodada
    const rodada = data.negociacaoPaiId
      ? (await this.prisma.negociacao.findUnique({ where: { id: data.negociacaoPaiId } }))!.rodada + 1
      : 1;

    const negociacao = await this.prisma.negociacao.create({
      data: {
        coletaId,
        proponenteId,
        valorProposto: data.valorProposto,
        justificativa: data.justificativa || null,
        negociacaoPaiId: data.negociacaoPaiId || null,
        rodada,
        expiraEm,
      },
      include: {
        proponente: { select: { id: true, nomeCompleto: true } },
        coleta: { select: { id: true, enderecoOrigem: true } },
      },
    });

    // Atualizar status da coleta se ainda estava disponível
    if (coleta.status === 'disponivel') {
      await this.prisma.coleta.update({
        where: { id: coletaId },
        data: { status: 'negociando' },
      });
    }

    // Notificação para o gerador
    await this.criarNotificacao(
      coleta.geradorId,
      'nova_negociacao',
      'Nova proposta recebida',
      `Você recebeu uma proposta de R$ ${data.valorProposto} para sua coleta.`,
      { coletaId, negociacaoId: negociacao.id, valorProposto: data.valorProposto },
    );

    return negociacao;
  }

  // ============================================================
  // GERADOR RESPONDE PROPOSTA (aceitar / recusar)
  // ============================================================

  async responderProposta(
    negociacaoId: number,
    userId: number,
    acao: 'aceitar' | 'recusar',
  ) {
    const negociacao = await this.prisma.negociacao.findUnique({
      where: { id: negociacaoId },
      include: {
        coleta: true,
        proponente: { select: { id: true, nomeCompleto: true } },
      },
    });

    if (!negociacao) {
      throw new NotFoundException('Negociação não encontrada');
    }

    // Só o gerador (dono da coleta) pode responder
    if (negociacao.coleta.geradorId !== userId) {
      throw new ForbiddenException('Apenas o dono da coleta pode responder propostas');
    }

    if (negociacao.status !== 'pendente') {
      throw new BadRequestException(
        `Esta proposta já foi respondida (status: ${negociacao.status})`,
      );
    }

    // Verificar se expirou
    if (new Date() > negociacao.expiraEm) {
      await this.prisma.negociacao.update({
        where: { id: negociacaoId },
        data: { status: 'expirada' },
      });
      throw new BadRequestException('Esta proposta expirou');
    }

    if (acao === 'aceitar') {
      return this.aceitarNegociacao(negociacao);
    } else {
      return this.recusarNegociacao(negociacao);
    }
  }

  private async aceitarNegociacao(negociacao: any) {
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

    // Atualizar coleta
    const coleta = await this.prisma.coleta.update({
      where: { id: negociacao.coletaId },
      data: {
        compradorId: negociacao.proponenteId,
        precoFinal: negociacao.valorProposto,
        expiraEm,
      },
      include: {
        materiais: true,
        gerador: { select: { id: true, nomeCompleto: true } },
      },
    });

    // Recusar outras negociações pendentes da mesma coleta
    await this.prisma.negociacao.updateMany({
      where: {
        coletaId: negociacao.coletaId,
        id: { not: negociacao.id },
        status: 'pendente',
      },
      data: {
        status: 'recusada',
        respondidaEm: new Date(),
      },
    });

    // Notificação para o comprador
    await this.criarNotificacao(
      negociacao.proponenteId,
      'negociacao_aceita',
      'Proposta aceita!',
      `Sua proposta de R$ ${negociacao.valorProposto} foi aceita! Escolha a data para agendamento.`,
      { coletaId: negociacao.coletaId, negociacaoId: negociacao.id },
    );

    return {
      message: 'Proposta aceita com sucesso',
      coleta,
      expiraEm,
    };
  }

  private async recusarNegociacao(negociacao: any) {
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

    // Se não há mais negociações pendentes, voltar coleta para disponível
    if (outrasPendentes === 0) {
      await this.prisma.coleta.update({
        where: { id: negociacao.coletaId },
        data: {
          status: 'disponivel',
          compradorId: null,
        },
      });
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

  async listarMinhasPropostas(userId: number) {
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
      },
      orderBy: { criadoEm: 'desc' },
    });

    return { data: propostas };
  }

  async listarPropostasRecebidas(userId: number) {
    const propostas = await this.prisma.negociacao.findMany({
      where: {
        coleta: { geradorId: userId },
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
      },
      orderBy: { criadoEm: 'desc' },
    });

    return { data: propostas };
  }

  // ============================================================
  // AGENDAMENTO (Sprint 2)
  // ============================================================

  async agendarColeta(coletaId: number, compradorId: number, disponibilidadeId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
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
    const updated = await this.prisma.coleta.update({
      where: { id: coletaId },
      data: {
        agendadaPara,
      },
      include: {
        materiais: true,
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
    const tiposLogistica = disponibilidade.tiposLogistica as string[];

    return {
      message: 'Data enviada. Aguardando o vendedor aceitar a compra.',
      coleta: updated,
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
   * Devolve a coleta ao mercado, desfazendo uma compra que nao se concluiu.
   *
   * Usado tanto pela desistencia do comprador quanto pela recusa do vendedor.
   * Libera a janela reservada: sem isso o horario ficava preso para sempre,
   * porque listarDisponibilidades filtra reservado = false.
   */
  private async reverterParaDisponivel(coletaId: number) {
    return this.prisma.$transaction(async (tx) => {
      await tx.disponibilidade.updateMany({
        where: { coletaId, reservado: true },
        data: { reservado: false, reservadoPor: null, reservadoEm: null },
      });

      return tx.coleta.update({
        where: { id: coletaId },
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

    await this.reverterParaDisponivel(coletaId);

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
      await this.reverterParaDisponivel(coletaId);

      await this.criarNotificacao(
        compradorId,
        'coleta_cancelada',
        'Compra não aceita',
        motivo
          ? `O vendedor não pôde aceitar esta compra: ${motivo}`
          : 'O vendedor não pôde aceitar esta compra desta vez. A coleta voltou a ficar disponível.',
        { coletaId },
      );

      return { message: 'Compra recusada. A coleta voltou a ficar disponível.' };
    }

    const atualizada = await this.prisma.coleta.update({
      where: { id: coletaId },
      data: { status: 'agendada' },
      include: {
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
        materiais: true,
      },
    });

    await this.criarNotificacao(
      compradorId,
      'compra_aceita',
      'Compra aceita!',
      'O vendedor aceitou sua compra. Escolha agora como o material será retirado ou entregue.',
      { coletaId },
    );

    return { message: 'Compra aceita.', coleta: atualizada };
  }

  async definirLogistica(
    coletaId: number,
    compradorId: number,
    data: {
      tipoLogistica: string;
      modeloPrecoTransporte?: string;
      valorFreteFixo?: number;
    },
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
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
      const tiposDisponiveis = slotReservado.tiposLogistica as string[];
      if (!tiposDisponiveis.includes(data.tipoLogistica)) {
        throw new BadRequestException(
          `Tipo de logística '${data.tipoLogistica}' não está disponível neste horário. Opções: ${tiposDisponiveis.join(', ')}`,
        );
      }
    }

    // Validar campos para transporte terceirizado
    if (data.tipoLogistica === 'terceirizada') {
      if (!data.modeloPrecoTransporte || !['fixo', 'negociavel'].includes(data.modeloPrecoTransporte)) {
        throw new BadRequestException(
          'Para transporte terceirizado, informe modeloPrecoTransporte: "fixo" ou "negociavel"',
        );
      }
      if (data.modeloPrecoTransporte === 'fixo' && (!data.valorFreteFixo || data.valorFreteFixo <= 0)) {
        throw new BadRequestException(
          'Para preço fixo de transporte, informe valorFreteFixo maior que zero',
        );
      }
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
      data: updateData,
      include: {
        materiais: true,
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
      },
    });

    // Se terceirizada, criar card de transporte automaticamente
    let propostaTransporte = null;
    if (data.tipoLogistica === 'terceirizada') {
      propostaTransporte = await this.criarCardTransporte(coleta, compradorId, data);
    }

    return {
      message: `Tipo de entrega definido: ${data.tipoLogistica}`,
      coleta: updated,
      propostaTransporte,
      proximaEtapa: data.tipoLogistica === 'terceirizada'
        ? 'aguardando_transportadora'
        : 'finalizar_entrega',
    };
  }

  private async criarCardTransporte(
    coleta: any,
    solicitanteId: number,
    data: { modeloPrecoTransporte?: string; valorFreteFixo?: number },
  ) {
    const proposta = await this.prisma.propostaTransporte.create({
      data: {
        coletaId: coleta.id,
        solicitanteId,
        modeloPrecoTransporte: data.modeloPrecoTransporte || 'fixo',
        valorFrete: data.modeloPrecoTransporte === 'fixo' ? data.valorFreteFixo : null,
        status: 'pendente',
      },
    });

    // Notificar transportadoras (por enquanto, notificação genérica)
    // Em produção, filtrar por região/área de atuação
    await this.criarNotificacao(
      coleta.geradorId,
      'proposta_transporte',
      'Transporte solicitado',
      `Foi criada uma solicitação de transporte para sua coleta.`,
      { coletaId: coleta.id, propostaTransporteId: proposta.id },
    );

    return proposta;
  }

  // ============================================================
  // FINALIZAÇÃO DA ENTREGA E PAGAMENTO (Sprint 4)
  // ============================================================

  async finalizarEntrega(
    coletaId: number,
    userId: number,
    data: {
      quantidadeRealKg?: number;
      observacoes?: string;
      fotos?: string[];
    },
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      include: {
        materiais: true,
        propostasTransporte: { where: { status: 'aceita' } },
      },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Tanto comprador quanto gerador podem finalizar
    if (coleta.compradorId !== userId && coleta.geradorId !== userId) {
      throw new ForbiddenException('Você não tem permissão para finalizar esta entrega');
    }

    if (!['agendada', 'em_transito'].includes(coleta.status)) {
      throw new BadRequestException(
        `Não é possível finalizar entrega no status atual (${coleta.status})`,
      );
    }

    // Quem confirma o recebimento e o comprador, e precisa comprovar. Sem
    // evidencia a confirmacao vira palavra contra palavra, e e ela que fecha a
    // transacao e dispara a comissao.
    const ehComprador = coleta.compradorId === userId;
    const fotos = (data.fotos ?? []).filter(
      (f) => typeof f === 'string' && f.trim().length > 0,
    );

    if (ehComprador && fotos.length === 0) {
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
      data: {
        status: 'finalizada',
        finalizadaEm: new Date(),
        expiraEm: null, // Remove timer
        ...(fotos.length > 0 ? { fotos } : {}),
      },
      include: {
        materiais: true,
        gerador: { select: { id: true, nomeCompleto: true } },
        comprador: { select: { id: true, nomeCompleto: true } },
        transportadora: { select: { id: true, nomeCompleto: true } },
      },
    });

    // Calcular e registrar comissão
    const transacao = await this.calcularComissao(coleta);

    // Notificações
    if (coleta.compradorId && coleta.compradorId !== userId) {
      await this.criarNotificacao(
        coleta.compradorId,
        'compra_finalizada',
        'Compra finalizada!',
        'A entrega foi confirmada. Sua compra foi concluída com sucesso.',
        { coletaId },
      );
    }

    if (coleta.geradorId !== userId) {
      await this.criarNotificacao(
        coleta.geradorId,
        'coleta_finalizada',
        'Coleta finalizada!',
        'A entrega foi confirmada. Sua venda foi concluída com sucesso.',
        { coletaId },
      );
    }

    return {
      message: 'Entrega finalizada com sucesso',
      coleta: updated,
      transacao,
    };
  }

  // ============================================================
  // CÁLCULO DE COMISSÃO
  // ============================================================

  private async calcularComissao(coleta: any) {
    const valorCompra = Number(coleta.precoFinal) || 0;

    // Buscar valor do frete (se houver transporte aceito)
    let valorFrete = 0;
    if (coleta.propostasTransporte && coleta.propostasTransporte.length > 0) {
      const propostaAceita = coleta.propostasTransporte[0];
      valorFrete = Number(propostaAceita.valorFrete) || 0;
    }

    // Comissões: 2% comprador, 2% vendedor, 1% transporte
    const comissaoComprador = valorCompra * 0.02;
    const comissaoVendedor = valorCompra * 0.02;
    const comissaoTransporte = valorFrete > 0 ? valorFrete * 0.01 : 0;
    const totalPlataforma = comissaoComprador + comissaoVendedor + comissaoTransporte;

    const transacao = await this.prisma.transacao.create({
      data: {
        coletaId: coleta.id,
        compradorId: coleta.compradorId,
        vendedorId: coleta.geradorId,
        transportadoraId: coleta.transportadoraId || null,
        valorCompra,
        comissaoComprador,
        comissaoVendedor,
        valorFrete: valorFrete > 0 ? valorFrete : null,
        comissaoTransporte: comissaoTransporte > 0 ? comissaoTransporte : null,
        totalPlataforma,
      },
    });

    return {
      id: transacao.id,
      valorCompra,
      comissaoComprador,
      comissaoVendedor,
      valorFrete: valorFrete > 0 ? valorFrete : null,
      comissaoTransporte: comissaoTransporte > 0 ? comissaoTransporte : null,
      totalPlataforma,
      liquidoVendedor: valorCompra - comissaoVendedor,
      totalComprador: valorCompra + comissaoComprador,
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

    return {
      ...transacao,
      valorCompra: Number(transacao.valorCompra),
      comissaoComprador: Number(transacao.comissaoComprador),
      comissaoVendedor: Number(transacao.comissaoVendedor),
      valorFrete: transacao.valorFrete ? Number(transacao.valorFrete) : null,
      comissaoTransporte: transacao.comissaoTransporte ? Number(transacao.comissaoTransporte) : null,
      totalPlataforma: Number(transacao.totalPlataforma),
      liquidoVendedor: Number(transacao.valorCompra) - Number(transacao.comissaoVendedor),
      totalComprador: Number(transacao.valorCompra) + Number(transacao.comissaoComprador),
    };
  }

  // ============================================================
  // VERIFICAÇÃO DE EXPIRAÇÃO (chamada em requests)
  // ============================================================

  async verificarExpiracao(coletaId: number): Promise<boolean> {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta || !coleta.expiraEm) return false;

    const agora = new Date();

    // Se tem transporte terceirizado e o limite é null (sem limite), não expira
    if (coleta.tipoLogistica === 'terceirizada' && TEMPO_LIMITE_COM_TRANSPORTE_MINUTOS === null) {
      return false;
    }

    if (agora > coleta.expiraEm) {
      // Expirou — cancelar
      await this.prisma.coleta.update({
        where: { id: coletaId },
        data: {
          status: 'disponivel',
          compradorId: null,
          precoFinal: null,
          expiraEm: null,
          tipoLogistica: null,
        },
      });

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
      include: { materiais: true },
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
}
