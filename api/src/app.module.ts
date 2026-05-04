import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { PrismaModule } from './prisma/prisma.module.js';
import { AuthModule } from './auth/auth.module.js';
import { UsersModule } from './users/users.module.js';
import { ColetasModule } from './coletas/coletas.module.js';
import { NotificacoesModule } from './notificacoes/notificacoes.module.js';
import { MensagensModule } from './mensagens/mensagens.module.js';
import { MateriaisModule } from './materiais/materiais.module.js';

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
