import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { PassportModule } from '@nestjs/passport';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { JwtStrategy } from './jwt.strategy';
import { UsersModule } from '../users/users.module';
import { lerSegredoDoJwt } from './segredo-jwt';
import { LimiteDeTentativasService } from './limite-de-tentativas.service';
import {
  LimiteDaTrocaDeSenhaGuard,
  LimiteDeTentativasGuard,
} from './limite-de-tentativas.guard';

/**
 * As opções do `JwtModule`. Sem valor padrão para o segredo (RNF10): sem
 * JWT_SECRET esta função lança, e a API não sobe. Ver `segredo-jwt.ts`.
 */
export const opcoesDoJwt = (configService: Pick<ConfigService, 'get'>) => ({
  secret: lerSegredoDoJwt(configService),
  signOptions: { expiresIn: '7d' as const },
});

@Module({
  imports: [
    UsersModule,
    PassportModule.register({ defaultStrategy: 'jwt' }),
    JwtModule.registerAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: opcoesDoJwt,
    }),
  ],
  controllers: [AuthController],
  // O limite de tentativas é um só para o processo inteiro (RNF12): os
  // contadores vivem na memória deste provider.
  providers: [
    AuthService,
    JwtStrategy,
    LimiteDeTentativasService,
    LimiteDeTentativasGuard,
    LimiteDaTrocaDeSenhaGuard,
  ],
  exports: [AuthService, JwtModule],
})
export class AuthModule {}
