import { Module } from '@nestjs/common';
import { AdminController } from './admin.controller';
import { AdminAuditoriaService } from './admin-auditoria.service';
import { AdminFinanceiroService } from './admin-financeiro.service';
import { AdminSaudeService } from './admin-saude.service';
import { AdminTorreService } from './admin-torre.service';
import { AdminEventosService } from './admin-eventos.service';
import { AdminAnunciosService } from './admin-anuncios.service';
import { AdminPedidosService } from './admin-pedidos.service';
import { AdminContasService } from './admin-contas.service';
import { AdminLogsService } from './admin-logs.service';
import { AdminAjustesService } from './admin-ajustes.service';
import { AdminBloqueiosService } from './admin-bloqueios.service';

/**
 * O painel de administração.
 *
 * SEM array `imports`: Prisma, Auditoria, Métricas e Pedidos são módulos
 * `@Global`. Um
 * módulo que não importa ninguém não fecha ciclo com ninguém — e este lê de
 * quase tudo (coletas, pagamentos, documentos), o que é exatamente o tipo de
 * módulo que viraria nó de ciclo se importasse os dos outros. Por isso ele
 * lê as TABELAS, e não chama os serviços de negócio.
 *
 * Precisa estar registrado em app.module.ts. Sem isso as rotas de /admin
 * simplesmente não existem, e nada quebra na compilação (o mesmo acidente que
 * app.module.spec.ts já pegou com documentos e preferências).
 */
@Module({
  controllers: [AdminController],
  providers: [
    AdminTorreService,
    AdminAuditoriaService,
    AdminSaudeService,
    AdminFinanceiroService,
    AdminEventosService,
    AdminAnunciosService,
    AdminPedidosService,
    AdminContasService,
    AdminLogsService,
    AdminAjustesService,
    AdminBloqueiosService,
  ],
})
export class AdminModule {}
