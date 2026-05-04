import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { PrismaModule } from './prisma/prisma.module';
import { AuthModule } from './auth/auth.module';
import { UsersModule } from './users/users.module';
import { ColetasModule } from './coletas/coletas.module';
import { NotificacoesModule } from './notificacoes/notificacoes.module';
import { MensagensModule } from './mensagens/mensagens.module';
import { MateriaisModule } from './materiais/materiais.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    PrismaModule,
    AuthModule,
    UsersModule,
    ColetasModule,
    NotificacoesModule,
    MensagensModule,
    MateriaisModule,
  ],
})
export class AppModule {}
