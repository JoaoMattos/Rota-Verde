import {
  BadRequestException,
  ExecutionContext,
  UnauthorizedException,
  ValidationPipe,
} from '@nestjs/common';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { Test } from '@nestjs/testing';
// Sem `esModuleInterop` no tsconfig, o `import request from` vira `undefined`.
import request = require('supertest');
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { JwtAuthGuard } from './jwt-auth.guard';
import { AuditoriaService } from '../auditoria/auditoria.service';
import { confiarNoProxyDaRender } from '../comum/proxy-confiavel';
import {
  JANELA_TENTATIVAS_MS,
  JanelaDeslizante,
  LimiteDeTentativasService,
  MAXIMO_FALHAS_NA_TROCA_DE_SENHA,
  MAXIMO_FALHAS_POR_EMAIL,
  MAXIMO_FALHAS_POR_EMAIL_E_IP,
  MAXIMO_REQUISICOES_POR_IP,
  emMinutos,
} from './limite-de-tentativas.service';
import {
  LimiteDaTrocaDeSenhaGuard,
  LimiteDeTentativasGuard,
} from './limite-de-tentativas.guard';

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

/**
 * A troca de senha do usuário logado confere a senha atual. Sem teto, quem
 * tem só o token de alguém testaria senhas até achar a atual — e trocaria a
 * senha, expulsando o dono. Cinco erradas por usuário em 15 minutos.
 */
describe('LimiteDeTentativasService — a troca de senha, por usuário', () => {
  const T0 = 1_800_000_000_000;
  let limites: LimiteDeTentativasService;

  beforeEach(() => {
    limites = new LimiteDeTentativasService();
  });

  const errar = (vezes: number, usuarioId = 7, agora = T0) => {
    for (let i = 0; i < vezes; i++) limites.registrarFalhaNaTrocaDeSenha(usuarioId, agora);
  };

  it('quatro senhas atuais erradas ainda não bloqueiam; a quinta, sim', () => {
    errar(MAXIMO_FALHAS_NA_TROCA_DE_SENHA - 1);
    expect(limites.bloqueioDaTrocaDeSenha(7, T0)).toBeNull();

    errar(1);
    const b = limites.bloqueioDaTrocaDeSenha(7, T0);
    expect(b?.motivo).toBe('usuario');
    expect(b?.esperaMs).toBe(JANELA_TENTATIVAS_MS);
    expect(b?.mensagem).toBe(
      'Muitas tentativas de trocar a senha sem acertar a senha atual. ' +
        'Por segurança, a troca ficou bloqueada: tente de novo em 15 minutos.',
    );
  });

  it('o bloqueio acaba quando a falha mais antiga sai da janela', () => {
    errar(MAXIMO_FALHAS_NA_TROCA_DE_SENHA);
    const quase = T0 + JANELA_TENTATIVAS_MS - 60_000;
    expect(limites.bloqueioDaTrocaDeSenha(7, quase)?.mensagem).toContain(
      'tente de novo em 1 minuto.',
    );
    expect(limites.bloqueioDaTrocaDeSenha(7, T0 + JANELA_TENTATIVAS_MS)).toBeNull();
  });

  it('outro usuário não é afetado', () => {
    errar(MAXIMO_FALHAS_NA_TROCA_DE_SENHA);
    expect(limites.bloqueioDaTrocaDeSenha(8, T0)).toBeNull();
  });

  it('trocar a senha com sucesso zera o contador', () => {
    errar(MAXIMO_FALHAS_NA_TROCA_DE_SENHA - 1);
    limites.limparFalhasNaTrocaDeSenha(7);
    errar(MAXIMO_FALHAS_NA_TROCA_DE_SENHA - 1);
    expect(limites.bloqueioDaTrocaDeSenha(7, T0)).toBeNull();
  });

  it('conta à parte do login: errar a troca não barra a entrada, nem o contrário', () => {
    errar(MAXIMO_FALHAS_NA_TROCA_DE_SENHA);
    expect(limites.bloqueioPorFalhas('login', 'tiago@exemplo.com', '177.1.2.3', T0)).toBeNull();

    for (let i = 0; i < MAXIMO_FALHAS_POR_EMAIL_E_IP; i++) {
      limites.registrarFalha('login', 'tiago@exemplo.com', '177.1.2.3', T0);
    }
    expect(limites.bloqueioDaTrocaDeSenha(8, T0)).toBeNull();
  });
});

