import { BadRequestException, ValidationPipe } from '@nestjs/common';
import { PreferenciasService } from './preferencias.service';
import { AtualizarPreferenciasDto } from './dto/atualizar-preferencias.dto';
import { CATEGORIA_OBRIGATORIA } from '../notificacoes/categorias-notificacao';

/**
 * As preferências da conta (issue #31).
 *
 * Dois grupos de teste, e a separação é proposital:
 *
 *   - o DTO, passando pelo ValidationPipe montado com as MESMAS opções do
 *     `main.ts`. Validar com `validate()` direto não provaria nada sobre o
 *     `whitelist: true`, que é o que descarta campo sem decorator em
 *     silêncio;
 *   - o serviço, contra um dublê de Prisma, onde o que se prova é a
 *     mesclagem e os padrões.
 */
describe('PreferenciasService', () => {
  let guardado: any;
  let prisma: any;
  let service: PreferenciasService;

  beforeEach(() => {
    guardado = null;

    prisma = {
      usuario: {
        findUnique: jest.fn(async () => ({ id: 7, preferencias: guardado })),
        update: jest.fn(async ({ data }: any) => {
          guardado = data.preferencias;
          return { id: 7, preferencias: guardado };
        }),
      },
    };

    service = new PreferenciasService(prisma);
  });

  // -----------------------------------------------------------------
  // Padrões
  // -----------------------------------------------------------------

  it('quem nunca abriu a tela recebe tema `sistema` e tudo ligado', async () => {
    const p = await service.buscar(7);

    expect(p.aparencia.tema).toBe('sistema');
    expect(Object.values(p.notificacoes).every((v) => v === true)).toBe(true);
  });

  it('devolve o catálogo de categorias com rótulo e estado', async () => {
    const p = await service.buscar(7);

    // A tela desenha a seção a partir desta lista, e não de uma lista
    // escrita nela — é o que impede a tela de mostrar uma categoria que o
    // backend não conhece, ou de esquecer uma que ele conhece.
    expect(p.categorias.map((c) => c.chave)).toEqual(
      Object.keys(p.notificacoes),
    );

    for (const c of p.categorias) {
      expect(c.titulo).toBeTruthy();
      expect(c.descricao).toBeTruthy();
    }
  });

  it('a categoria obrigatória vem marcada como não-desligável e ligada', async () => {
    // É o que faz a tela desenhar o controle TRAVADO, com a explicação, em
    // vez de um interruptor que o usuário move e que volta sozinho.
    guardado = { notificacoes: { [CATEGORIA_OBRIGATORIA]: false } };

    const p = await service.buscar(7);
    const sistema = p.categorias.find((c) => c.chave === CATEGORIA_OBRIGATORIA);

    expect(sistema?.podeDesligar).toBe(false);
    expect(sistema?.ligada).toBe(true);
    expect(p.notificacoes[CATEGORIA_OBRIGATORIA]).toBe(true);

    // Todas as outras podem ser desligadas.
    const outras = p.categorias.filter(
      (c) => c.chave !== CATEGORIA_OBRIGATORIA,
    );
    expect(outras.every((c) => c.podeDesligar)).toBe(true);
  });

  it('tema estranho gravado por fora da rota cai no padrão', async () => {
    // PATCH /users/me aceita corpo livre e a coluna não é validada no banco.
    // Devolver o valor estranho deixaria a tela sem nenhuma opção marcada.
    guardado = { aparencia: { tema: 'neon' } };

    const p = await service.buscar(7);
    expect(p.aparencia.tema).toBe('sistema');
  });

  it('coluna com conteúdo que não é objeto vale como vazia', async () => {
    for (const lixo of ['texto', 42, [], null]) {
      guardado = lixo;
      const p = await service.buscar(7);
      expect(p.aparencia.tema).toBe('sistema');
      expect(p.notificacoes.pagamento).toBe(true);
    }
  });

  // -----------------------------------------------------------------
  // Mesclagem
  // -----------------------------------------------------------------

  it('gravar só a aparência não apaga as notificações', async () => {
    await service.atualizar(7, { notificacoes: { pagamento: false } });
    await service.atualizar(7, { aparencia: { tema: 'escuro' } });

    const p = await service.buscar(7);
    expect(p.aparencia.tema).toBe('escuro');
    expect(p.notificacoes.pagamento).toBe(false);
  });

  it('gravar uma categoria não mexe nas outras já gravadas', async () => {
    await service.atualizar(7, { notificacoes: { pagamento: false } });
    await service.atualizar(7, { notificacoes: { transporte: false } });

    const p = await service.buscar(7);
    expect(p.notificacoes.pagamento).toBe(false);
    expect(p.notificacoes.transporte).toBe(false);
    expect(p.notificacoes.negocio).toBe(true);
  });

  it('religar uma categoria funciona', async () => {
    await service.atualizar(7, { notificacoes: { pagamento: false } });
    const p = await service.atualizar(7, { notificacoes: { pagamento: true } });

    expect(p.notificacoes.pagamento).toBe(true);
  });

  it('a aparência guarda chaves que o backend não conhece (bloco opaco)', async () => {
    // É a única coisa que o FinextNow serviu de base aqui: a tela pode ganhar
    // uma preferência visual nova sem exigir deploy da API.
    await service.atualizar(7, {
      aparencia: { tema: 'escuro', densidade: 'compacta' },
    });

    const p = await service.buscar(7);
    expect(p.aparencia.densidade).toBe('compacta');
    expect(p.aparencia.tema).toBe('escuro');
  });

  it('a gravação devolve o mesmo formato da leitura', async () => {
    const gravado = await service.atualizar(7, {
      aparencia: { tema: 'claro' },
    });
    const lido = await service.buscar(7);

    expect(gravado).toEqual(lido);
  });

  it('grava um objeto, e não uma string JSON, na coluna', async () => {
    // Gravar string faria o Prisma devolver string na leitura, e a tela
    // receberia `"[object Object]"` em vez das preferências — sem erro
    // nenhum no caminho.
    await service.atualizar(7, { aparencia: { tema: 'claro' } });

    const { data } = prisma.usuario.update.mock.calls[0][0];
    expect(typeof data.preferencias).toBe('object');
  });
});

