import {
  ValidationPipe,
  UnauthorizedException,
  BadRequestException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { AuthService } from './auth.service';
import { AlterarSenhaDto } from './dto/alterar-senha.dto';
import { RegisterDto } from './dto/register.dto';
import { TAMANHO_MINIMO_SENHA } from './dto/regra-senha';

/**
 * A troca de senha do usuário logado (issue #31, seção Conta).
 *
 * O bcrypt aqui é o DE VERDADE, e não um dublê. A rota inteira existe por
 * causa de duas comparações de hash — a senha atual confere? a nova é igual à
 * atual? — e um dublê de bcrypt provaria apenas que o serviço chamou uma
 * função, não que a comparação separa o certo do errado. O custo é alguns
 * segundos de teste; o que se compra é a garantia de que a senha nova
 * realmente autentica depois.
 *
 * Por isso o `saltRounds` do serviço (10) é o mesmo do cadastro: hash mais
 * barato na troca deixaria a senha trocada mais fácil de quebrar que a
 * original.
 */
describe('AuthService.alterarSenha', () => {
  const SENHA_ATUAL = 'Senha@123';
  const SENHA_NOVA = 'OutraSenha@456';

  let usuario: any;
  let prisma: any;
  let service: AuthService;

  beforeEach(async () => {
    usuario = {
      id: 7,
      email: 'pessoa@exemplo.com',
      senhaHash: await bcrypt.hash(SENHA_ATUAL, 10),
      ativo: true,
    };

    prisma = {
      usuario: {
        findUnique: jest.fn(async ({ where }: any) => {
          if (where.id !== undefined && where.id !== usuario.id) return null;
          if (where.email !== undefined && where.email !== usuario.email) {
            return null;
          }
          return usuario;
        }),
        update: jest.fn(async ({ data }: any) => {
          Object.assign(usuario, data);
          return usuario;
        }),
      },
    };

    service = new AuthService(
      prisma,
      { sign: () => 'token' } as unknown as JwtService,
      { geocodificar: jest.fn(async () => null) } as any,
      { registrar: jest.fn() } as any,
    );
  });

  const trocar = (senhaAtual: string, novaSenha: string) =>
    service.alterarSenha(usuario.id, { senhaAtual, novaSenha });

  // -----------------------------------------------------------------
  // A conferência da senha atual — o motivo de a rota existir assim
  // -----------------------------------------------------------------

  it('recusa quando a senha atual está errada', async () => {
    // Sem esta conferência, um token roubado trocaria a senha da vítima e a
    // EXPULSARIA da própria conta: sem saber a senha nova, ela não entra
    // mais; o atacante, sim.
    await expect(trocar('SenhaErrada@1', SENHA_NOVA)).rejects.toBeInstanceOf(
      UnauthorizedException,
    );

    expect(prisma.usuario.update).not.toHaveBeenCalled();
  });

  it('a senha antiga continua valendo depois de uma tentativa recusada', async () => {
    await expect(trocar('SenhaErrada@1', SENHA_NOVA)).rejects.toThrow();

    const login = await service.login({
      email: usuario.email,
      password: SENHA_ATUAL,
    });
    expect(login.access_token).toBeTruthy();
  });

  it('recusa a senha atual errada ANTES de comparar com a nova', async () => {
    // A ordem importa: se "nova igual à atual" viesse primeiro, a rota
    // responderia de formas diferentes conforme a senha enviada e viraria um
    // oráculo que confirma a senha da conta para quem só tem o token.
    //
    // Aqui a nova é IGUAL à atual e a atual informada está errada. A resposta
    // tem de ser a da senha atual incorreta, não a de "senha repetida".
    await expect(trocar('SenhaErrada@1', SENHA_ATUAL)).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });

  // -----------------------------------------------------------------
  // Nova senha igual à atual
  // -----------------------------------------------------------------

  it('recusa quando a nova senha é igual à atual', async () => {
    // Responder "senha alterada com sucesso" sem nada ter mudado faria o
    // usuário acreditar que tirou de circulação uma senha que ele acha que
    // vazou.
    await expect(trocar(SENHA_ATUAL, SENHA_ATUAL)).rejects.toBeInstanceOf(
      BadRequestException,
    );

    expect(prisma.usuario.update).not.toHaveBeenCalled();
  });

  // -----------------------------------------------------------------
  // O caminho feliz
  // -----------------------------------------------------------------

  it('troca a senha e a NOVA realmente autentica depois', async () => {
    const resposta = await trocar(SENHA_ATUAL, SENHA_NOVA);

    expect(resposta).toEqual({ message: 'Senha alterada com sucesso' });

    const login = await service.login({
      email: usuario.email,
      password: SENHA_NOVA,
    });
    expect(login.access_token).toBeTruthy();
  });

  it('a senha ANTIGA deixa de autenticar', async () => {
    await trocar(SENHA_ATUAL, SENHA_NOVA);

    await expect(
      service.login({ email: usuario.email, password: SENHA_ATUAL }),
    ).rejects.toBeInstanceOf(UnauthorizedException);
  });

  it('grava um hash, nunca a senha em texto claro', async () => {
    await trocar(SENHA_ATUAL, SENHA_NOVA);

    const { data } = prisma.usuario.update.mock.calls[0][0];
    expect(Object.keys(data)).toEqual(['senhaHash']);
    expect(data.senhaHash).not.toBe(SENHA_NOVA);
    expect(data.senhaHash.startsWith('$2')).toBe(true);
  });

  it('a resposta não devolve hash, token nem dado de sessão', async () => {
    const resposta = await trocar(SENHA_ATUAL, SENHA_NOVA);

    expect(Object.keys(resposta)).toEqual(['message']);
    expect(JSON.stringify(resposta)).not.toContain(SENHA_NOVA);
    expect(JSON.stringify(resposta)).not.toContain('$2');
  });

  // -----------------------------------------------------------------
  // Conta inativa
  // -----------------------------------------------------------------

  it('recusa conta inativa mesmo com a senha atual correta', async () => {
    usuario.ativo = false;

    await expect(trocar(SENHA_ATUAL, SENHA_NOVA)).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });

  // -----------------------------------------------------------------
  // Nenhuma das duas senhas aparece em mensagem de erro
  // -----------------------------------------------------------------

  it('nenhuma exceção carrega o texto de uma senha', async () => {
    // Mensagem de erro interpolada com o valor recebido acaba no log do
    // servidor no dia em que alguém envolver isto num `catch` genérico.
    const tentativas: [string, string][] = [
      ['SenhaErrada@1', SENHA_NOVA],
      [SENHA_ATUAL, SENHA_ATUAL],
    ];

    for (const [atual, nova] of tentativas) {
      const erro = await trocar(atual, nova).catch((e) => e);
      const texto = `${erro.message} ${JSON.stringify(erro.getResponse?.() ?? '')}`;

      expect(texto).not.toContain(SENHA_ATUAL);
      expect(texto).not.toContain(SENHA_NOVA);
      expect(texto).not.toContain('SenhaErrada@1');
    }
  });
});

/**
 * A regra da nova senha é a MESMA do cadastro, e é o DTO que a aplica.
 *
 * Estes testes passam pelo ValidationPipe montado com as opções do
 * `main.ts` — inclusive `whitelist: true` —, e não chamam `validate` direto.
 * A razão é o que `whitelist` faz: campo sem decorator some EM SILÊNCIO, e um
 * `novaSenha` descartado chegaria ao serviço como `undefined`. Só o pipe de
 * verdade prova que isso não acontece.
 */
describe('AlterarSenhaDto — a nova senha segue a regra do cadastro', () => {
  const pipe = new ValidationPipe({
    whitelist: true,
    transform: true,
    transformOptions: { enableImplicitConversion: true },
  });

  const validar = (corpo: any) =>
    pipe.transform(corpo, { type: 'body', metatype: AlterarSenhaDto });

  const corpo = (novaSenha: string) => ({
    senhaAtual: 'Senha@123',
    novaSenha,
  });

  it('aceita uma senha que cumpre as quatro exigências', async () => {
    await expect(validar(corpo('OutraSenha@456'))).resolves.toEqual({
      senhaAtual: 'Senha@123',
      novaSenha: 'OutraSenha@456',
    });
  });

  it('recusa senha curta demais', async () => {
    // Um caractere abaixo do mínimo, e com todos os outros requisitos
    // cumpridos: o que falha é só o tamanho.
    const curta = 'Ab@1234'; // 7 caracteres
    expect(curta.length).toBe(TAMANHO_MINIMO_SENHA - 1);

    await expect(validar(corpo(curta))).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('recusa senha sem maiúscula, sem número e sem caractere especial', async () => {
    for (const fraca of ['senha@1234', 'SENHASENHA@', 'SenhaSenha1']) {
      await expect(validar(corpo(fraca))).rejects.toBeInstanceOf(
        BadRequestException,
      );
    }
  });

  it('recusa corpo sem `novaSenha` em vez de deixá-la chegar indefinida', async () => {
    await expect(validar({ senhaAtual: 'Senha@123' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('recusa corpo sem `senhaAtual`', async () => {
    await expect(
      validar({ novaSenha: 'OutraSenha@456' }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('descarta campo a mais no corpo (whitelist), inclusive `usuarioId`', async () => {
    // Aceitar um `usuarioId` no corpo faria da rota um jeito de trocar a
    // senha de terceiros. Quem manda o id é o token, e o `whitelist` garante
    // que o corpo não consegue nem chegar ao serviço com ele.
    const limpo = await validar({
      ...corpo('OutraSenha@456'),
      usuarioId: 999,
      senhaHash: 'algo',
    });

    expect(limpo).toEqual({
      senhaAtual: 'Senha@123',
      novaSenha: 'OutraSenha@456',
    });
  });

  it('a mesma regra continua valendo no cadastro', async () => {
    // Prova que a extração para `regra-senha.ts` não afrouxou o cadastro:
    // o RegisterDto recusa exatamente a mesma senha curta.
    const base = {
      nomeCompleto: 'Fulana',
      email: 'fulana@exemplo.com',
      endereco: 'Rua Um',
      cep: '30000-000',
      numero: '10',
      userType: 'Pessoa Fisica',
    };

    await expect(
      pipe.transform(
        { ...base, password: 'Ab@1234' },
        { type: 'body', metatype: RegisterDto },
      ),
    ).rejects.toBeInstanceOf(BadRequestException);

    await expect(
      pipe.transform(
        { ...base, password: 'Senha@123' },
        { type: 'body', metatype: RegisterDto },
      ),
    ).resolves.toMatchObject({ password: 'Senha@123' });
  });
});
