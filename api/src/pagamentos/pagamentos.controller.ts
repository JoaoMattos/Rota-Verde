import {
  Body,
  Controller,
  Get,
  Param,
  ParseIntPipe,
  Patch,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { PagamentosService } from './pagamentos.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { ConfirmarSimuladoDto, CriarPagamentoDto } from './dto/criar-pagamento.dto';
import type { Request } from 'express';

/**
 * A classe não tem `@UseGuards`, e cada rota declara o seu.
 *
 * `GET /pagamentos/provedor` precisa ser público: a advertência de que nenhum
 * pagamento é real não pode depender de ter conta no sistema. A alternativa
 * seria pôr o guard na classe e abrir uma exceção com um decorator `@Public()`
 * — que exigiria um guard próprio lendo essa marca, coisa que este projeto não
 * tem. Guard por rota diz a mesma coisa sem inventar infraestrutura, e deixa
 * visível em cada linha quem pode chamar o quê.
 *
 * Quem pode o quê está dentro do serviço, que é onde mora a informação de quem
 * é comprador, vendedor ou transportadora daquela coleta.
 */
@ApiTags('Pagamentos')
@Controller('pagamentos')
export class PagamentosController {
  constructor(private readonly pagamentosService: PagamentosService) {}

  // ============================================================
  // PROVEDOR ATIVO — PÚBLICO
  // ============================================================

  /**
   * Declarada antes de `GET /:coletaId` de propósito: o Nest casa as rotas na
   * ordem em que aparecem, e na ordem inversa "provedor" cairia no parâmetro
   * numérico.
   */
  @Get('provedor')
  provedor() {
    return this.pagamentosService.descreverProvedor();
  }

  // ============================================================
  // ABRIR COBRANÇA — só o comprador
  // ============================================================

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post(':coletaId')
  async criar(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() body: CriarPagamentoDto,
  ) {
    const user = req.user as any;
    return this.pagamentosService.criar(coletaId, user.id, body);
  }

  // ============================================================
  // CONSULTA — comprador, vendedor e transportadora da coleta
  // ============================================================

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get(':coletaId')
  async consultar(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.pagamentosService.consultarPorColeta(coletaId, user.id);
  }

  // ============================================================
  // CONFIRMAÇÃO DO PIX SIMULADO — só o comprador
  // ============================================================

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post(':pagamentoId/confirmar-simulado')
  async confirmarSimulado(
    @Param('pagamentoId', ParseIntPipe) pagamentoId: number,
    @Req() req: Request,
    @Body() body: ConfirmarSimuladoDto,
  ) {
    const user = req.user as any;
    return this.pagamentosService.confirmarSimulado(
      pagamentoId,
      user.id,
      body?.resultado,
    );
  }

  // ============================================================
  // CANCELAMENTO — só o comprador, só cobrança aguardando
  // ============================================================

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Patch(':pagamentoId/cancelar')
  async cancelar(
    @Param('pagamentoId', ParseIntPipe) pagamentoId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.pagamentosService.cancelar(pagamentoId, user.id);
  }
}
