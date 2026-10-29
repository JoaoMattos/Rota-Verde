import {
  Body,
  Controller,
  Get,
  Param,
  ParseIntPipe,
  Patch,
  Post,
  Query,
  Req,
  Res,
  UseGuards,
} from '@nestjs/common';
import type { Request, Response } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { Roles, RolesGuard } from '../auth/roles';
import {
  AuditoriaService,
  origemDaRequisicao,
} from '../auditoria/auditoria.service';
import { AdminAuditoriaService } from './admin-auditoria.service';
import { AdminFinanceiroService } from './admin-financeiro.service';
import { AdminSaudeService } from './admin-saude.service';
import { AdminTorreService } from './admin-torre.service';
import { AdminAnunciosService } from './admin-anuncios.service';
import { AdminPedidosService } from './admin-pedidos.service';
import { AdminContasService } from './admin-contas.service';
import { AdminLogsService } from './admin-logs.service';
import { AdminEventosService, PROCESSOS, Processo } from './admin-eventos.service';
import { AdminAjustesService } from './admin-ajustes.service';
import { AdminBloqueiosService } from './admin-bloqueios.service';
import {
  ConsultarAuditoriaDto,
  ConsultarPeriodoDto,
} from './dto/consultar-admin.dto';
import {
  AlterarPapeisContaDto,
  AlterarSituacaoContaDto,
  ConsultarBloqueiosDto,
  ConsultarContasDto,
  ConsultarEventosDto,
  ConsultarLogsApiDto,
  ConsultarLogsNavegadorDto,
  ConsultarAnunciosDto,
  ConsultarPedidosDto,
} from './dto/gestao-admin.dto';
import { PERIODO_PADRAO } from './periodo';

type UsuarioDaRequisicao = { id: number; nomeCompleto: string };
const quem = (req: Request) => req.user as UsuarioDaRequisicao;

/**
 * O painel de administração.
 *
 * `@Roles('admin')` está na CLASSE, e o guard junto, pelo mesmo motivo do
 * PreferenciasController: aqui não existe rota que possa ser aberta a quem não
 * é administrador, e a decisão fica tomada de antemão para a próxima rota que
 * alguém acrescentar. `admin.controller.spec.ts` confere que é assim — um
 * `@Roles` mais frouxo num método soltaria o painel inteiro sem quebrar nada.
 *
 * O papel `admin` NÃO se obtém pelo cadastro nem pelo `PATCH /users/me`
 * (`roles` é removido de lá). Concede-se por `npm run admin:criar`.
 *
 * ESCRITAS: as de Contas (suspender/reativar e editar papéis, inclusive o
 * de administrador, com motivo) e o pedido de sincronização dos pedidos.
 * Cada uma deixa antes/depois na trilha com o nome de quem fez. Exportar e
 * baixar documento fiscal também ficam registrados: é dado de terceiros
 * saindo do sistema.
 *
 * ORDEM DAS ROTAS: `pedidos/exportar` vem antes de `pedidos/:id` (e o mesmo
 * nas outras), senão o Nest casaria "exportar" com `:id` e o ParseIntPipe
 * responderia 400.
 */
@Controller('admin')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
export class AdminController {
  constructor(
    private readonly torre: AdminTorreService,
    private readonly auditoriaConsulta: AdminAuditoriaService,
    private readonly saude: AdminSaudeService,
    private readonly financeiro: AdminFinanceiroService,
    private readonly anuncios: AdminAnunciosService,
    private readonly pedidos: AdminPedidosService,
    private readonly contas: AdminContasService,
    private readonly logs: AdminLogsService,
    private readonly eventos: AdminEventosService,
    private readonly ajustes: AdminAjustesService,
    private readonly bloqueios: AdminBloqueiosService,
    private readonly trilha: AuditoriaService,
  ) {}

  /** Confirma ao front que o token ainda vale como administrador. */
  @Get('acesso')
  acesso(@Req() req: Request) {
    const user = quem(req);
    return { admin: true, usuario: { id: user.id, nome: user.nomeCompleto } };
  }

  @Get('torre')
  verTorre() {
    return this.torre.visao();
  }

  // ------------------------------------------------------------------
  // Pedidos: cada compra, numerada, com status e todos os dados
  // ------------------------------------------------------------------

