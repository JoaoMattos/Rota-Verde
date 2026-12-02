import {
  Controller,
  Get,
  Param,
  ParseIntPipe,
  Post,
  Req,
  Res,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { DocumentosService } from './documentos.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import type { Request, Response } from 'express';

/**
 * A classe não tem `@UseGuards`, e cada rota declara o seu — mesma disciplina
 * de `PagamentosController`, e pela mesma razão.
 *
 * `GET /documentos/provedor` precisa ser público: a advertência de que nenhum
 * destes documentos é NF-e autorizada nem MTR registrado não pode depender de
 * ter conta no sistema. Quem avalia o trabalho confere em um clique, sem
 * login. Pôr o guard na classe e abrir exceção com um `@Public()` exigiria um
 * guard próprio lendo essa marca, coisa que este projeto não tem; guard por
 * rota diz a mesma coisa sem inventar infraestrutura, e deixa visível em cada
 * linha quem pode chamar o quê.
 *
 * Quem pode ver o quê fica dentro do serviço, que é onde mora a informação de
 * quem é comprador, vendedor ou transportadora daquela coleta.
 */
@ApiTags('Documentos')
@Controller('documentos')
export class DocumentosController {
  constructor(private readonly documentosService: DocumentosService) {}

  // ============================================================
  // PROVEDOR ATIVO — PÚBLICO
  // ============================================================

  /**
   * Declarada ANTES de `GET /:coletaId` de propósito: o Nest casa as rotas na
   * ordem em que aparecem, e na ordem inversa a palavra "provedor" cairia no
   * parâmetro. Como `coletaId` passa por `ParseIntPipe`, o sintoma seria um
   * 400 dizendo que "provedor" não é um número — um erro que não explica nada
   * a quem o vir. O mesmo cuidado está comentado em `PagamentosController`.
   */
  @Get('provedor')
  provedor() {
    return this.documentosService.descreverProvedor();
  }

  // ============================================================
  // DOCUMENTOS DE UMA COMPRA — participantes da coleta
  // ============================================================

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get(':coletaId')
  async listar(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.documentosService.listarPorColeta(coletaId, user.id);
  }

  // ============================================================
  // CONTEÚDO DE UM DOCUMENTO — participantes da coleta
  // ============================================================

  /**
   * O XML da NF-e ou o JSON do manifesto, como dado JSON e não como download.
   *
   * O prefixo `item/` existe para esta rota não colidir com `GET /:coletaId`:
   * sem ele, as duas seriam "uma rota com um número", e a primeira declarada
   * engoliria a outra.
   *
   * A resposta é um objeto com `conteudo` dentro, e não o arquivo cru com
   * `Content-Type` de XML, por uma razão de honestidade: servir um XML direto
   * convida o navegador a tratá-lo como documento fiscal. Aqui ele vem
   * embrulhado junto com `simulado` e `aviso`, e é a tela que decide como
   * oferecer o arquivo — dizendo, ao lado, que ele não vale.
   */
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('item/:documentoId')
  async conteudo(
    @Param('documentoId', ParseIntPipe) documentoId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.documentosService.obterConteudo(documentoId, user.id);
  }

  /**
   * O impresso, em PDF.
   *
   * Esta rota SIM devolve `application/pdf` direto, ao contrário da de cima,
   * que embrulha o XML em JSON. A diferença é proposital: o XML embrulhado
   * evita que o navegador trate um documento simulado como documento fiscal;
   * o PDF já carrega a tarja de "SEM VALOR FISCAL" impressa na própria
   * primeira página, então ele se explica sozinho ao ser aberto.
   *
   * Declarada depois de `item/:documentoId` porque é mais específica; o Nest
   * casa na ordem, e as duas não colidem.
   */
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('item/:documentoId/pdf')
  async pdf(
    @Param('documentoId', ParseIntPipe) documentoId: number,
    @Req() req: Request,
    @Res() res: Response,
  ) {
    const user = req.user as any;
    const { arquivo, nomeArquivo } = await this.documentosService.obterPdf(
      documentoId,
      user.id,
    );

    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Length', String(arquivo.length));
    res.setHeader('Content-Disposition', `attachment; filename="${nomeArquivo}"`);
    // Gerado a cada pedido e nao guardado: cachear aqui criaria uma copia que
    // ninguem sabe que existe, justamente o que a decisao evitou.
    res.setHeader('Cache-Control', 'no-store');
    res.end(arquivo);
  }

  // ============================================================
  // REEMISSÃO — só comprador ou vendedor
  // ============================================================

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post(':coletaId/reemitir')
  async reemitir(
    @Param('coletaId', ParseIntPipe) coletaId: number,
    @Req() req: Request,
  ) {
    const user = req.user as any;
    return this.documentosService.reemitir(coletaId, user.id);
  }
}
