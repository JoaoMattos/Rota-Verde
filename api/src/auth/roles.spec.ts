import { Reflector } from '@nestjs/core';
import { ForbiddenException } from '@nestjs/common';
import { RolesGuard, extrairRoles } from './roles';

const contexto = (user: any) =>
  ({
    switchToHttp: () => ({ getRequest: () => ({ user }) }),
    getHandler: () => ({}),
    getClass: () => ({}),
  }) as any;

const guardExigindo = (exigidos: string[] | undefined) => {
  const reflector = {
    getAllAndOverride: () => exigidos,
  } as unknown as Reflector;
  return new RolesGuard(reflector);
};

describe('extrairRoles', () => {
  it('lê o formato gravado pelo cadastro, que é texto JSON', () => {
    expect(extrairRoles('["gerador","empresa"]')).toEqual(['gerador', 'empresa']);
  });

  it('lê quando o driver já devolve array', () => {
    expect(extrairRoles(['transportadora'])).toEqual(['transportadora']);
  });

  it('trata texto simples legado como papel único', () => {
    expect(extrairRoles('gerador')).toEqual(['gerador']);
  });

  it('devolve vazio para nulo, indefinido ou formato inesperado', () => {
    expect(extrairRoles(null)).toEqual([]);
    expect(extrairRoles(undefined)).toEqual([]);
    expect(extrairRoles(42)).toEqual([]);
    expect(extrairRoles('{"a":1}')).toEqual([]);
  });

  it('descarta entradas que não são texto', () => {
    expect(extrairRoles(['gerador', 7, null])).toEqual(['gerador']);
  });
});

describe('RolesGuard', () => {
  it('libera rota que não declara papel exigido', () => {
    expect(guardExigindo(undefined).canActivate(contexto({ roles: null }))).toBe(true);
  });

  it('libera rota com lista de papéis vazia', () => {
    expect(guardExigindo([]).canActivate(contexto({ roles: null }))).toBe(true);
  });

  it('permite quando o usuário tem o papel exigido', () => {
    const ctx = contexto({ roles: '["transportadora"]' });
    expect(guardExigindo(['transportadora']).canActivate(ctx)).toBe(true);
  });

  it('permite quando o usuário tem ao menos um dos papéis aceitos', () => {
    const ctx = contexto({ roles: '["comprador"]' });
    expect(guardExigindo(['transportadora', 'comprador']).canActivate(ctx)).toBe(true);
  });

  it('barra quando o usuário não tem o papel exigido', () => {
    const ctx = contexto({ roles: '["gerador"]' });
    expect(() => guardExigindo(['transportadora']).canActivate(ctx)).toThrow(
      ForbiddenException,
    );
  });

  it('barra usuário sem papel nenhum', () => {
    const ctx = contexto({ roles: null });
    expect(() => guardExigindo(['transportadora']).canActivate(ctx)).toThrow(
      ForbiddenException,
    );
  });

  it('barra requisição sem usuário autenticado', () => {
    const ctx = contexto(undefined);
    expect(() => guardExigindo(['transportadora']).canActivate(ctx)).toThrow(
      ForbiddenException,
    );
  });
});
