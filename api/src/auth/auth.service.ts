import {
  Injectable,
  UnauthorizedException,
  ConflictException,
  BadRequestException,
  NotFoundException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';

@Injectable()
export class AuthService {
  private resetCodes = new Map<string, { code: string; expiresAt: Date }>();

  constructor(
    private readonly prisma: PrismaService,
    private readonly jwtService: JwtService,
    private readonly geocoding: GeocodingService,
  ) {}

  async login(dto: LoginDto) {
    const user = await this.prisma.usuario.findUnique({
      where: { email: dto.email },
    });

    if (!user || !user.ativo) {
      throw new UnauthorizedException('Credenciais inválidas');
    }

    const passwordValid = await bcrypt.compare(dto.password, user.senhaHash);
    if (!passwordValid) {
      throw new UnauthorizedException('Credenciais inválidas');
    }

    const payload = { sub: user.id, email: user.email };
    const token = this.jwtService.sign(payload);

    const { senhaHash, ...userWithoutPassword } = user;

    return {
      access_token: token,
      user: userWithoutPassword,
    };
  }

  async register(dto: RegisterDto) {
    const existingUser = await this.prisma.usuario.findUnique({
      where: { email: dto.email },
    });

    if (existingUser) {
      throw new ConflictException('Email já cadastrado');
    }

    if (dto.cpf) {
      const existingCpf = await this.prisma.usuario.findUnique({
        where: { cpf: dto.cpf },
      });
      if (existingCpf) {
        throw new ConflictException('CPF já cadastrado');
      }
    }

    if (dto.cnpj) {
      const existingCnpj = await this.prisma.usuario.findUnique({
        where: { cnpj: dto.cnpj },
      });
      if (existingCnpj) {
        throw new ConflictException('CNPJ já cadastrado');
      }
    }

    const saltRounds = 10;
    const senhaHash = await bcrypt.hash(dto.password, saltRounds);

    const roles =
      dto.userType === 'Empresa' ? ['empresa', 'gerador'] : ['gerador'];

    // Melhor-esforço: endereço que não resolve deixa a conta sem coordenadas,
    // e o cadastro segue. O backfill (npm run geocode:backfill) recupera depois.
    const coords = await this.geocoding.geocodificar({
      endereco: dto.endereco,
      numero: dto.numero,
      cep: dto.cep,
    });

    const user = await this.prisma.usuario.create({
      data: {
        nomeCompleto: dto.nomeCompleto,
        email: dto.email,
        senhaHash,
        cpf: dto.cpf || null,
        cnpj: dto.cnpj || null,
        endereco: dto.endereco,
        cep: dto.cep,
        numero: dto.numero,
        latitude: coords?.latitude ?? null,
        longitude: coords?.longitude ?? null,
        roles: JSON.stringify(roles),
      },
    });

    const { senhaHash: _, ...userWithoutPassword } = user;

    const payload = { sub: user.id, email: user.email };
    const token = this.jwtService.sign(payload);

    return {
      access_token: token,
      user: userWithoutPassword,
    };
  }

  async forgotPassword(email: string) {
    const user = await this.prisma.usuario.findUnique({
      where: { email },
    });

    if (!user) {
      // Return success even if user not found to prevent email enumeration
      return { message: 'Se o email existir, um código será enviado' };
    }

    const code = Math.floor(100000 + Math.random() * 900000).toString();
    const expiresAt = new Date(Date.now() + 15 * 60 * 1000); // 15 minutes

    this.resetCodes.set(email, { code, expiresAt });

    // In production, send email with the code
    // For now, just store it in memory
    return { message: 'Se o email existir, um código será enviado' };
  }

  async verifyCode(email: string, code: string) {
    const stored = this.resetCodes.get(email);

    if (!stored) {
      throw new BadRequestException('Código inválido ou expirado');
    }

    if (stored.code !== code) {
      throw new BadRequestException('Código inválido ou expirado');
    }

    if (new Date() > stored.expiresAt) {
      this.resetCodes.delete(email);
      throw new BadRequestException('Código inválido ou expirado');
    }

    return { message: 'Código verificado com sucesso', valid: true };
  }

  async resetPassword(email: string, code: string, newPassword: string) {
    // Verify the code first
    await this.verifyCode(email, code);

    const user = await this.prisma.usuario.findUnique({
      where: { email },
    });

    if (!user) {
      throw new NotFoundException('Usuário não encontrado');
    }

    const saltRounds = 10;
    const senhaHash = await bcrypt.hash(newPassword, saltRounds);

    await this.prisma.usuario.update({
      where: { email },
      data: { senhaHash },
    });

    // Remove the used code
    this.resetCodes.delete(email);

    return { message: 'Senha redefinida com sucesso' };
  }
}
