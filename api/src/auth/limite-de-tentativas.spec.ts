import {
  BadRequestException,
  INestApplication,
  UnauthorizedException,
  ValidationPipe,
} from '@nestjs/common';
import { Test } from '@nestjs/testing';
// Sem `esModuleInterop` no tsconfig, o `import request from` vira `undefined`.
import request = require('supertest');
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { AuditoriaService } from '../auditoria/auditoria.service';
import {
  JANELA_TENTATIVAS_MS,
  JanelaDeslizante,
  LimiteDeTentativasService,
  MAXIMO_FALHAS_POR_EMAIL,
  MAXIMO_FALHAS_POR_EMAIL_E_IP,
  MAXIMO_REQUISICOES_POR_IP,
  emMinutos,
} from './limite-de-tentativas.service';
import { LimiteDeTentativasGuard } from './limite-de-tentativas.guard';

/**
 * RNF12: as rotas de acesso não respondem a tentativas sem fim. Cinco senhas
 * erradas para o mesmo e-mail, da mesma conexão, em 15 minutos, e a sexta
 * volta 429 dizendo quando tentar de novo.
 */
describe('LimiteDeTentativasService — os contadores', () => {
  const IP = '177.1.2.3';
  const EMAIL = 'tiago@exemplo.com';
  const T0 = 1_800_000_000_000;
  let limites: LimiteDeTentativasService;

  beforeEach(() => {
    limites = new LimiteDeTentativasService();
  });

  const errar = (vezes: number, email = EMAIL, ip = IP, agora = T0) => {
    for (let i = 0; i < vezes; i++) limites.registrarFalha('login', email, ip, agora);
  };

  it('quatro senhas erradas ainda não bloqueiam; a quinta, sim', () => {
    errar(MAXIMO_FALHAS_POR_EMAIL_E_IP - 1);
    expect(limites.bloqueioPorFalhas('login', EMAIL, IP, T0)).toBeNull();

    errar(1);
    const b = limites.bloqueioPorFalhas('login', EMAIL, IP, T0);
    expect(b?.motivo).toBe('email_e_ip');
    expect(b?.esperaMs).toBe(JANELA_TENTATIVAS_MS);
    expect(b?.mensagem).toBe(
      'Muitas tentativas de entrar com este e-mail sem acertar a senha. ' +
        'Por segurança, o acesso ficou bloqueado: tente de novo em 15 minutos.',
    );
  });

  it('o bloqueio acaba quando a falha mais antiga sai da janela', () => {
    errar(MAXIMO_FALHAS_POR_EMAIL_E_IP);
    const quase = T0 + JANELA_TENTATIVAS_MS - 60_000;
    expect(limites.bloqueioPorFalhas('login', EMAIL, IP, quase)?.mensagem).toContain(
      'tente de novo em 1 minuto.',
    );
    expect(limites.bloqueioPorFalhas('login', EMAIL, IP, T0 + JANELA_TENTATIVAS_MS)).toBeNull();
  });

  it('o e-mail é o mesmo com maiúsculas e espaços', () => {
    errar(MAXIMO_FALHAS_POR_EMAIL_E_IP, '  Tiago@Exemplo.COM ');
    expect(limites.bloqueioPorFalhas('login', EMAIL, IP, T0)).not.toBeNull();
  });

  it('outro e-mail na mesma conexão não é afetado', () => {
    errar(MAXIMO_FALHAS_POR_EMAIL_E_IP);
    expect(limites.bloqueioPorFalhas('login', 'outra@exemplo.com', IP, T0)).toBeNull();
  });

  it('acertar zera o contador deste e-mail nesta conexão', () => {
    errar(MAXIMO_FALHAS_POR_EMAIL_E_IP - 1);
    limites.limparFalhas('login', EMAIL, IP);
    errar(MAXIMO_FALHAS_POR_EMAIL_E_IP - 1);
    expect(limites.bloqueioPorFalhas('login', EMAIL, IP, T0)).toBeNull();
  });

  it('IP inventado a cada tentativa não escapa: o e-mail tem teto próprio', () => {
    for (let i = 0; i < MAXIMO_FALHAS_POR_EMAIL; i++) {
      limites.registrarFalha('login', EMAIL, `10.0.0.${i}`, T0);
    }
    const b = limites.bloqueioPorFalhas('login', EMAIL, '10.9.9.9', T0);
    expect(b?.motivo).toBe('email');
    // E acertar a senha de outro lugar não devolve as tentativas ao ataque.
    limites.limparFalhas('login', EMAIL, '10.9.9.9');
    expect(limites.bloqueioPorFalhas('login', EMAIL, '10.9.9.9', T0)).not.toBeNull();
  });

  it('código errado conta à parte do login, com a sua própria mensagem', () => {
    for (let i = 0; i < MAXIMO_FALHAS_POR_EMAIL_E_IP; i++) {
      limites.registrarFalha('codigo', EMAIL, IP, T0);
    }
    expect(limites.bloqueioPorFalhas('login', EMAIL, IP, T0)).toBeNull();
    expect(limites.bloqueioPorFalhas('codigo', EMAIL, IP, T0)?.mensagem).toContain(
      'código errado',
    );
  });

  it('sem e-mail no corpo não há o que contar', () => {
    limites.registrarFalha('login', undefined, IP, T0);
    expect(limites.bloqueioPorFalhas('login', undefined, IP, T0)).toBeNull();
    expect(limites.bloqueioPorFalhas('login', 42, IP, T0)).toBeNull();
  });

  it('o teto por IP conta toda requisição, e a barrada não conta', () => {
    for (let i = 0; i < MAXIMO_REQUISICOES_POR_IP; i++) {
      expect(limites.consumirIp(IP, T0 + i)).toBeNull();
    }
    const b = limites.consumirIp(IP, T0 + 200);
    expect(b?.motivo).toBe('ip');
    expect(b?.mensagem).toContain('a partir desta conexão');
    // Insistir não estende o bloqueio: a primeira marca sai da janela e cabe
    // uma requisição de novo.
    for (let i = 0; i < 50; i++) limites.consumirIp(IP, T0 + 300 + i);
    expect(limites.consumirIp(IP, T0 + JANELA_TENTATIVAS_MS)).toBeNull();
    expect(limites.consumirIp('177.9.9.9', T0)).toBeNull();
  });

  it('formata a espera em minutos, sem "0 minutos"', () => {
    expect(emMinutos(1)).toBe('1 minuto');
    expect(emMinutos(60_000)).toBe('1 minuto');
    expect(emMinutos(60_001)).toBe('2 minutos');
    expect(emMinutos(JANELA_TENTATIVAS_MS)).toBe('15 minutos');
  });

  it('a memória tem teto: chave inventada não enche o processo', () => {
    const janela = new JanelaDeslizante(5, JANELA_TENTATIVAS_MS, 100);
    for (let i = 0; i < 1000; i++) janela.registrar(`chave-${i}`, T0);
    expect(janela.tamanho).toBeLessThanOrEqual(100);
    // A última gravada (a do ataque em curso) é a que fica.
    expect(janela.espera('chave-999', T0)).toBe(0);
    for (let i = 0; i < 4; i++) janela.registrar('chave-999', T0);
    expect(janela.espera('chave-999', T0)).toBeGreaterThan(0);
  });
});

