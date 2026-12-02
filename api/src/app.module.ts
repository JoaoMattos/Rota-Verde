import { Module } from '@nestjs/common';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { ConfigModule } from '@nestjs/config';
import { PrismaModule } from './prisma/prisma.module';
import { GeocodingModule } from './geocoding/geocoding.module';
import { AuthModule } from './auth/auth.module';
import { UsersModule } from './users/users.module';
import { ColetasModule } from './coletas/coletas.module';
import { CacheDaListaModule } from './coletas/cache-da-lista.module';
import { NotificacoesModule } from './notificacoes/notificacoes.module';
import { MensagensModule } from './mensagens/mensagens.module';
import { MateriaisModule } from './materiais/materiais.module';
import { ComprasModule } from './compras/compras.module';
import { TransporteModule } from './transporte/transporte.module';
import { PagamentosModule } from './pagamentos/pagamentos.module';
import { FreteModule } from './frete/frete.module';
import { DocumentosModule } from './documentos/documentos.module';
import { PreferenciasModule } from './preferencias/preferencias.module';
import { AuditoriaModule } from './auditoria/auditoria.module';
import { MetricasModule } from './metricas/metricas.module';
import { AdminModule } from './admin/admin.module';
import { PedidosModule } from './pedidos/pedidos.module';
import { LogsNavegadorModule } from './logs-navegador/logs-navegador.module';
import { RotaModule } from './rota/rota.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    PrismaModule,
    // Trilha de auditoria e medidas da API: ambos @Global, e vêm ANTES de
    // AuthModule porque o login registra na trilha e a JwtStrategy alimenta
    // as medidas.
    AuditoriaModule,
    MetricasModule,
    // Global: o middleware de requisições alimenta os pedidos (ver o módulo).
    PedidosModule,
    // Global: o cache de GET /coletas, que o middleware de escritas apaga
    // (ver cache-da-lista.ts).
    CacheDaListaModule,
    GeocodingModule,
    AuthModule,
    UsersModule,
    ColetasModule,
    NotificacoesModule,
    MensagensModule,
    MateriaisModule,
    ComprasModule,
    TransporteModule,
    // O pagamento é o portão do fluxo: sem este módulo registrado não há rota de
    // cobrança, e a entrega nunca sairia da custódia.
    PagamentosModule,
    // O frete precisa estar no grafo porque a criação da coleta chama o serviço
    // direto para congelar a sugestão, além de expor a rota de consulta.
    FreteModule,
    // Sem este registro as quatro rotas de /documentos simplesmente não
    // existem na API, e a emissão continua sendo só intenção: o PagamentosModule
    // até importa o DocumentosModule, mas nada da árvore do Nest chegaria a
    // expor a consulta ao comprador.
    DocumentosModule,
    // Sem este registro as duas rotas de /preferencias não existem na API, e
    // a tela de Configurações não teria onde gravar nem de onde ler. O `tsc`
    // e o `nest build` passam sem ele — é exatamente o acidente que este
    // arquivo já teve com o módulo de documentos.
    PreferenciasModule,
    // Sem este registro as rotas de /admin não existem na API e o painel de
    // administração não tem de onde ler. O `tsc` passa do mesmo jeito.
    AdminModule,
    // POST /logs/navegador: o front relata os erros que acontecem no
    // navegador. Mesmo risco: só este arquivo o importa.
    LogsNavegadorModule,
    // GET /rota/minha: "A Minha Rota" (RF32). Mesmo risco dos de cima: só
    // este arquivo o importa, e sem ele a rota não existe.
    RotaModule,
  ],
  // O AppController veio do scaffold do Nest e nunca foi registrado, o que
  // deixava a API sem nenhuma rota que revelasse versão ou estado.
  controllers: [AppController],
  providers: [AppService],
})
export class AppModule {}
