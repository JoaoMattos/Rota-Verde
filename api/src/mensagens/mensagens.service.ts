import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class MensagensService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Carrega a coleta garantindo que o usuário participa dela.
   *
   * O chat trata de negociação comercial entre partes identificadas. Sem esta
   * verificação, qualquer autenticado lia e escrevia em qualquer conversa.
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

  async findByColeta(coletaId: number, usuarioId: number) {
    await this.coletaDoParticipante(coletaId, usuarioId);

    const mensagens = await this.prisma.mensagem.findMany({
      where: { coletaId },
      include: {
        remetente: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: { criadoEm: 'asc' },
    });

    return { data: mensagens };
  }

  async create(coletaId: number, remetenteId: number, texto: string) {
    if (!texto || texto.trim().length === 0) {
      throw new BadRequestException('Texto da mensagem é obrigatório');
    }

    await this.coletaDoParticipante(coletaId, remetenteId);

    const mensagem = await this.prisma.mensagem.create({
      data: {
        coletaId,
        remetenteId,
        texto: texto.trim(),
      },
      include: {
        remetente: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
      },
    });

    return mensagem;
  }
}
