import { aplicarPapelAdmin } from './papel-admin';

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
