import { Controller, Get, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import type { Request } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { RotaService } from './rota.service';

/**
 * "A Minha Rota" (RF32). Qualquer papel autenticado: transportadora,
 * comprador que retira e vendedor que entrega têm paradas — o serviço decide
 * quais são de quem.
 */
@ApiTags('Minha rota')
@ApiBearerAuth()
@Controller('rota')
@UseGuards(JwtAuthGuard)
export class RotaController {
  constructor(private readonly rota: RotaService) {}

  /** `GET /rota/minha?dia=AAAA-MM-DD`; sem `dia`, hoje em America/Sao_Paulo. */
  @Get('minha')
  async minha(@Req() req: Request, @Query('dia') dia?: string) {
    const user = req.user as any;
    return this.rota.minhaRota(user.id, dia);
  }
}
