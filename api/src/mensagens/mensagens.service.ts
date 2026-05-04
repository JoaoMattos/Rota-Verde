import {
  Injectable,
  NotFoundException,
  BadRequestException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';

@Injectable()
export class MensagensService {
  constructor(private readonly prisma: PrismaService) {}

  async findByColeta(coletaId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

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

    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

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