  @Get('pedidos/exportar')
  async exportarPedidos(
    @Query() filtros: ConsultarPedidosDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const { csv, linhas, truncado } = await this.pedidos.exportar(filtros);
    await this.registrarExportacao(req, 'pedido', { filtros, linhas, truncado });
    return this.enviarCsv(res, 'pedidos', csv);
  }

  @Post('pedidos/sincronizar')
  async sincronizarPedidos(@Req() req: Request) {
    const resultado = await this.pedidos.sincronizarAgora();
    await this.trilha.registrar({
      usuarioId: quem(req).id,
      acao: 'atualizar',
      entidade: 'pedido',
      dadosDepois: { sincronizacao: resultado, origem: 'painel de administração' },
      ...origemDaRequisicao(req),
    });
    return resultado;
  }

  /** O PDF (DANFE ou MTR impresso) de um documento do pedido. */
  @Get('pedidos/:id/documentos/:documentoId/pdf')
  async pdfDoDocumento(
    @Param('id', ParseIntPipe) id: number,
    @Param('documentoId', ParseIntPipe) documentoId: number,
    @Req() req: Request,
    @Res() res: Response,
  ) {
    const { arquivo, nomeArquivo } = await this.pedidos.pdfDoDocumento(id, documentoId);
    await this.registrarExportacao(req, 'documento', { pedido: id, documento: documentoId, formato: 'pdf' });
    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Length', String(arquivo.length));
    res.setHeader('Content-Disposition', `attachment; filename="${nomeArquivo}"`);
    res.setHeader('Cache-Control', 'no-store');
    res.end(arquivo);
  }

  /** O XML da NF-e ou o JSON do MTR, embrulhado com o aviso de simulação. */
  @Get('pedidos/:id/documentos/:documentoId')
  async conteudoDoDocumento(
    @Param('id', ParseIntPipe) id: number,
    @Param('documentoId', ParseIntPipe) documentoId: number,
    @Req() req: Request,
  ) {
    const documento = await this.pedidos.conteudoDoDocumento(id, documentoId);
    await this.registrarExportacao(req, 'documento', { pedido: id, documento: documentoId, formato: 'arquivo' });
    return documento;
  }

  @Get('pedidos/:id')
  detalharPedido(@Param('id', ParseIntPipe) id: number) {
    return this.pedidos.detalhar(id);
  }

  @Get('pedidos')
  listarPedidos(@Query() filtros: ConsultarPedidosDto) {
    return this.pedidos.listar(filtros);
  }

  // ------------------------------------------------------------------
  // Anúncios (coletas), com ou sem compra
  // ------------------------------------------------------------------

  @Get('anuncios/exportar')
  async exportarAnuncios(
    @Query() filtros: ConsultarAnunciosDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const { csv, linhas, truncado } = await this.anuncios.exportar(filtros);
    await this.registrarExportacao(req, 'coleta', { filtros, linhas, truncado });
    return this.enviarCsv(res, 'anuncios', csv);
  }

  @Get('anuncios/:id')
  detalharAnuncio(@Param('id', ParseIntPipe) id: number) {
    return this.anuncios.detalhar(id);
  }

  @Get('anuncios')
  listarAnuncios(@Query() filtros: ConsultarAnunciosDto) {
    return this.anuncios.listar(filtros);
  }

  // ------------------------------------------------------------------
  // Contas
  // ------------------------------------------------------------------

  @Get('contas/:id')
  detalharConta(@Param('id', ParseIntPipe) id: number) {
    return this.contas.detalhar(id);
  }

  @Get('contas')
  listarContas(@Query() filtros: ConsultarContasDto) {
    return this.contas.listar(filtros);
  }

  /**
   * Quem foi bloqueado por muita gente (`?minimo=3`). Só leitura: agir sobre
   * a conta é na tela Contas.
   */
  @Get('bloqueios')
  maisBloqueados(@Query() filtros: ConsultarBloqueiosDto) {
    return this.bloqueios.maisBloqueados(filtros.minimo, filtros.limite);
  }

