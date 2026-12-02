import { Body, Controller, Get, Patch, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { PreferenciasService } from './preferencias.service';
import { AtualizarPreferenciasDto } from './dto/atualizar-preferencias.dto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import type { Request } from 'express';

/**
 * As preferências da conta (issue #31, tela de Configurações).
 *
 * As duas rotas são do USUÁRIO LOGADO e só dele: o id vem de `req.user`,
 * carimbado pela JwtStrategy, e não há rota por `:id`. Preferência de
 * terceiro não é nem leitura pública — saber quais avisos alguém desligou
 * conta algo sobre ele.
 *
 * O guard está no controller inteiro, e não rota a rota, porque aqui não
 * existe nem pode vir a existir rota pública: a decisão fica tomada de
 * antemão para a próxima rota que alguém acrescentar.
 */
@ApiTags('Preferências')
@ApiBearerAuth()
@Controller('preferencias')
@UseGuards(JwtAuthGuard)
export class PreferenciasController {
  constructor(private readonly preferencias: PreferenciasService) {}

  @Get()
  async buscar(@Req() req: Request) {
    const user = req.user as any;
    return this.preferencias.buscar(user.id);
  }

  /**
   * PATCH e não PUT: os dois blocos são opcionais e o que não vier é
   * preservado. Ver `PreferenciasService.mesclar`.
   */
  @Patch()
  async atualizar(@Req() req: Request, @Body() dto: AtualizarPreferenciasDto) {
    const user = req.user as any;
    return this.preferencias.atualizar(user.id, dto);
  }
}
