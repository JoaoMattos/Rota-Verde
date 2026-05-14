import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class TransporteService {
  constructor(private readonly prisma: PrismaService) {}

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
    });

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
        coleta: true,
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
    });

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