  @Patch('contas/:id/situacao')
  alterarSituacao(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: AlterarSituacaoContaDto,
    @Req() req: Request,
  ) {
    return this.contas.alterarSituacao(
      quem(req).id,
      id,
      dto.ativo,
      dto.motivo ?? '',
      origemDaRequisicao(req),
    );
  }

  @Patch('contas/:id/papeis')
  alterarPapeis(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: AlterarPapeisContaDto,
    @Req() req: Request,
  ) {
    return this.contas.alterarPapeis(
      quem(req).id,
      id,
      dto.papeis,
      dto.motivo,
      origemDaRequisicao(req),
    );
  }

  // ------------------------------------------------------------------
  // Logs: chamadas à API e processos
  // ------------------------------------------------------------------

  @Get('logs/api/resumo')
  resumoLogsApi() {
    return this.logs.resumo();
  }

  @Get('logs/api/exportar')
  async exportarLogsApi(
    @Query() filtros: ConsultarLogsApiDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const { csv, linhas, truncado } = await this.logs.exportar(filtros);
    await this.registrarExportacao(req, 'log_requisicao', { filtros, linhas, truncado });
    return this.enviarCsv(res, 'logs-api', csv);
  }

  @Get('logs/api')
  listarLogsApi(@Query() filtros: ConsultarLogsApiDto) {
    return this.logs.listar(filtros);
  }

  @Get('logs/navegador/exportar')
  async exportarLogsNavegador(
    @Query() filtros: ConsultarLogsNavegadorDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const { csv, linhas, truncado } = await this.logs.exportarNavegador(filtros);
    await this.registrarExportacao(req, 'log_navegador', { filtros, linhas, truncado });
    return this.enviarCsv(res, 'logs-navegador', csv);
  }

  @Get('logs/navegador')
  listarLogsNavegador(@Query() filtros: ConsultarLogsNavegadorDto) {
    return this.logs.listarNavegador(filtros);
  }

  @Get('logs/processos')
  listarProcessos(@Query() f: ConsultarEventosDto) {
    const processos = (f.processos ?? '')
      .split(',')
      .map((p) => p.trim())
      .filter((p): p is Processo => (PROCESSOS as readonly string[]).includes(p));
    return this.eventos.listar({
      processos,
      coletaId: f.coletaId,
      usuarioId: f.usuarioId,
      desde: f.desde ? new Date(f.desde) : undefined,
      ate: f.ate ? new Date(f.ate) : undefined,
      limite: f.limite,
    });
  }

  // ------------------------------------------------------------------
  // Auditoria, saúde, dinheiro, ajustes
  // ------------------------------------------------------------------

  @Get('auditoria/resumo')
  resumoAuditoria() {
    return this.auditoriaConsulta.resumo();
  }

  @Get('auditoria/exportar')
  async exportarAuditoria(
    @Query() filtros: ConsultarAuditoriaDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const { csv, linhas, truncado } =
      await this.auditoriaConsulta.exportar(filtros);
    await this.registrarExportacao(req, 'log_auditoria', { filtros, linhas, truncado });
    return this.enviarCsv(res, 'auditoria', csv);
  }

  @Get('auditoria')
  listarAuditoria(@Query() filtros: ConsultarAuditoriaDto) {
    return this.auditoriaConsulta.listar(filtros);
  }

  @Get('saude')
  verSaude() {
    return this.saude.verificar();
  }

  @Get('financeiro')
  verFinanceiro(@Query() consulta: ConsultarPeriodoDto) {
    return this.financeiro.resumo(consulta.periodo ?? PERIODO_PADRAO);
  }

  @Get('ajustes')
  verAjustes() {
    return this.ajustes.ler();
  }

  // ------------------------------------------------------------------

  /** Registrar DEPOIS de gerar: só vira "exportou" o que de fato saiu. */
  private registrarExportacao(req: Request, entidade: string, dados: object) {
    return this.trilha.registrar({
      usuarioId: quem(req).id,
      acao: 'exportar',
      entidade,
      dadosDepois: dados,
      ...origemDaRequisicao(req),
    });
  }

  private enviarCsv(res: Response, nome: string, csv: string) {
    const dia = new Date().toISOString().slice(0, 10);
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', `attachment; filename="${nome}-${dia}.csv"`);
    return csv;
  }
}
