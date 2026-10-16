import { Controller, Post, Patch, Body, Req, UseGuards } from '@nestjs/common';
import { AuthService } from './auth.service';
import { JwtAuthGuard } from './jwt-auth.guard';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';
import { AlterarSenhaDto } from './dto/alterar-senha.dto';
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import type { Request } from 'express';

@Controller('auth')
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('login')
  async login(@Body() dto: LoginDto, @Req() req: Request) {
    return this.authService.login(dto, origemDaRequisicao(req));
  }

  @Post('register')
  async register(@Body() dto: RegisterDto) {
    return this.authService.register(dto);
  }

  @Post('forgot-password')
  async forgotPassword(@Body('email') email: string) {
    return this.authService.forgotPassword(email);
  }

  @Post('verify-code')
  async verifyCode(
    @Body('email') email: string,
    @Body('code') code: string,
  ) {
    return this.authService.verifyCode(email, code);
  }

  @Post('reset-password')
  async resetPassword(
    @Body('email') email: string,
    @Body('code') code: string,
    @Body('newPassword') newPassword: string,
  ) {
    return this.authService.resetPassword(email, code, newPassword);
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
   */
  @UseGuards(JwtAuthGuard)
  @Patch('senha')
  async alterarSenha(@Req() req: Request, @Body() dto: AlterarSenhaDto) {
    const user = req.user as any;
    return this.authService.alterarSenha(user.id, dto);
  }
}
