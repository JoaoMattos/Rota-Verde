import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseIntPipe,
  Put,
  Req,
  UseGuards,
} from '@nestjs/common';
import type { Request } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { Roles, RolesGuard } from '../auth/roles';
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import { RegistrarPosicaoDto } from './dto/registrar-posicao.dto';
import { PosicaoService } from './posicao.service';

/**
 * A posição da carga em trânsito (issue #75).
 *
 * Escrever e parar são da transportadora; ler é do comprador e da própria
 * transportadora. Quem de fato pode o quê, em cada coleta, o serviço confere:
 * o papel na conta não diz que a pessoa é a transportadora **desta** coleta.
 *
 * O `PUT` não entra em `log_requisicao` (ver `deveGravar`): são centenas de
 * envios por viagem e nenhum diz algo que a trilha de auditoria já não diga.
 */
@Controller('posicao')
@UseGuards(JwtAuthGuard, RolesGuard)
export class PosicaoController {
  constructor(private readonly posicao: PosicaoService) {}

  @Roles('transportadora')
  @Put(':coletaId')
  registrar(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Body() dto: RegistrarPosicaoDto,
    @Req() req: Request,
  ) {
    const user = req.user as { id: number };
    return this.posicao.registrar(
      user.id,
      coletaId,
      dto,
      origemDaRequisicao(req),
    );
  }

  @Get(':coletaId')
  consultar(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as { id: number };
    return this.posicao.consultar(user.id, coletaId);
  }

  @Roles('transportadora')
  @Delete(':coletaId')
  parar(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as { id: number };
    return this.posicao.parar(user.id, coletaId, origemDaRequisicao(req));
  }
}
