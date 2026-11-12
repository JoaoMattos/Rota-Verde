import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class UsersService {
  constructor(private readonly prisma: PrismaService) {}

  async findById(id: number) {
    const user = await this.prisma.usuario.findUnique({
      where: { id },
      include: { empresa: true },
    });

    if (!user || !user.ativo) {
      throw new NotFoundException('Usuário não encontrado');
    }

    const { senhaHash, ...userWithoutPassword } = user;
    return userWithoutPassword;
  }

  async findByEmail(email: string) {
    return this.prisma.usuario.findUnique({
      where: { email },
    });
  }

  async updateProfile(id: number, data: Record<string, any>) {
    // Campos que o próprio usuário não pode alterar por esta rota.
    //
    // `roles` é o mais importante da lista: sem removê-lo, bastava enviar
    // {"roles":"[\"admin\"]"} para o usuário se promover.
    //
    // `empresaId` também sai, pois vincularia a conta a uma empresa de
    // terceiro; e `ativo`/`deletadoEm` são estado administrativo.
    const {
      senhaHash,
      id: _,
      email,
      roles,
      empresaId,
      ativo,
      deletadoEm,
      criadoEm,
      ...safeData
    } = data;

    const user = await this.prisma.usuario.update({
      where: { id },
      data: safeData,
    });

    const { senhaHash: __, ...userWithoutPassword } = user;
    return userWithoutPassword;
  }

  async getPublicProfile(id: number) {
    const user = await this.prisma.usuario.findUnique({
      where: { id, ativo: true },
      select: {
        id: true,
        nomeCompleto: true,
        avatarUrl: true,
        sobre: true,
        cidade: true,
        estado: true,
        roles: true,
        fundadaEm: true,
        noAppDesde: true,
        certificados: true,
        empresa: {
          select: {
            id: true,
            razaoSocial: true,
            nomeFantasia: true,
            tipo: true,
            cidade: true,
            estado: true,
          },
        },
        avaliacoesRecebidas: {
          select: {
            nota: true,
            comentario: true,
            criadoEm: true,
            avaliador: {
              select: {
                id: true,
                nomeCompleto: true,
                avatarUrl: true,
              },
            },
          },
          orderBy: { criadoEm: 'desc' },
          take: 10,
        },
      },
    });

    if (!user) {
      throw new NotFoundException('Usuário não encontrado');
    }

    return user;
  }
}