describe('Rotas de /auth com o limite de tentativas (HTTP)', () => {
  let app: INestApplication;
  let auth: {
    login: jest.Mock;
    register: jest.Mock;
    forgotPassword: jest.Mock;
    verifyCode: jest.Mock;
    resetPassword: jest.Mock;
  };
  let auditoria: { registrar: jest.Mock };

  const SENHA_CERTA = 'Certa@123';

  beforeEach(async () => {
    auth = {
      login: jest.fn(async (dto: any) => {
        if (dto.password !== SENHA_CERTA) throw new UnauthorizedException('Credenciais inválidas');
        return { access_token: 'token', user: { id: 1 } };
      }),
      register: jest.fn(async () => ({ access_token: 'token' })),
      forgotPassword: jest.fn(async () => ({ message: 'Se o email existir, um código será enviado' })),
      verifyCode: jest.fn(async (_e: string, code: string) => {
        if (code !== '123456') throw new BadRequestException('Código inválido ou expirado');
        return { valid: true };
      }),
      resetPassword: jest.fn(async (_e: string, code: string) => {
        if (code !== '123456') throw new BadRequestException('Código inválido ou expirado');
        return { message: 'Senha redefinida com sucesso' };
      }),
    };
    auditoria = { registrar: jest.fn(async () => undefined) };

    const mod = await Test.createTestingModule({
      controllers: [AuthController],
      providers: [
        { provide: AuthService, useValue: auth },
        { provide: AuditoriaService, useValue: auditoria },
        LimiteDeTentativasService,
        LimiteDeTentativasGuard,
      ],
    }).compile();

    app = mod.createNestApplication({ logger: false });
    // O mesmo pipe de main.ts: o login passa pelo LoginDto como em produção.
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        transform: true,
        transformOptions: { enableImplicitConversion: true },
      }),
    );
    await app.init();
  });

  afterEach(async () => {
    await app.close();
  });

  const entrar = (password: string, ip = '177.1.2.3', email = 'tiago@exemplo.com') =>
    request(app.getHttpServer())
      .post('/auth/login')
      .set('X-Forwarded-For', ip)
      .set('User-Agent', 'Chrome')
      .send({ email, password });

  it('cinco senhas erradas voltam 401; a sexta tentativa, 429 com o tempo de espera', async () => {
    for (let i = 0; i < 5; i++) {
      expect((await entrar('Errada@1')).status).toBe(401);
    }

    const r = await entrar(SENHA_CERTA);

    expect(r.status).toBe(429);
    expect(r.body.message).toBe(
      'Muitas tentativas de entrar com este e-mail sem acertar a senha. ' +
        'Por segurança, o acesso ficou bloqueado: tente de novo em 15 minutos.',
    );
    expect(r.body.tenteDeNovoEmSegundos).toBeGreaterThan(890);
    expect(Number(r.headers['retry-after'])).toBe(r.body.tenteDeNovoEmSegundos);
    // Barrada antes do serviço: nem a senha certa chega a ser conferida.
    expect(auth.login).toHaveBeenCalledTimes(5);
  });

  it('a trilha de auditoria continua recebendo o login com IP e navegador', async () => {
    await entrar('Errada@1');

    expect(auth.login).toHaveBeenCalledWith(
      { email: 'tiago@exemplo.com', password: 'Errada@1' },
      { ip: '177.1.2.3', userAgent: 'Chrome' },
    );
  });

  it('a tentativa barrada também vai para a trilha, com o motivo e o e-mail mascarado', async () => {
    for (let i = 0; i < 5; i++) await entrar('Errada@1');
    await entrar('Errada@1');

    expect(auditoria.registrar).toHaveBeenCalledTimes(1);
    expect(auditoria.registrar).toHaveBeenCalledWith({
      acao: 'login',
      entidade: 'usuario',
      entidadeId: null,
      dadosDepois: {
        resultado: 'falha',
        motivo: 'limite_de_tentativas',
        email: 't***@exemplo.com',
      },
      ip: '177.1.2.3',
      userAgent: 'Chrome',
    });
    expect(JSON.stringify(auditoria.registrar.mock.calls)).not.toContain('Errada@1');
  });

  it('acertar a senha antes do limite zera a contagem', async () => {
    for (let i = 0; i < 4; i++) await entrar('Errada@1');
    expect((await entrar(SENHA_CERTA)).status).toBe(201);
    for (let i = 0; i < 4; i++) {
      expect((await entrar('Errada@1')).status).toBe(401);
    }
  });

  it('a mesma conta, de outra conexão, segue com as suas próprias tentativas', async () => {
    for (let i = 0; i < 5; i++) await entrar('Errada@1');
    expect((await entrar(SENHA_CERTA, '200.10.20.30')).status).toBe(201);
  });

  it('código de recuperação errado cinco vezes também bloqueia', async () => {
    const verificar = (code: string) =>
      request(app.getHttpServer())
        .post('/auth/verify-code')
        .set('X-Forwarded-For', '177.1.2.3')
        .send({ email: 'tiago@exemplo.com', code });

    for (let i = 0; i < 5; i++) expect((await verificar('000000')).status).toBe(400);

    const r = await verificar('123456');
    expect(r.status).toBe(429);
    expect(r.body.message).toContain('código errado');

    // A redefinição de senha conta no mesmo contador: não é outra porta.
    const redefinir = await request(app.getHttpServer())
      .post('/auth/reset-password')
      .set('X-Forwarded-For', '177.1.2.3')
      .send({ email: 'tiago@exemplo.com', code: '123456', newPassword: 'Nova@1234' });
    expect(redefinir.status).toBe(429);
    expect(auth.resetPassword).not.toHaveBeenCalled();
  });

  it('a mesma conexão martelando as rotas de acesso esbarra no teto por IP', async () => {
    const esquecer = () =>
      request(app.getHttpServer())
        .post('/auth/forgot-password')
        .set('X-Forwarded-For', '177.5.5.5')
        .send({ email: 'qualquer@exemplo.com' });

    for (let i = 0; i < MAXIMO_REQUISICOES_POR_IP; i++) {
      expect((await esquecer()).status).toBe(201);
    }

    const r = await esquecer();
    expect(r.status).toBe(429);
    expect(r.body.message).toContain('a partir desta conexão');
    expect(r.headers['retry-after']).toBeDefined();
    // Outra conexão não é afetada.
    expect((await entrar(SENHA_CERTA, '177.6.6.6')).status).toBe(201);
  });
});
