import {
  SetMetadata,
  Injectable,
  CanActivate,
  ExecutionContext,
  ForbiddenException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';

export const ROLES_KEY = 'roles';

/**
 * Exige que o usuário autenticado tenha ao menos um dos papéis informados.
 *
 * Deve ser usado junto de `JwtAuthGuard`, que é quem popula `request.user`:
 *
 * ```ts
 * @UseGuards(JwtAuthGuard, RolesGuard)
 * @Roles('transportadora')
 * ```
 */
export const Roles = (...roles: string[]) => SetMetadata(ROLES_KEY, roles);

/**
 * Lê os papéis de um usuário.
 *
 * O campo `roles` é uma coluna Json gravada com `JSON.stringify`, então pode
 * voltar do banco tanto como texto quanto já desserializada em array,
 * dependendo do driver. Aceita as duas formas e devolve sempre um array.
 */
export function extrairRoles(roles: unknown): string[] {
  if (Array.isArray(roles)) {
    return roles.filter((r): r is string => typeof r === 'string');
  }

  if (typeof roles === 'string') {
    try {
      const parsed = JSON.parse(roles);
      return Array.isArray(parsed)
        ? parsed.filter((r): r is string => typeof r === 'string')
        : [];
    } catch {
      // Valor legado gravado como texto simples, sem serialização
      return roles.trim() ? [roles.trim()] : [];
    }
  }

  return [];
}

/**
 * Verifica se o usuário possui ao menos um dos papéis exigidos pela rota.
 *
 * Rotas sem o decorator `@Roles` passam sem verificação, o que preserva o
 * comportamento dos endpoints que ainda não declararam exigência de papel.
 */
@Injectable()
export class RolesGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}

  canActivate(context: ExecutionContext): boolean {
    const exigidos = this.reflector.getAllAndOverride<string[]>(ROLES_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);

    if (!exigidos || exigidos.length === 0) {
      return true;
    }

    const request = context.switchToHttp().getRequest();
    const doUsuario = extrairRoles(request.user?.roles);

    if (!exigidos.some((r) => doUsuario.includes(r))) {
      throw new ForbiddenException(
        `Esta operação exige um dos seguintes perfis: ${exigidos.join(', ')}`,
      );
    }

    return true;
  }
}
