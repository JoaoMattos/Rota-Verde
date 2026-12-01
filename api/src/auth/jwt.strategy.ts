import { Injectable, UnauthorizedException } from '@nestjs/common';
import { PassportStrategy } from '@nestjs/passport';
import { ExtractJwt, Strategy } from 'passport-jwt';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service';
import { MetricasService } from '../metricas/metricas.service';
import { lerSegredoDoJwt } from './segredo-jwt';

export interface JwtPayload {
  sub: number;
  email: string;
}

@Injectable()
export class JwtStrategy extends PassportStrategy(Strategy) {
  constructor(
    configService: ConfigService,
    private readonly prisma: PrismaService,
    private readonly metricas: MetricasService,
  ) {
    super({
      jwtFromRequest: ExtractJwt.fromAuthHeaderAsBearerToken(),
      ignoreExpiration: false,
      // Sem valor padrão (RNF10): a conferência do token usa o mesmo segredo
      // que a assinatura, lido no mesmo lugar. Ver `segredo-jwt.ts`.
      secretOrKey: lerSegredoDoJwt(configService),
    });
  }

  async validate(payload: JwtPayload) {
    const user = await this.prisma.usuario.findUnique({
      where: { id: payload.sub },
    });

    if (!user || !user.ativo) {
      throw new UnauthorizedException('Usuário não encontrado ou inativo');
    }

    // Alimenta o contador "usuários online" do painel de administração. É
    // memória, não banco: gravar `ultimo_acesso` a cada requisição autenticada
    // custaria um UPDATE por chamada, e a API é consultada a cada 10 segundos
    // por todo usuário logado.
    this.metricas.registrarAtividade(user.id);

    return user;
  }
}
