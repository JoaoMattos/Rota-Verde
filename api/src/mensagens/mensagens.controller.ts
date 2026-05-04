import {
  Controller,
  Get,
  Post,
  Param,
  Body,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { MensagensService } from './mensagens.service.js';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import type { Request } from 'express';

@Controller('mensagens')
@UseGuards(JwtAuthGuard)
export class MensagensController {
  constructor(private readonly mensagensService: MensagensService) {}

  @Get(':coletaId')
  async findByColeta(@Param('coletaId', ParseIntPipe) coletaId: number) {
    return this.mensagensService.findByColeta(coletaId);
  }

  @Post(':coletaId')
  async create(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body('texto') texto: string,
  ) {
    const user = req.user as any;
    return this.mensagensService.create(coletaId, user.id, texto);
  }
}
