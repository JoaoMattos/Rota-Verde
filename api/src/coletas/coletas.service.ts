import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import type { ColetaStatus } from '@prisma/client';

@Injectable()
export class ColetasService {
  constructor(private readonly prisma: PrismaService) {}

  async findAll(filters: {
    status?: ColetaStatus;
    gerador_id?: number;
    page?: number;
    limit?: number;
  }) {
    const { status, gerador_id, page = 1, limit = 20 } = filters;
    const skip = (page - 1) * limit;

    const where: any = { ativo: true };
    if (status) where.status = status;
    if (gerador_id) where.geradorId = gerador_id;

    const [coletas, total] = await Promise.all([
      this.prisma.coleta.findMany({
        where,
        include: {
          gerador: {
            select: {
              id: true,
              nomeCompleto: true,
              avatarUrl: true,
              cidade: true,
              estado: true,
            },
          },
          materiais: true,
          _count: {
            select: { mensagens: true, negociacoes: true },
          },
        },
        orderBy: { criadoEm: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.coleta.count({ where }),
    ]);

    return {
      data: coletas,
      meta: {
        total,
        page,
        limit,
        totalPages: Math.ceil(total / limit),
      },
    };
  }

  async findById(id: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id },
      include: {
        gerador: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
            email: true,
            telefone: true,
            cidade: true,
            estado: true,
          },
        },
        comprador: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
            cidade: true,
            estado: true,
          },
        },
        transportadora: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
        materiais: true,
        disponibilidades: true,
        negociacoes: {
          orderBy: { criadoEm: 'desc' },
        },
        avaliacoes: {
          include: {
            avaliador: {
              select: { id: true, nomeCompleto: true, avatarUrl: true },
            },
          },
        },
      },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Verificar expiração em tempo de request (proteção contra cron inativo)
    if (coleta.expiraEm && new Date() > coleta.expiraEm) {
      // Só expira se não for terceirizada (ou se tiver limite definido)
      const temLimiteTransporte = coleta.tipoLogistica !== 'terceirizada';
      if (temLimiteTransporte && ['negociando', 'agendada'].includes(coleta.status)) {
        await this.prisma.coleta.update({
          where: { id },
          data: {
            status: 'disponivel',
            compradorId: null,
            precoFinal: null,
            expiraEm: null,
            tipoLogistica: null,
          },
        });

        if (coleta.compradorId) {
          await this.prisma.notificacao.create({
            data: {
              usuarioId: coleta.compradorId,
              tipo: 'coleta_expirada',
              titulo: 'Compra expirada',
              mensagem: 'Sua compra expirou por tempo limite. A coleta voltou a ficar disponível.',
              dados: { coletaId: id },
            },
          });
        }

        // Retornar coleta atualizada
        return this.findById(id);
      }
    }

    return coleta;
  }

  /**
   * Regra condicional do diagrama de venda: os modelos com preço exigem o
   * valor; o modelo somente-propostas não admite preço nenhum.
   *
   * Fica no serviço, e não no DTO, porque depende da relação entre dois campos.
   */
  private validarPreco(coletaData: any): void {
    const comPreco = ['fixo', 'fixo_negociavel'].includes(coletaData.modeloPreco);
    const preco = coletaData.precoSugerido;

    if (comPreco && (preco === null || preco === undefined)) {
      throw new BadRequestException(
        `O modelo de preço '${coletaData.modeloPreco}' exige que você informe o valor.`,
      );
    }

    if (!comPreco && preco !== null && preco !== undefined) {
      throw new BadRequestException(
        'O modelo somente-propostas não aceita preço definido. Remova o valor ou troque o modelo.',
      );
    }
  }

  async create(userId: number, data: any) {
    const { materiais, disponibilidades, ...coletaData } = data;

    this.validarPreco(coletaData);

    const coleta = await this.prisma.coleta.create({
      data: {
        ...coletaData,
        geradorId: userId,
        formasPagamento: coletaData.formasPagamento || undefined,
        materiais: materiais?.length
          ? {
              create: materiais.map((m: any) => ({
                categoria: m.categoria,
                descricao: m.descricao,
                quantidadeEstimadaKg: m.quantidadeEstimadaKg,
                precoPorKg: m.precoPorKg,
                fotos: m.fotos || '[]',
              })),
            }
          : undefined,
        disponibilidades: disponibilidades?.length
          ? {
              create: disponibilidades.map((d: any) => ({
                dia: new Date(d.dia),
                horaInicio: new Date(`1970-01-01T${d.horaInicio}`),
                horaFim: new Date(`1970-01-01T${d.horaFim}`),
                tiposLogistica: d.tiposLogistica || ['retirada'],
              })),
            }
          : undefined,
      },
      include: {
        materiais: true,
        disponibilidades: true,
        gerador: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
      },
    });

    return coleta;
  }

  async updateStatus(
    id: number,
    userId: number,
    action: string,
    data?: any,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    const statusTransitions: Record<string, { from: ColetaStatus[]; to: ColetaStatus }> = {
      approve: {
        from: ['disponivel', 'negociando'],
        to: 'agendada',
      },
      start_transit: {
        from: ['agendada'],
        to: 'em_transito',
      },
      complete: {
        from: ['agendada', 'em_transito'],
        to: 'finalizada',
      },
      cancel: {
        from: ['disponivel', 'negociando', 'agendada'],
        to: 'cancelada',
      },
      negotiate: {
        from: ['disponivel'],
        to: 'negociando',
      },
    };

    const transition = statusTransitions[action];
    if (!transition) {
      throw new BadRequestException(`Ação inválida: ${action}`);
    }

    if (!transition.from.includes(coleta.status)) {
      throw new BadRequestException(
        `Não é possível executar '${action}' no status atual '${coleta.status}'`,
      );
    }

    const updateData: any = { status: transition.to };

    if (action === 'complete') {
      updateData.finalizadaEm = new Date();
    }

    if (action === 'cancel') {
      updateData.canceladaEm = new Date();
      updateData.motivoCancelamento = data?.motivo || null;
    }

    if (data?.compradorId) {
      updateData.compradorId = data.compradorId;
    }

    if (data?.precoFinal) {
      updateData.precoFinal = data.precoFinal;
    }

    const updated = await this.prisma.coleta.update({
      where: { id },
      data: updateData,
      include: {
        materiais: true,
        gerador: {
          select: { id: true, nomeCompleto: true },
        },
      },
    });

    return updated;
  }

  // ============================================================
  // DISPONIBILIDADES (Sprint 2)
  // ============================================================

  async listarDisponibilidades(coletaId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    const disponibilidades = await this.prisma.disponibilidade.findMany({
      where: {
        coletaId,
        reservado: false,
      },
      orderBy: [{ dia: 'asc' }, { horaInicio: 'asc' }],
    });

    return { data: disponibilidades };
  }

  async cadastrarDisponibilidades(
    coletaId: number,
    userId: number,
    disponibilidades: Array<{
      dia: string;
      horaInicio: string;
      horaFim: string;
      tiposLogistica?: string[];
    }>,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Só o gerador (dono da coleta) pode cadastrar disponibilidades
    if (coleta.geradorId !== userId) {
      throw new ForbiddenException('Apenas o dono da coleta pode cadastrar disponibilidades');
    }

    if (!disponibilidades || disponibilidades.length === 0) {
      throw new BadRequestException('Informe pelo menos uma disponibilidade');
    }

    // Validar e criar disponibilidades
    const criadas = await Promise.all(
      disponibilidades.map(async (d) => {
        if (!d.dia || !d.horaInicio || !d.horaFim) {
          throw new BadRequestException('Cada disponibilidade precisa de dia, horaInicio e horaFim');
        }

        return this.prisma.disponibilidade.create({
          data: {
            coletaId,
            dia: new Date(d.dia),
            horaInicio: new Date(`1970-01-01T${d.horaInicio}`),
            horaFim: new Date(`1970-01-01T${d.horaFim}`),
            tiposLogistica: d.tiposLogistica || ['retirada'],
          },
        });
      }),
    );

    return {
      message: `${criadas.length} disponibilidade(s) cadastrada(s)`,
      data: criadas,
    };
  }
}
