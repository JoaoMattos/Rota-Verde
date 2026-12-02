import { UnauthorizedException } from '@nestjs/common';
import { JwtOpcionalGuard } from './jwt-opcional.guard';

/**
 * O token na leitura do card é aceito, nunca exigido: o que faltaria para o
 * `JwtAuthGuard` virar 401 aqui vira "visitante".
 */
describe('JwtOpcionalGuard', () => {
  const guard = new JwtOpcionalGuard();

  it('com token válido, o usuário segue para a rota', () => {
    const usuario = { id: 7, roles: ['comprador'] };
    expect(guard.handleRequest(null, usuario)).toBe(usuario);
  });

  it('sem token, segue como visitante em vez de 401', () => {
    expect(guard.handleRequest(null, false)).toBeNull();
  });

  it('token de conta desativada ou vencido também vira visitante', () => {
    expect(
      guard.handleRequest(new UnauthorizedException('Usuário não encontrado ou inativo'), false),
    ).toBeNull();
  });
});
