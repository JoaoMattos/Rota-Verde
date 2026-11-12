import {
  Controller,
  Get,
  Post,
  Patch,
  Param,
  Body,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { TransporteService } from './transporte.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { Roles, RolesGuard } from '../auth/roles';
import type { Request } from 'express';

@Controller('transporte')
@UseGuards(JwtAuthGuard, RolesGuard)
export class TransporteController {
  constructor(private readonly transporteService: TransporteService) {}

  // ============================================================
  // TRANSPORTADORA: Listar cards de transporte disponíveis
  // ============================================================

  @Roles('transportadora')
  @Get('disponiveis')
  async listarDisponiveis(@Req() req: Request) {
    const user = req.user as any;
    return this.transporteService.listarDisponiveis(user.id);
  }

  // ============================================================
  // TRANSPORTADORA: Aceitar card com preço fixo
  // ============================================================

  @Roles('transportadora')
  @Patch(':propostaId/aceitar-fixo')
  async aceitarFixo(
    @Param('propostaId', ParseIntPipe) propostaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.transporteService.aceitarFixo(propostaId, user.id);
  }

  // ============================================================
  // TRANSPORTADORA: Enviar proposta de preço (modelo negociável)
  // ============================================================

  @Roles('transportadora')
  @Post(':propostaId/proposta-preco')
  async enviarPropostaPreco(
    @Param('propostaId', ParseIntPipe) propostaId: number,
    @Req() req: Request,
    @Body() body: { valorFrete: number; prazoEstimado?: string; observacoes?: string },
  ) {
    const user = req.user as any;
    return this.transporteService.enviarPropostaPreco(propostaId, user.id, body);
  }

  // ============================================================
  // COMPRADOR: Aceitar/Recusar proposta de frete
  // ============================================================

  @Patch(':propostaId/aceitar-proposta')
  async aceitarProposta(
    @Param('propostaId', ParseIntPipe) propostaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.transporteService.responderPropostaFrete(propostaId, user.id, 'aceitar');
  }

  @Patch(':propostaId/recusar-proposta')
  async recusarProposta(
    @Param('propostaId', ParseIntPipe) propostaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.transporteService.responderPropostaFrete(propostaId, user.id, 'recusar');
  }

  // ============================================================
  // MINHAS PROPOSTAS DE TRANSPORTE (visão transportadora)
  // ============================================================

  @Roles('transportadora')
  @Get('minhas-propostas')
  async minhasPropostas(@Req() req: Request) {
    const user = req.user as any;
    return this.transporteService.listarMinhasPropostas(user.id);
  }
}
