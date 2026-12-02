import {
  Controller,
  Get,
  Post,
  Patch,
  Param,
  Body,
  Query,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { ColetasService } from './coletas.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { CreateColetaDto } from './dto/create-coleta.dto';
import type { Request } from 'express';

@ApiTags('Coletas')
@Controller('coletas')
export class ColetasController {
  constructor(private readonly coletasService: ColetasService) {}

  @Get()
  async findAll(
    @Query('status') status?: string,
    @Query('gerador_id') geradorId?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.coletasService.findAll({
      status: status as any,
      gerador_id: geradorId ? parseInt(geradorId, 10) : undefined,
      page: page ? parseInt(page, 10) : 1,
      limit: limit ? parseInt(limit, 10) : 20,
    });
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post()
  async create(@Req() req: Request, @Body() data: CreateColetaDto) {
    const user = req.user as any;
    return this.coletasService.create(user.id, data);
  }

  @Get(':id')
  async findById(@Param('id', ParseIntPipe) id: number) {
    return this.coletasService.findById(id);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Patch(':id/status')
  async updateStatus(
    @Param('id', ParseIntPipe) id: number,
    @Req() req: Request,
    // `compradorId` e `precoFinal` saíram do corpo: esta rota move o status e
    // nada mais. Quem define comprador e preço é o fluxo de compra, onde a
    // conta do dinheiro é fechada — aceitos aqui, deixavam qualquer
    // participante reescrever o preço de uma compra já paga de carona numa
    // mudança de status.
    @Body() body: { action: string; motivo?: string },
  ) {
    const user = req.user as any;
    return this.coletasService.updateStatus(id, user.id, body.action, body);
  }

  // ============================================================
  // DISPONIBILIDADES (Sprint 2)
  // ============================================================

  @Get(':id/disponibilidades')
  async listarDisponibilidades(@Param('id', ParseIntPipe) id: number) {
    return this.coletasService.listarDisponibilidades(id);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post(':id/disponibilidades')
  async cadastrarDisponibilidades(
    @Param('id', ParseIntPipe) id: number,
    @Req() req: Request,
    // Sem DTO nesta rota, então o ValidationPipe não atua: quem valida
    // `tiposLogistica` — obrigatório desde esta entrega — é o serviço.
    @Body() body: { disponibilidades: Array<{
      dia: string;
      horaInicio: string;
      horaFim: string;
      tiposLogistica: string[];
    }> },
  ) {
    const user = req.user as any;
    return this.coletasService.cadastrarDisponibilidades(id, user.id, body.disponibilidades);
  }
}
