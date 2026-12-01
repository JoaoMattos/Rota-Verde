import { AVISO_SEM_JWT_SECRET, lerSegredoDoJwt } from './segredo-jwt';
import { opcoesDoJwt } from './auth.module';
import { JwtStrategy } from './jwt.strategy';

/**
 * RNF10: o segredo que assina os tokens não tem valor padrão. Antes, sem a
 * variável, a API assinava com um texto escrito no código — público, porque
 * o repositório é público —, e qualquer um forjava o token de qualquer conta.
 */
describe('JWT_SECRET sem valor padrão (RNF10)', () => {
  const config = (valor: unknown) => ({ get: jest.fn(() => valor) }) as any;

  it.each([
    ['ausente', undefined],
    ['vazio', ''],
    ['só espaços', '   '],
  ])('recusa subir com o segredo %s, dizendo o que fazer', (_n, valor) => {
    expect(() => lerSegredoDoJwt(config(valor))).toThrow(AVISO_SEM_JWT_SECRET);
    expect(AVISO_SEM_JWT_SECRET).toMatch(/JWT_SECRET não está definido/);
  });

  it('usa o segredo do ambiente quando ele existe', () => {
    expect(lerSegredoDoJwt(config('um-segredo-longo'))).toBe('um-segredo-longo');
  });

  it('o módulo que assina os tokens não monta sem o segredo', () => {
    expect(() => opcoesDoJwt(config(undefined))).toThrow(AVISO_SEM_JWT_SECRET);
    expect(opcoesDoJwt(config('abc'))).toEqual({
      secret: 'abc',
      signOptions: { expiresIn: '7d' },
    });
  });

  it('a estratégia que confere os tokens também não monta sem o segredo', () => {
    expect(() => new JwtStrategy(config(undefined), {} as any, {} as any)).toThrow(
      AVISO_SEM_JWT_SECRET,
    );
    expect(() => new JwtStrategy(config('abc'), {} as any, {} as any)).not.toThrow();
  });

  it('o segredo antigo, escrito no código, não é mais lido de lugar nenhum', () => {
    const lidos: string[] = [];
    const espiao = {
      get: (chave: string, padrao?: unknown) => {
        lidos.push(`${chave}:${String(padrao)}`);
        return undefined;
      },
    } as any;
    expect(() => opcoesDoJwt(espiao)).toThrow();
    expect(() => new JwtStrategy(espiao, {} as any, {} as any)).toThrow();
    // Lido sem segundo argumento: nenhum valor padrão.
    expect(lidos).toEqual(['JWT_SECRET:undefined', 'JWT_SECRET:undefined']);
  });
});
