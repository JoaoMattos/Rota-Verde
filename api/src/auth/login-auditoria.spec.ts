import { UnauthorizedException } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { AuthService } from './auth.service';

/**
 * Todo login vai para a trilha de auditoria — e a trilha diz a verdade sobre
 * o motivo da falha enquanto o cliente continua ouvindo a mesma mensagem
 * genérica nos três casos (senão a rota viraria um detector de e-mails
 * cadastrados).
 */
describe('AuthService.login — trilha de auditoria', () => {
  const ORIGEM = { ip: '177.1.2.3', userAgent: 'Chrome' };
  let auditoria: { registrar: jest.Mock };
  let usuario: any;
  let service: AuthService;

  beforeAll(async () => {
    usuario = {
      id: 12,
      email: 'tiago.barros@exemplo.com',
      ativo: true,
      senhaHash: await bcrypt.hash('Certa@123', 4),
    };
  });

  const montar = (achado: any) => {
    auditoria = { registrar: jest.fn(async () => undefined) };
    service = new AuthService(
      { usuario: { findUnique: jest.fn(async () => achado) } } as any,
      { sign: () => 'token' } as any,
      { geocodificar: jest.fn() } as any,
      auditoria as any,
    );
  };

  it('login certo registra sucesso com o autor, o IP e o navegador', async () => {
    montar({ ...usuario });
    const r = await service.login(
      { email: usuario.email, password: 'Certa@123' },
      ORIGEM,
    );

    expect(r.access_token).toBe('token');
    expect(auditoria.registrar).toHaveBeenCalledWith({
      usuarioId: 12,
      acao: 'login',
      entidade: 'usuario',
      entidadeId: 12,
      dadosDepois: { resultado: 'sucesso' },
      ip: '177.1.2.3',
      userAgent: 'Chrome',
    });
  });

  it('senha errada registra falha na conta, sem autor e sem a senha', async () => {
    montar({ ...usuario });
    await expect(
      service.login({ email: usuario.email, password: 'Errada@123' }, ORIGEM),
    ).rejects.toBeInstanceOf(UnauthorizedException);

    const chamada = auditoria.registrar.mock.calls[0][0];
    expect(chamada.usuarioId).toBeUndefined();
    expect(chamada.entidadeId).toBe(12);
    expect(chamada.dadosDepois).toEqual({
      resultado: 'falha',
      motivo: 'senha',
      email: 't***@exemplo.com',
    });
    expect(JSON.stringify(chamada)).not.toContain('Errada@123');
  });

  it('e-mail que não existe registra falha sem id de conta, com o e-mail mascarado', async () => {
    montar(null);
    await expect(
      service.login({ email: 'ninguem@exemplo.com', password: 'x' }, ORIGEM),
    ).rejects.toBeInstanceOf(UnauthorizedException);

    const chamada = auditoria.registrar.mock.calls[0][0];
    expect(chamada.entidadeId).toBeNull();
    expect(chamada.dadosDepois.motivo).toBe('email_desconhecido');
    expect(chamada.dadosDepois.email).toBe('n***@exemplo.com');
  });

  it('conta inativa registra o motivo verdadeiro', async () => {
    montar({ ...usuario, ativo: false });
    await expect(
      service.login({ email: usuario.email, password: 'Certa@123' }, ORIGEM),
    ).rejects.toThrow();

    expect(auditoria.registrar.mock.calls[0][0].dadosDepois.motivo).toBe(
      'conta_inativa',
    );
  });

  it('o cliente recebe a MESMA mensagem nos três casos de falha', async () => {
    const mensagens: string[] = [];
    for (const [achado, senha] of [
      [{ ...usuario }, 'Errada@123'],
      [null, 'x'],
      [{ ...usuario, ativo: false }, 'Certa@123'],
    ] as const) {
      montar(achado);
      try {
        await service.login({ email: usuario.email, password: senha }, ORIGEM);
      } catch (e: any) {
        mensagens.push(e.message);
      }
    }
    expect(new Set(mensagens).size).toBe(1);
    expect(mensagens[0]).toBe('Credenciais inválidas');
  });

  it('sem origem informada (chamada interna) o login continua funcionando', async () => {
    montar({ ...usuario });
    await expect(
      service.login({ email: usuario.email, password: 'Certa@123' }),
    ).resolves.toBeDefined();
  });
});