/**
 * As rotas de verdade, por HTTP. A aplicação de teste liga o MESMO
 * `trust proxy` de `main.ts` (`confiarNoProxyDaRender`): o supertest fala
 * direto com ela, no papel do proxy da Render, e o `X-Forwarded-For` que cada
 * teste manda é o que a Render mandaria — o último endereço da lista é o do
 * visitante.
 */
describe('Rotas de /auth com o limite de tentativas (HTTP)', () => {
  let app: NestExpressApplication;
  let auth: {
    login: jest.Mock;
    register: jest.Mock;
    forgotPassword: jest.Mock;
    verifyCode: jest.Mock;
    resetPassword: jest.Mock;
    alterarSenha: jest.Mock;
  };
  let auditoria: { registrar: jest.Mock };

  const SENHA_CERTA = 'Certa@123';
  const SENHA_NOVA = 'OutraSenha@456';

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
      // As mesmas recusas do serviço de verdade (ver `alterar-senha.spec.ts`).
      alterarSenha: jest.fn(async (_id: number, dto: any) => {
        if (dto.senhaAtual !== SENHA_CERTA) throw new UnauthorizedException('Senha atual incorreta');
        if (dto.novaSenha === SENHA_CERTA) {
          throw new BadRequestException('A nova senha deve ser diferente da senha atual');
        }
        return { message: 'Senha alterada com sucesso' };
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
        LimiteDaTrocaDeSenhaGuard,
      ],
    })
      // O token de verdade é assunto do JwtStrategy; aqui o usuário logado é
      // o do cabeçalho `X-Usuario`, e sem ele a rota recusa como o guard real.
      .overrideGuard(JwtAuthGuard)
      .useValue({
        canActivate: (contexto: ExecutionContext) => {
          const req = contexto.switchToHttp().getRequest();
          const id = Number(req.headers['x-usuario']);
          if (!id) throw new UnauthorizedException();
          req.user = { id };
          return true;
        },
      })
      .compile();

    app = mod.createNestApplication<NestExpressApplication>({ logger: false });
    confiarNoProxyDaRender(app);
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

  // -----------------------------------------------------------------
  // O IP é o que o proxy viu, não o que o cliente escreve
  // -----------------------------------------------------------------

  it('IP inventado no X-Forwarded-For não abre uma conexão nova a cada tentativa', async () => {
    // O cliente escreve um endereço diferente por tentativa; o proxy da
    // Render acrescenta o de verdade no fim. Antes, o primeiro da lista era
    // lido como o IP, e cada tentativa ganhava um contador zerado.
    for (let i = 0; i < 5; i++) {
      expect((await entrar('Errada@1', `10.0.0.${i}, 177.1.2.3`)).status).toBe(401);
    }

    const r = await entrar(SENHA_CERTA, '10.9.9.9, 177.1.2.3');
    expect(r.status).toBe(429);
    expect(r.body.message).toContain('sem acertar a senha');
    expect(auth.login).toHaveBeenCalledTimes(5);
    // E a trilha grava o IP que o proxy viu, não o inventado.
    expect(auth.login).toHaveBeenLastCalledWith(expect.anything(), {
      ip: '177.1.2.3',
      userAgent: 'Chrome',
    });
  });

  it('o teto por IP também não se contorna inventando endereço', async () => {
    const esquecer = (i: number) =>
      request(app.getHttpServer())
        .post('/auth/forgot-password')
        .set('X-Forwarded-For', `10.1.${Math.floor(i / 250)}.${i % 250}, 177.5.5.5`)
        .send({ email: 'qualquer@exemplo.com' });

    for (let i = 0; i < MAXIMO_REQUISICOES_POR_IP; i++) {
      expect((await esquecer(i)).status).toBe(201);
    }
    expect((await esquecer(999)).status).toBe(429);
  });

  // -----------------------------------------------------------------
  // PATCH /auth/senha — senha atual errada, por usuário
  // -----------------------------------------------------------------

  const trocar = (
    senhaAtual: string,
    { usuario = 7, ip = '177.1.2.3', novaSenha = SENHA_NOVA } = {},
  ) =>
    request(app.getHttpServer())
      .patch('/auth/senha')
      .set('X-Forwarded-For', ip)
      .set('X-Usuario', String(usuario))
      .send({ senhaAtual, novaSenha });

  it('troca de senha: cinco senhas atuais erradas voltam 401; a sexta, 429 com o tempo de espera', async () => {
    for (let i = 0; i < MAXIMO_FALHAS_NA_TROCA_DE_SENHA; i++) {
      expect((await trocar('Errada@1')).status).toBe(401);
    }

    const r = await trocar(SENHA_CERTA);

    expect(r.status).toBe(429);
    expect(r.body.message).toBe(
      'Muitas tentativas de trocar a senha sem acertar a senha atual. ' +
        'Por segurança, a troca ficou bloqueada: tente de novo em 15 minutos.',
    );
    expect(r.body.tenteDeNovoEmSegundos).toBeGreaterThan(890);
    expect(Number(r.headers['retry-after'])).toBe(r.body.tenteDeNovoEmSegundos);
    // Barrada antes do serviço: nem a senha certa chega a ser conferida.
    expect(auth.alterarSenha).toHaveBeenCalledTimes(MAXIMO_FALHAS_NA_TROCA_DE_SENHA);
  });

  it('troca de senha: o contador é do usuário, de qualquer conexão', async () => {
    for (let i = 0; i < MAXIMO_FALHAS_NA_TROCA_DE_SENHA; i++) {
      await trocar('Errada@1', { ip: `200.0.0.${i}` });
    }
    // Outra conexão, mesmo usuário (o mesmo token): continua barrado.
    expect((await trocar(SENHA_CERTA, { ip: '201.1.1.1' })).status).toBe(429);
    // Outro usuário, mesma conexão: segue com as suas próprias tentativas.
    expect((await trocar(SENHA_CERTA, { usuario: 8, ip: '200.0.0.0' })).status).toBe(200);
  });

  it('troca de senha: trocar com sucesso zera a contagem', async () => {
    for (let i = 0; i < MAXIMO_FALHAS_NA_TROCA_DE_SENHA - 1; i++) await trocar('Errada@1');
    expect((await trocar(SENHA_CERTA)).status).toBe(200);
    for (let i = 0; i < MAXIMO_FALHAS_NA_TROCA_DE_SENHA - 1; i++) {
      expect((await trocar('Errada@1')).status).toBe(401);
    }
    expect((await trocar(SENHA_CERTA)).status).toBe(200);
  });

  it('troca de senha: só a senha atual errada conta, e não a nova igual à atual', async () => {
    for (let i = 0; i < MAXIMO_FALHAS_NA_TROCA_DE_SENHA + 2; i++) {
      expect((await trocar(SENHA_CERTA, { novaSenha: SENHA_CERTA })).status).toBe(400);
    }
    expect((await trocar(SENHA_CERTA)).status).toBe(200);
  });

  it('troca de senha: sem login continua 401, e não conta nada', async () => {
    const semLogin = () =>
      request(app.getHttpServer())
        .patch('/auth/senha')
        .set('X-Forwarded-For', '177.1.2.3')
        .send({ senhaAtual: 'Errada@1', novaSenha: SENHA_NOVA });

    for (let i = 0; i < MAXIMO_FALHAS_NA_TROCA_DE_SENHA + 1; i++) {
      expect((await semLogin()).status).toBe(401);
    }
    expect(auth.alterarSenha).not.toHaveBeenCalled();
  });
});
