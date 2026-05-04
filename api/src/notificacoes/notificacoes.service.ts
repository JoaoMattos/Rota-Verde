import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';

@Injectable()
export class NotificacoesService {
  constructor(private readonly prisma: PrismaService) {}

  async findByUser(userId: number) {
    const notificacoes = await this.prisma.notificacao.findMany({
      where: { usuarioId: userId },
      orderBy: { criadoEm: 'desc' },
      take: 50,
    });

    const unreadCount = await this.prisma.notificacao.count({
      where: { usuarioId: userId, lida: false },
    });

    return {
      data: notificacoes,
      unreadCount,
    };
  }

  async markAllAsRead(userId: number) {
    const result = await this.prisma.notificacao.updateMany({
      where: { usuarioId: userId, lida: false },
      data: {
        lida: true,
        lidaEm: new Date(),
      },
    });

    return {
      message: 'Notificações marcadas como lidas',
      count: result.count,
    };
  }
}
