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
import {
  AuditoriaService,
  OrigemRequisicao,
  mascararEmail,
} from '../auditoria/auditoria.service';
import { LoginDto } from './dto/login.dto';
import { AlterarSenhaDto } from './dto/alterar-senha.dto';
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
    private readonly auditoria: AuditoriaService,
  ) {}

  /**
   * `origem` (IP e navegador) é opcional só para os testes e scripts que
   * chamam o serviço direto; o controller sempre a informa.
   *
   * Todo login — certo ou errado — vai para a trilha de auditoria. A falha é
   * o que mais importa registrar: é por ela que o painel de administração
   * mostra "5 tentativas na mesma conta". Tem de guardar o MOTIVO (`senha`,
   * `conta_inativa`, `email_desconhecido`) para a trilha ser útil, mas a
   * resposta ao cliente continua sendo a mesma mensagem genérica nos três
   * casos — dizer qual deles foi permitiria descobrir quais e-mails existem.
   */
  async login(dto: LoginDto, origem?: OrigemRequisicao) {
    const user = await this.prisma.usuario.findUnique({
      where: { email: dto.email },
    });

    if (!user || !user.ativo) {
      await this.auditoria.registrar({
        acao: 'login',
        entidade: 'usuario',
        entidadeId: user?.id ?? null,
        dadosDepois: {
          resultado: 'falha',
          motivo: user ? 'conta_inativa' : 'email_desconhecido',
          email: mascararEmail(dto.email),
        },
        ...origem,
      });
      throw new UnauthorizedException('Credenciais inválidas');
    }

    const passwordValid = await bcrypt.compare(dto.password, user.senhaHash);
    if (!passwordValid) {
      await this.auditoria.registrar({
        acao: 'login',
        entidade: 'usuario',
        entidadeId: user.id,
        dadosDepois: {
          resultado: 'falha',
          motivo: 'senha',
          email: mascararEmail(dto.email),
        },
        ...origem,
      });
      throw new UnauthorizedException('Credenciais inválidas');
    }

    await this.auditoria.registrar({
      usuarioId: user.id,
      acao: 'login',
      entidade: 'usuario',
      entidadeId: user.id,
      dadosDepois: { resultado: 'sucesso' },
      ...origem,
    });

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

  /**
   * Troca a senha de quem já está logado (issue #31, seção Conta).
   *
   * POR QUE A SENHA ATUAL É EXIGIDA, sendo que o usuário já passou pelo guard
   * e o token dele é válido:
   *
   *   porque o token é o que pode ter sido roubado. Um JWT deste projeto vale
   *   7 dias, o guard não consulta lista de revogação e não há como encerrar
   *   sessão remota (é o motivo de a seção Sessões da tela nascer
   *   desabilitada). Sem esta conferência, quem pusesse a mão num token
   *   trocaria a senha da vítima, e a troca EXPULSARIA A VÍTIMA DA PRÓPRIA
   *   CONTA — sem saber a senha nova, ela não entra mais; o atacante, sim.
   *   O roubo de um token viraria a perda definitiva da conta.
   *
   *   Com a conferência, o pior caso do token roubado continua ruim (o
   *   atacante age como o usuário até o token expirar), mas é reversível: a
   *   vítima ainda entra e ainda pode trocar a própria senha.
   *
   * O QUE ESTE MÉTODO NÃO FAZ, e é decisão consciente:
   *
   *   não invalida os tokens já emitidos, nem o de quem trocou. Fazer isso
   *   exige que o guard passe a consultar o banco a cada requisição, que é
   *   mudança de arquitetura e não cabe nesta entrega — a mesma razão pela
   *   qual a seção Sessões está desabilitada. Enquanto isso não existir,
   *   trocar a senha NÃO derruba um token roubado. É importante que quem ler
   *   este código saiba disso: a troca de senha protege o login futuro, não o
   *   presente.
   *
   * NENHUMA DAS DUAS SENHAS É REGISTRADA EM LUGAR NENHUM, nem em log de erro.
   * É por isso que as exceções aqui carregam texto fixo: uma mensagem
   * interpolada com o valor recebido acabaria no log de erro do servidor no
   * dia em que alguém envolvesse isto num `catch` genérico.
   */
  async alterarSenha(usuarioId: number, dto: AlterarSenhaDto) {
    const user = await this.prisma.usuario.findUnique({
      where: { id: usuarioId },
      select: { id: true, senhaHash: true, ativo: true },
    });

    if (!user || !user.ativo) {
      throw new UnauthorizedException('Usuário não encontrado ou inativo');
    }

    // A conferência da senha atual vem ANTES de qualquer outra validação de
    // negócio, e a ordem importa: se a checagem de "nova igual à atual"
    // viesse primeiro, ela responderia de formas diferentes conforme a senha
    // enviada — e isso transformaria a rota num oráculo que confirma qual é a
    // senha da conta para quem só tem o token.
    const atualConfere = await bcrypt.compare(dto.senhaAtual, user.senhaHash);
    if (!atualConfere) {
      throw new UnauthorizedException('Senha atual incorreta');
    }

    // Nova igual à atual é recusada. Não é só higiene: a tela diz "senha
    // alterada com sucesso", e dizer isso sem nada ter mudado faz o usuário
    // acreditar que resolveu um problema que continua de pé — por exemplo,
    // que tirou de circulação uma senha que ele acha que vazou.
    //
    // A comparação é feita com `bcrypt.compare` contra o hash, e não entre as
    // duas strings recebidas: assim ela também pega o caso de o usuário
    // digitar a senha de sempre no campo da nova, sem ter digitado a mesma
    // coisa nos dois campos.
    const igualAAtual = await bcrypt.compare(dto.novaSenha, user.senhaHash);
    if (igualAAtual) {
      throw new BadRequestException(
        'A nova senha deve ser diferente da senha atual',
      );
    }

    // Mesmo custo do cadastro e do reset. Um número menor aqui faria a senha
    // trocada ficar mais barata de quebrar do que a senha original.
    const saltRounds = 10;
    const senhaHash = await bcrypt.hash(dto.novaSenha, saltRounds);

    await this.prisma.usuario.update({
      where: { id: usuarioId },
      data: { senhaHash },
    });

    // A resposta é só a confirmação. Sem hash, sem token novo, sem dado de
    // sessão e sem o objeto do usuário: nada do que esta rota sabe precisa
    // atravessar a rede de volta, e o que não atravessa não vaza.
    return { message: 'Senha alterada com sucesso' };
  }
}
