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
import { MensagensService } from './mensagens.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import type { Request } from 'express';

@Controller('mensagens')
@UseGuards(JwtAuthGuard)
export class MensagensController {
  constructor(private readonly mensagensService: MensagensService) {}

  /**
   * Precisa vir antes de @Get(':coletaId'). O Nest casa as rotas na ordem em
   * que foram declaradas, e a de baixo mandaria a palavra 'conversas' para o
   * ParseIntPipe, que responderia 400 em vez de listar as conversas.
   */
  @Get('conversas')
  async listarConversas(@Req() req: Request) {
    const user = req.user as any;
    return this.mensagensService.listarConversas(user.id);
  }

  @Get(':coletaId')
  async findByColeta(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.mensagensService.findByColeta(coletaId, user.id);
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
