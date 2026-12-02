import {
  Body,
  Controller,
  HttpCode,
  HttpStatus,
  Post,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { FreteService } from './frete.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { SugestaoFreteDto } from './dto/sugestao-frete.dto';

@ApiTags('Frete')
@Controller('frete')
export class FreteController {
  constructor(private readonly freteService: FreteService) {}

  /**
   * Sugere o frete do card a partir dos materiais.
   *
   * É POST porque a lista de materiais vai no corpo, não porque algo é criado —
   * daí o 200 em vez do 201 que o Nest devolveria sozinho. Nada é gravado aqui:
   * quem grava é a criação da coleta, em `freteSugerido`.
   *
   * Autenticada porque só quem publica card precisa perguntar, e porque a
   * fórmula é regra de negócio da plataforma; deixá-la aberta entregaria a
   * tabela de parâmetros inteira a qualquer um que chamasse a rota em sequência.
   */
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @HttpCode(HttpStatus.OK)
  @Post('sugestao')
  sugerir(@Body() dto: SugestaoFreteDto) {
    return this.freteService.sugerir(dto);
  }
}