/**
 * O DTO de PATCH /preferencias, sob o ValidationPipe real.
 */
describe('AtualizarPreferenciasDto', () => {
  const pipe = new ValidationPipe({
    whitelist: true,
    transform: true,
    transformOptions: { enableImplicitConversion: true },
  });

  const validar = (corpo: any) =>
    pipe.transform(corpo, {
      type: 'body',
      metatype: AtualizarPreferenciasDto,
    });

  it('recusa tema inválido', async () => {
    await expect(
      validar({ aparencia: { tema: 'neon' } }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('aceita os três temas', async () => {
    for (const tema of ['claro', 'escuro', 'sistema']) {
      await expect(validar({ aparencia: { tema } })).resolves.toEqual({
        aparencia: { tema },
      });
    }
  });

  it('deixa passar chave de aparência que o backend não conhece', async () => {
    // Se isto virar um DTO aninhado, o `whitelist` apaga a chave em silêncio
    // e a tela recebe 200 para uma preferência que não foi gravada.
    await expect(
      validar({ aparencia: { tema: 'claro', densidade: 'compacta' } }),
    ).resolves.toEqual({ aparencia: { tema: 'claro', densidade: 'compacta' } });
  });

  it('recusa categoria de notificação desconhecida, em vez de ignorá-la', async () => {
    // Ignorar deixaria a tela convencida de que gravou um ajuste que nunca
    // teve efeito.
    await expect(
      validar({ notificacoes: { promocoes: false } }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('recusa valor de notificação que não é booleano', async () => {
    // `"false"` é verdadeiro em JavaScript, e é o valor que um formulário mal
    // montado manda: ele ligaria a categoria que o usuário acabou de
    // desligar.
    await expect(
      validar({ notificacoes: { pagamento: 'false' } }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('recusa desligar a categoria obrigatória, com mensagem que explica', async () => {
    const erro = await validar({
      notificacoes: { [CATEGORIA_OBRIGATORIA]: false },
    }).catch((e) => e);

    expect(erro).toBeInstanceOf(BadRequestException);
    expect(JSON.stringify(erro.getResponse())).toContain(CATEGORIA_OBRIGATORIA);
  });

  it('aceita LIGAR a categoria obrigatória (é um no-op honesto)', async () => {
    await expect(
      validar({ notificacoes: { [CATEGORIA_OBRIGATORIA]: true } }),
    ).resolves.toEqual({ notificacoes: { [CATEGORIA_OBRIGATORIA]: true } });
  });

  it('recusa bloco que não é objeto', async () => {
    for (const corpo of [
      { aparencia: 'escuro' },
      { aparencia: [] },
      { notificacoes: 'tudo' },
      { notificacoes: [] },
    ]) {
      await expect(validar(corpo)).rejects.toBeInstanceOf(BadRequestException);
    }
  });

  it('recusa aparência grande demais', async () => {
    // "Opaco" sem teto é um campo de texto ilimitado numa coluna que qualquer
    // conta logada pode escrever.
    await expect(
      validar({ aparencia: { tema: 'claro', lixo: 'x'.repeat(4000) } }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('corpo vazio é aceito e não muda nada', async () => {
    await expect(validar({})).resolves.toEqual({});
  });

  it('descarta bloco desconhecido no primeiro nível', async () => {
    // Aqui o descarte silencioso é aceitável: o bloco inteiro não existe no
    // contrato, e o `whitelist` global é a política do projeto. O que não
    // pode sumir em silêncio é chave DENTRO de um bloco declarado.
    await expect(
      validar({ aparencia: { tema: 'claro' }, sessoes: { encerrar: true } }),
    ).resolves.toEqual({ aparencia: { tema: 'claro' } });
  });
});
