import {
  Controller,
  Post,
  Patch,
  Get,
  Param,
  Body,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { ComprasService } from './compras.service';
import { DefinirLogisticaDto } from './dto/definir-logistica.dto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import type { Request } from 'express';

@ApiTags('Compras')
@ApiBearerAuth()
@Controller('compras')
@UseGuards(JwtAuthGuard)
export class ComprasController {
  constructor(private readonly comprasService: ComprasService) {}

  // ============================================================
  // COMPRA DIRETA (preço fixo)
  // ============================================================

  @Post(':coletaId/aceitar')
  async aceitarPrecoFixo(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.comprasService.aceitarPrecoFixo(coletaId, user.id);
  }

  // ============================================================
  // PROPOSTA DE PREÇO (modelo variável / fixo_negociavel)
  // ============================================================

  @Post(':coletaId/proposta')
  async enviarProposta(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() body: { valorProposto: number; justificativa?: string; negociacaoPaiId?: number },
  ) {
    const user = req.user as any;
    return this.comprasService.enviarProposta(coletaId, user.id, body);
  }

  // ============================================================
  // GERADOR RESPONDE PROPOSTA
  // ============================================================

  @Patch('negociacao/:negociacaoId/aceitar')
  async aceitarProposta(
    @Param('negociacaoId', ParseIntPipe) negociacaoId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.comprasService.responderProposta(negociacaoId, user.id, 'aceitar');
  }

  @Patch('negociacao/:negociacaoId/recusar')
  async recusarProposta(
    @Param('negociacaoId', ParseIntPipe) negociacaoId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.comprasService.responderProposta(negociacaoId, user.id, 'recusar');
  }

  // As duas rotas acima respondem também a CONTRAPROPOSTA do vendedor: quem
  // responde é sempre a parte que não propôs (o comprador, nesse caso). A
  // contraproposta em si é enviada por `POST :coletaId/proposta` com
  // `negociacaoPaiId`, o mesmo corpo que o app já usava.

  /** O histórico da negociação, rodada a rodada (RF23), para as duas partes. */
  @Get('negociacao/:negociacaoId/rodadas')
  async rodadas(
    @Param('negociacaoId', ParseIntPipe) negociacaoId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.comprasService.listarRodadas(negociacaoId, user.id);
  }

  // ============================================================
  // LISTAR NEGOCIAÇÕES DO USUÁRIO
  // ============================================================

  @Get('minhas-propostas')
  async minhasPropostas(@Req() req: Request) {
    const user = req.user as any;
    return this.comprasService.listarMinhasPropostas(user.id);
  }

  @Get('propostas-recebidas')
  async propostasRecebidas(@Req() req: Request) {
    const user = req.user as any;
    return this.comprasService.listarPropostasRecebidas(user.id);
  }

  // ============================================================
  // AGENDAMENTO (Sprint 2)
  // ============================================================

  @Post(':coletaId/agendar')
  async agendarColeta(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() body: { disponibilidadeId: number; tipoLogistica?: string },
  ) {
    const user = req.user as any;
    // `tipoLogistica` é opcional: compra antiga e cliente com JS em cache não
    // mandam o campo, e o serviço trata a ausência. O que ele NÃO faz é
    // recusar o agendamento por causa dela.
    return this.comprasService.agendarColeta(
      coletaId,
      user.id,
      body.disponibilidadeId,
      body.tipoLogistica,
    );
  }

  // ============================================================
  // TIPO DE ENTREGA / LOGÍSTICA (Sprint 3)
  // ============================================================

  @Patch(':coletaId/desistir')
  async desistirCompra(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.comprasService.desistirCompra(coletaId, user.id);
  }

  @Patch(':coletaId/responder-compra')
  async responderCompra(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() body: { aceitar: boolean; motivo?: string },
  ) {
    const user = req.user as any;
    return this.comprasService.responderCompra(
      coletaId,
      user.id,
      body.aceitar,
      body.motivo,
    );
  }

  @Patch(':coletaId/logistica')
  async definirLogistica(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() body: DefinirLogisticaDto,
  ) {
    const user = req.user as any;
    return this.comprasService.definirLogistica(coletaId, user.id, body);
  }

  // ============================================================
  // FINALIZAÇÃO DA ENTREGA E PAGAMENTO (Sprint 4)
  // ============================================================

  @Patch(':coletaId/finalizar-entrega')
  async finalizarEntrega(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() body: {
      quantidadeRealKg?: number;
      observacoes?: string;
      fotos?: string[];
    },
  ) {
    const user = req.user as any;
    return this.comprasService.finalizarEntrega(coletaId, user.id, body);
  }

  @Get(':coletaId/transacao')
  async getTransacao(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.comprasService.getTransacao(coletaId, user.id);
  }
}
