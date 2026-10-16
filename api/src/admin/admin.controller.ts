import { Controller, Get, Query, Req, Res, UseGuards } from '@nestjs/common';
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
import {
  ConsultarAuditoriaDto,
  ConsultarPeriodoDto,
} from './dto/consultar-admin.dto';
import { PERIODO_PADRAO } from './periodo';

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
 * Tudo aqui é leitura. A única escrita é a trilha: exportar a auditoria é uma
 * ação sobre dado de terceiros e fica registrada com o nome de quem exportou.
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
    private readonly trilha: AuditoriaService,
  ) {}

  /** Confirma ao front que o token ainda vale como administrador. */
  @Get('acesso')
  acesso(@Req() req: Request) {
    const user = req.user as any;
    return { admin: true, usuario: { id: user.id, nome: user.nomeCompleto } };
  }

  @Get('torre')
  verTorre() {
    return this.torre.visao();
  }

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
    const user = req.user as any;
    const { csv, linhas, truncado } =
      await this.auditoriaConsulta.exportar(filtros);

    // Registrar DEPOIS de gerar: só vira "exportou" o que de fato saiu.
    await this.trilha.registrar({
      usuarioId: user.id,
      acao: 'exportar',
      entidade: 'log_auditoria',
      dadosDepois: { filtros, linhas, truncado },
      ...origemDaRequisicao(req),
    });

    const dia = new Date().toISOString().slice(0, 10);
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader(
      'Content-Disposition',
      `attachment; filename="auditoria-${dia}.csv"`,
    );
    return csv;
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
}
