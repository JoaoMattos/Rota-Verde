import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseIntPipe,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import type { Request } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import { BloqueiosService } from './bloqueios.service';
import { BloquearDto } from './dto/bloquear.dto';

/**
 * Bloqueio de pessoas. Todas as rotas exigem login e só enxergam os bloqueios
 * de quem chama: não existe rota que liste os bloqueios de outra pessoa.
 * A visão da equipe (quem foi bloqueado por muita gente) fica em
 * `GET /admin/bloqueios`.
 */
@Controller('bloqueios')
@UseGuards(JwtAuthGuard)
export class BloqueiosController {
  constructor(private readonly bloqueios: BloqueiosService) {}

  @Get()
  listar(@Req() req: Request) {
    const user = req.user as { id: number };
    return this.bloqueios.listar(user.id);
  }

  @Post()
  bloquear(@Req() req: Request, @Body() dto: BloquearDto) {
    const user = req.user as { id: number };
    return this.bloqueios.bloquear(user.id, dto, origemDaRequisicao(req));
  }

  @Delete(':usuarioId')
  @HttpCode(204)
  async desbloquear(
    @Param('usuarioId', ParseIntPipe) usuarioId: number,
    @Req() req: Request,
  ) {
    const user = req.user as { id: number };
    await this.bloqueios.desbloquear(user.id, usuarioId, origemDaRequisicao(req));
  }
}
