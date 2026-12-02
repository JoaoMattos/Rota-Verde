import {
  Controller,
  Get,
  Header,
  Post,
  Patch,
  Param,
  Body,
  Query,
  UseGuards,
  Req,
  Res,
  ParseIntPipe,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { ColetasService } from './coletas.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { JwtOpcionalGuard } from '../auth/jwt-opcional.guard';
import { CreateColetaDto } from './dto/create-coleta.dto';
import { CacheDaListaDeAnuncios } from './cache-da-lista';
import { chaveDaLista, lerFiltrosDaLista } from './filtros-da-lista';
import type { Request, Response } from 'express';

/** Uma semana: a foto do anúncio não muda depois de publicada. */
const CACHE_DA_FOTO = 'public, max-age=604800';

@ApiTags('Coletas')
@Controller('coletas')
export class ColetasController {
  constructor(
    private readonly coletasService: ColetasService,
    private readonly cacheDaLista: CacheDaListaDeAnuncios,
  ) {}

  /**
   * A lista pública de anúncios, servida do cache quando a mesma página já
   * foi calculada há menos de 20 s sem escrita no meio (ver
   * `CacheDaListaDeAnuncios`). Sai como TEXTO JSON pronto — é o que o cache
   * guarda, para cinquenta pedidos iguais não serializarem a mesma lista
   * cinquenta vezes. Por isso o `Content-Type` explícito: sem ele o Express
   * mandaria o texto como HTML.
   */
  @Get()
  @Header('Content-Type', 'application/json; charset=utf-8')
  async findAll(
    @Query('status') status?: string,
    @Query('gerador_id') geradorId?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ): Promise<string> {
    const filtros = lerFiltrosDaLista({
      status,
      gerador_id: geradorId,
      page,
      limit,
    });
    return this.cacheDaLista.obter(chaveDaLista(filtros), async () =>
      JSON.stringify(await this.coletasService.findAll(filtros)),
    );
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post()
  async create(@Req() req: Request, @Body() data: CreateColetaDto) {
    const user = req.user as any;
    return this.coletasService.create(user.id, data);
  }

  /**
   * A leitura do card. Pública como sempre; com token, o serviço sabe quem
   * lê e mostra a prova de recebimento só a quem participa da operação (ver
   * `ColetasService.findById`).
   */
  @UseGuards(JwtOpcionalGuard)
  @Get(':id')
  async findById(@Param('id', ParseIntPipe) id: number, @Req() req: Request) {
    const leitor = (req.user as { id?: unknown; roles?: unknown } | null) ?? null;
    return this.coletasService.findById(
      id,
      leitor && typeof leitor.id === 'number'
        ? { id: leitor.id, roles: leitor.roles }
        : null,
    );
  }

  /**
   * Uma foto do anúncio, inteira, como IMAGEM (e não base64 dentro de JSON):
   * é o endereço que a leitura do card devolve em `materiais[].fotos[].url`.
   * Pública como o card, com cache de uma semana e ETag — a foto não muda, e
   * quem já a viu não a baixa de novo.
   */
  @Get(':id/fotos/:indice')
  async foto(
    @Param('id', ParseIntPipe) id: number,
    @Param('indice', ParseIntPipe) indice: number,
    @Req() req: Request,
    @Res() res: Response,
  ) {
    const foto = await this.coletasService.fotoDoAnuncio(id, indice);
    res.set({
      'Content-Type': foto.tipo,
      'Cache-Control': CACHE_DA_FOTO,
      ETag: foto.etag,
      // O tipo vem do prefixo gravado com a foto; o navegador não deve
      // adivinhar outro.
      'X-Content-Type-Options': 'nosniff',
    });
    // `req.fresh` compara o If-None-Match do navegador com o ETag acima.
    if (req.fresh) {
      res.status(304).end();
      return;
    }
    res.send(foto.bytes);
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
