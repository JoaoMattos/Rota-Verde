import { ForbiddenException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { AdminController } from './admin.controller';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { ROLES_KEY, RolesGuard } from '../auth/roles';

/**
 * O painel de administração só pode ser aberto por administrador.
 *
 * Estes testes não exercitam a lógica das telas; exercitam a PORTA. O erro
 * que importa aqui é o silencioso: uma rota nova sem o papel exigido, ou um
 * `@Roles` mais frouxo num método, e o painel inteiro passa a responder a
 * qualquer usuário logado — sem erro de compilação nem de teste de negócio.
 */
describe('AdminController — controle de acesso', () => {
  const reflector = new Reflector();
  const guard = new RolesGuard(reflector);

  const rotas = Object.getOwnPropertyNames(AdminController.prototype).filter(
    (nome) =>
      nome !== 'constructor' &&
      Reflect.getMetadata('path', (AdminController.prototype as any)[nome]) !==
        undefined,
  );

  const contexto = (metodo: string, user: any) =>
    ({
      switchToHttp: () => ({ getRequest: () => ({ user }) }),
      getHandler: () => (AdminController.prototype as any)[metodo],
      getClass: () => AdminController,
    }) as any;

  it('encontra as rotas do painel (se zerar, o teste abaixo não prova nada)', () => {
    expect(rotas.length).toBeGreaterThanOrEqual(6);
  });

  it('o controller inteiro exige login e papel, na classe', () => {
    const guards: unknown[] = Reflect.getMetadata(
      '__guards__',
      AdminController,
    );
    expect(guards).toEqual(expect.arrayContaining([JwtAuthGuard, RolesGuard]));
    expect(reflector.get(ROLES_KEY, AdminController)).toEqual(['admin']);
  });

  it.each(rotas)('%s: o papel exigido é exatamente `admin`', (nome) => {
    const exigidos = reflector.getAllAndOverride<string[]>(ROLES_KEY, [
      (AdminController.prototype as any)[nome],
      AdminController,
    ]);
    expect(exigidos).toEqual(['admin']);
  });

  it.each(rotas)('%s: recusa usuário comum, mesmo logado', (nome) => {
    const comum = { id: 1, roles: JSON.stringify(['gerador', 'empresa']) };
    expect(() => guard.canActivate(contexto(nome, comum))).toThrow(
      ForbiddenException,
    );
  });

  it.each(rotas)(
    '%s: recusa quem tem papel parecido, como `administrador`',
    (nome) => {
      const parecido = {
        id: 2,
        roles: JSON.stringify(['administrador', 'adm']),
      };
      expect(() => guard.canActivate(contexto(nome, parecido))).toThrow(
        ForbiddenException,
      );
    },
  );

  it.each(rotas)(
    '%s: libera o administrador nos dois formatos de roles',
    (nome) => {
      expect(
        guard.canActivate(contexto(nome, { id: 3, roles: '["admin"]' })),
      ).toBe(true);
      expect(
        guard.canActivate(
          contexto(nome, { id: 3, roles: ['gerador', 'admin'] }),
        ),
      ).toBe(true);
    },
  );
});
