import {
  Controller,
  Post,
  Patch,
  Body,
  Req,
  UseGuards,
  BadRequestException,
  UnauthorizedException,
} from '@nestjs/common';
import { AuthService } from './auth.service';
import { JwtAuthGuard } from './jwt-auth.guard';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';
import { AlterarSenhaDto } from './dto/alterar-senha.dto';
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import {
  LimiteDeTentativasService,
  TipoDeFalha,
} from './limite-de-tentativas.service';
import {
  ContaFalhasDe,
  LimiteDaTrocaDeSenhaGuard,
  LimiteDeTentativasGuard,
} from './limite-de-tentativas.guard';
import type { Request } from 'express';
import { ApiBearerAuth, ApiExcludeEndpoint, ApiTags } from '@nestjs/swagger';

/**
 * Todas as rotas de /auth passam pelo limite de tentativas (RNF12): o teto
 * por IP vale para todas, e login, verificação de código e redefinição de
 * senha também contam as falhas por e-mail. O guard só LÊ os contadores;
 * quem conta a falha é cada rota, aqui, porque só ela sabe se a senha ou o
 * código estavam errados.
 */
@ApiTags('Acesso')
@Controller('auth')
@UseGuards(LimiteDeTentativasGuard)
export class AuthController {
  constructor(
    private readonly authService: AuthService,
    private readonly limites: LimiteDeTentativasService,
  ) {}

  /**
   * Roda a operação contando a falha do tipo [tipo] quando ela é a recusa
   * esperada (senha ou código errado), e zerando o contador deste e-mail
   * neste IP quando [zerarNoSucesso]. Qualquer outro erro — banco fora do ar,
   * por exemplo — passa sem contar: não é tentativa errada de ninguém.
   */
  private async contando<T>(
    tipo: TipoDeFalha,
    email: unknown,
    req: Request,
    recusa: new (...args: any[]) => Error,
    operacao: () => Promise<T>,
    zerarNoSucesso = true,
  ): Promise<T> {
    const ip = origemDaRequisicao(req).ip ?? 'sem-ip';
    try {
      const resultado = await operacao();
      if (zerarNoSucesso) this.limites.limparFalhas(tipo, email, ip);
      return resultado;
    } catch (erro) {
      if (erro instanceof recusa) this.limites.registrarFalha(tipo, email, ip);
      throw erro;
    }
  }

  /**
   * A trilha de auditoria continua onde estava, no serviço: certo ou errado,
   * todo login que chega até aqui é registrado lá, como antes. O limite só
   * acrescenta a contagem — e a tentativa barrada antes de chegar, que o
   * guard registra com o motivo `limite_de_tentativas`.
   */
  @Post('login')
  @ContaFalhasDe('login')
  async login(@Body() dto: LoginDto, @Req() req: Request) {
    return this.contando('login', dto.email, req, UnauthorizedException, () =>
      this.authService.login(dto, origemDaRequisicao(req)),
    );
  }

  @Post('register')
  async register(@Body() dto: RegisterDto) {
    return this.authService.register(dto);
  }

  /**
   * A recuperação de senha por código (`forgot-password`, `verify-code` e
   * `reset-password`) ficou fora do escopo do produto: as rotas continuam no
   * código, com o limite de tentativas, mas não aparecem na documentação.
   */
  @ApiExcludeEndpoint()
  @Post('forgot-password')
  async forgotPassword(@Body('email') email: string) {
    return this.authService.forgotPassword(email);
  }

  /**
   * O código tem seis dígitos: sem limite, um script percorre o milhão de
   * combinações. Acertar aqui NÃO zera o contador — o código ainda vai ser
   * usado na redefinição, e é ela que encerra a recuperação.
   */
  @ApiExcludeEndpoint()
  @Post('verify-code')
  @ContaFalhasDe('codigo')
  async verifyCode(
    @Body('email') email: string,
    @Body('code') code: string,
    @Req() req: Request,
  ) {
    return this.contando(
      'codigo',
      email,
      req,
      BadRequestException,
      () => this.authService.verifyCode(email, code),
      false,
    );
  }

  @ApiExcludeEndpoint()
  @Post('reset-password')
  @ContaFalhasDe('codigo')
  async resetPassword(
    @Body('email') email: string,
    @Body('code') code: string,
    @Body('newPassword') newPassword: string,
    @Req() req: Request,
  ) {
    return this.contando('codigo', email, req, BadRequestException, () =>
      this.authService.resetPassword(email, code, newPassword),
    );
  }

  /**
   * Troca de senha do usuário logado (issue #31, seção Conta).
   *
   * É a ÚNICA rota deste controller com guard, e tem de ser: todas as outras
   * são de quem ainda não entrou. Aqui o id do usuário vem de `req.user`,
   * carimbado pela JwtStrategy, e NUNCA do corpo — aceitar um `usuarioId` no
   * corpo faria da rota um jeito de trocar a senha de terceiros.
   *
   * O DTO tem decorators em todos os campos porque o ValidationPipe global
   * roda com `whitelist: true`: campo sem decorator é descartado EM SILÊNCIO,
   * e um `novaSenha` descartado chegaria ao serviço como `undefined`.
   *
   * Cinco senhas atuais erradas do mesmo usuário em 15 minutos, e a próxima
   * volta 429 (`LimiteDaTrocaDeSenhaGuard`, que vem DEPOIS do JwtAuthGuard
   * porque precisa saber quem é o usuário). A senha atual errada é a única
   * recusa 401 que chega até aqui — conta inativa o JwtAuthGuard já barrou —,
   * e é ela que conta; trocar com sucesso zera o contador. Os outros erros
   * (nova igual à atual, banco fora do ar) não são tentativa de adivinhar
   * nada, e passam sem contar.
   */
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard, LimiteDaTrocaDeSenhaGuard)
  @Patch('senha')
  async alterarSenha(@Req() req: Request, @Body() dto: AlterarSenhaDto) {
    const user = req.user as any;
    try {
      const resposta = await this.authService.alterarSenha(user.id, dto);
      this.limites.limparFalhasNaTrocaDeSenha(user.id);
      return resposta;
    } catch (erro) {
      if (erro instanceof UnauthorizedException) {
        this.limites.registrarFalhaNaTrocaDeSenha(user.id);
      }
      throw erro;
    }
  }
}
