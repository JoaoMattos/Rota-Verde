import { aplicarPapelAdmin } from './papel-admin';
import { PERFIS_OPERACAO, ROLES_POR_PERFIL } from '../auth/dto/register.dto';

describe('o cadastro não tem caminho para o papel admin', () => {
  // Achado de segurança nº 1: o papel que abre o painel de administração não
  // pode vir de autoatendimento. Se um dia alguém acrescentar `admin` aos
  // papéis de um perfil de cadastro, este teste é o que avisa — antes de
  // qualquer pessoa conseguir se promover pelo formulário.
  it('nenhum perfil de operação concede admin', () => {
    for (const perfil of PERFIS_OPERACAO) {
      expect(ROLES_POR_PERFIL[perfil]).not.toContain('admin');
    }
  });

  it('e `admin` não é, ele próprio, um perfil de operação aceito', () => {
    expect(PERFIS_OPERACAO as readonly string[]).not.toContain('admin');
  });
});

describe('aplicarPapelAdmin', () => {
  it('concede preservando os outros papéis e a ordem', () => {
    const m = aplicarPapelAdmin('["gerador","empresa"]', 'conceder');
    expect(m.antes).toEqual(['gerador', 'empresa']);
    expect(m.depois).toEqual(['gerador', 'empresa', 'admin']);
    expect(m.mudou).toBe(true);
  });

  it('conceder a quem já é admin não muda nada', () => {
    const m = aplicarPapelAdmin(['gerador', 'admin'], 'conceder');
    expect(m.mudou).toBe(false);
    expect(m.depois).toEqual(['gerador', 'admin']);
  });

  it('revoga só o admin', () => {
    const m = aplicarPapelAdmin('["admin","gerador"]', 'revogar');
    expect(m.depois).toEqual(['gerador']);
    expect(m.mudou).toBe(true);
  });

  it('revogar de quem não era admin não muda nada', () => {
    expect(aplicarPapelAdmin('["gerador"]', 'revogar').mudou).toBe(false);
  });

  it('lê os dois formatos em que roles está gravado', () => {
    expect(aplicarPapelAdmin('["comprador"]', 'conceder').depois).toContain(
      'admin',
    );
    expect(aplicarPapelAdmin(['comprador'], 'conceder').depois).toContain(
      'admin',
    );
  });

  it('papéis ausentes ou ilegíveis viram só admin, sem lançar', () => {
    expect(aplicarPapelAdmin(null, 'conceder').depois).toEqual(['admin']);
    expect(aplicarPapelAdmin('{"x":1}', 'conceder').depois).toEqual(['admin']);
  });
});
