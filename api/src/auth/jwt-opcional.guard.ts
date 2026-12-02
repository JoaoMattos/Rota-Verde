import { Injectable } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';

/**
 * O login que a rota ACEITA mas não EXIGE.
 *
 * Para rota pública que mostra um pouco mais a quem participa — a leitura do
 * card (`GET /coletas/:id`) mostra a prova de recebimento só ao comprador, ao
 * vendedor, à transportadora e à administração. Com token válido, `req.user`
 * é o usuário, como no `JwtAuthGuard`; sem token, com token vencido ou de
 * conta desativada, a rota segue como visitante (`req.user` nulo) em vez de
 * responder 401 — quem vê o mapa sem login continua vendo o card.
 *
 * A conferência do token é a mesma da `JwtStrategy`: mesmo segredo, mesma
 * leitura da conta no banco. Só a falta dele deixa de ser erro.
 */
@Injectable()
export class JwtOpcionalGuard extends AuthGuard('jwt') {
  handleRequest<TUser = unknown>(_erro: unknown, usuario: TUser): TUser {
    // `false` (sem token) e `undefined` viram `null`: visitante.
    return usuario || null;
  }
}
