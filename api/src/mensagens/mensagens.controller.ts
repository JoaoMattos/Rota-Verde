import {
  Controller,
  Get,
  Post,
  Param,
  Body,
  Query,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { MensagensService } from './mensagens.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { EnviarMensagemDto } from './dto/enviar-mensagem.dto';
import {
  ConsultarConversaDto,
  ConsultarNovasDto,
} from './dto/consultar-mensagens.dto';
import type { Request } from 'express';

@ApiTags('Mensagens')
@ApiBearerAuth()
@Controller('mensagens')
@UseGuards(JwtAuthGuard)
export class MensagensController {
  constructor(private readonly mensagensService: MensagensService) {}

  /**
   * ORDEM DAS ROTAS IMPORTA AQUI, e mais do que antes.
   *
   * O Nest casa na ordem em que foram declaradas. As duas de segmento
   * literal — 'conversas' e 'anexo/:mensagemId' — vêm primeiro, senão a
   * `@Get(':coletaId')` lá embaixo mandaria a palavra 'conversas' para o
   * ParseIntPipe e responderia 400 em vez de listar as conversas.
   *
   * ('anexo/:mensagemId' e ':coletaId/novas' não brigam entre si, porque cada
   * uma exige um literal em uma posição diferente. Mesmo assim ficam as duas
   * acima da genérica: a regra fácil de lembrar é "literal antes de
   * parâmetro", e quem acrescentar a próxima rota não precisa refazer a
   * análise.)
   */
  @Get('conversas')
  async listarConversas(@Req() req: Request) {
    const user = req.user as any;
    return this.mensagensService.listarConversas(user.id);
  }

  /**
   * Conteúdo do anexo, uma imagem por vez.
   *
   * Rota separada porque o conteúdo é uma data URL de até 2 MB e não sai em
   * nenhuma das rotas de listagem — nem na abertura da conversa, nem no
   * polling, que a repetiria a cada ciclo.
   */
  @Get('anexo/:mensagemId')
  async anexo(
    @Param('mensagemId', ParseIntPipe) mensagemId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.mensagensService.anexoDaMensagem(mensagemId, user.id);
  }

  /**
   * Delta do polling. Não marca leitura — veja o comentário de
   * `novasMensagens` no serviço, que é onde a armadilha está explicada.
   */
  @Get(':coletaId/novas')
  async novas(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Query() query: ConsultarNovasDto,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.mensagensService.novasMensagens(
      coletaId,
      user.id,
      query.depoisDe ?? 0,
    );
  }

  @Get(':coletaId')
  async findByColeta(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Query() query: ConsultarConversaDto,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.mensagensService.findByColeta(coletaId, user.id, query.q);
  }

  /**
   * Leitura explícita, chamada pelo cliente quando a aba volta a ficar
   * visível. É POST, e não GET, porque escreve.
   */
  @Post(':coletaId/lida')
  async marcarLida(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.mensagensService.marcarLida(coletaId, user.id);
  }

  /**
   * O `@Body('texto')` cru saiu daqui. Com o `ValidationPipe` global rodando
   * `whitelist: true`, campo sem decorator no DTO é descartado em silêncio —
   * então sem a classe o `anexo` nunca chegaria ao serviço.
   */
  @Post(':coletaId')
  async create(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
    @Body() dto: EnviarMensagemDto,
  ) {
    const user = req.user as any;
    return this.mensagensService.create(coletaId, user.id, dto);
  }
}
