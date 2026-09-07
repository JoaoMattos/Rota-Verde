import {
  Injectable,
  UnauthorizedException,
  ConflictException,
  BadRequestException,
  NotFoundException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { Prisma, EmpresaTipo } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { LoginDto } from './dto/login.dto';
import {
  RegisterDto,
  PerfilOperacao,
  PERFIS_OPERACAO,
  ROLES_POR_PERFIL,
  PERFIL_PADRAO,
} from './dto/register.dto';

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

    const perfis = this.resolverPerfis(dto.perfis);
    const roles = this.montarRoles(perfis, dto.userType);

    const saltRounds = 10;
    const senhaHash = await bcrypt.hash(dto.password, saltRounds);

    // Geocodificação fica fora da transação: é chamada de rede com timeout de
    // segundos, e mantê-la dentro prenderia uma conexão do banco à espera de um
    // serviço externo.
    //
    // Melhor-esforço: endereço que não resolve deixa a conta sem coordenadas, e
    // o cadastro segue. O backfill (npm run geocode:backfill) recupera depois.
    const coords = await this.geocoding.geocodificar({
      endereco: dto.endereco,
      numero: dto.numero,
      cep: dto.cep,
    });

    // Empresa e usuário são gravados juntos: um cadastro de pessoa jurídica que
    // falhe pela metade deixaria uma empresa órfã, sem nenhum usuário associado.
    const user = await this.prisma.$transaction(async (tx) => {
      const empresaId = await this.resolverEmpresa(tx, dto, perfis);

      return tx.usuario.create({
        data: {
          empresaId,
          nomeCompleto: dto.nomeCompleto,
          email: dto.email,
          senhaHash,
          cpf: dto.cpf || null,
          cnpj: dto.cnpj || null,
          telefone: dto.telefone || null,
          endereco: dto.endereco,
          cep: dto.cep,
          numero: dto.numero,
          latitude: coords?.latitude ?? null,
          longitude: coords?.longitude ?? null,
          roles: JSON.stringify(roles),
        },
        include: { empresa: true },
      });
    });

    const { senhaHash: _, ...userWithoutPassword } = user;

    const payload = { sub: user.id, email: user.email };
    const token = this.jwtService.sign(payload);

    return {
      access_token: token,
      user: userWithoutPassword,
    };
  }

  /**
   * Valida os perfis informados no cadastro e aplica o padrão quando ausentes.
   *
   * Cadastros anteriores à introdução do campo não enviam `perfis`; nesse caso
   * o participante entra como gerador, que era o comportamento único.
   */
  private resolverPerfis(perfis?: PerfilOperacao[]): PerfilOperacao[] {
    if (!perfis || perfis.length === 0) {
      return [PERFIL_PADRAO];
    }

    const invalidos = perfis.filter((p) => !PERFIS_OPERACAO.includes(p));
    if (invalidos.length > 0) {
      throw new BadRequestException(
        `Perfil inválido: ${invalidos.join(', ')}. Valores aceitos: ${PERFIS_OPERACAO.join(', ')}`,
      );
    }

    return [...new Set(perfis)];
  }

  /**
   * Converte os perfis de atuação nos papéis usados para autorização.
   */
  private montarRoles(
    perfis: PerfilOperacao[],
    userType: RegisterDto['userType'],
  ): string[] {
    const roles = perfis.flatMap((p) => ROLES_POR_PERFIL[p]);

    if (userType === 'Empresa') {
      roles.push('empresa');
    }

    return [...new Set(roles)];
  }

  /**
   * Cria ou reaproveita a empresa vinculada ao cadastro de pessoa jurídica.
   *
   * Retorna `null` para pessoa física ou quando o CNPJ não foi informado, caso
   * em que o usuário fica sem empresa associada.
   */
  private async resolverEmpresa(
    tx: Prisma.TransactionClient,
    dto: RegisterDto,
    perfis: PerfilOperacao[],
  ): Promise<number | null> {
    if (dto.userType !== 'Empresa' || !dto.cnpj) {
      return null;
    }

    const existente = await tx.empresa.findUnique({
      where: { cnpj: dto.cnpj },
    });

    if (existente) {
      return existente.id;
    }

    // O primeiro perfil define o tipo da empresa. Os nomes dos perfis coincidem
    // com os valores de EmpresaTipo, então a conversão é direta.
    const empresa = await tx.empresa.create({
      data: {
        razaoSocial: dto.razaoSocial || dto.nomeCompleto,
        cnpj: dto.cnpj,
        tipo: perfis[0] as EmpresaTipo,
        email: dto.email,
        telefone: dto.telefone || null,
        endereco: dto.endereco,
        cep: dto.cep,
        numero: dto.numero,
      },
    });

    return empresa.id;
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
