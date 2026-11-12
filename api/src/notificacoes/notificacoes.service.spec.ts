import { Logger } from '@nestjs/common';
import { NotificacoesService } from './notificacoes.service';
import { CATEGORIA_OBRIGATORIA } from './categorias-notificacao';

/**
 * O ponto único de criação de notificação (issue #31).
 *
 * O que está provado aqui é o critério de aceite "as preferências de
 * notificação são respeitadas", do lado que importa: quem cria notificação é
 * o backend, então é o backend que tem de obedecer.
 *
 * E também o que NÃO pode acontecer: este método roda depois de um efeito de
 * negócio já gravado (pagamento em custódia, proposta aceita, documento
 * emitido). Uma exceção vinda daqui transformaria "você não foi avisado" em
 * "sua compra falhou".
 */
describe('NotificacoesService.criarSeQuiser', () => {
  let criadas: any[];
  let preferenciasDoUsuario: any;
  let usuarioExiste: boolean;
  let prisma: any;
  let service: NotificacoesService;

  beforeEach(() => {
    criadas = [];
    preferenciasDoUsuario = null;
    usuarioExiste = true;

    prisma = {
      usuario: {
        findUnique: jest.fn(async () =>
          usuarioExiste ? { preferencias: preferenciasDoUsuario } : null,
        ),
      },
      notificacao: {
        create: jest.fn(async ({ data }: any) => {
          criadas.push(data);
          return { id: criadas.length, ...data };
        }),
        findMany: jest.fn(async () => []),
        count: jest.fn(async () => 0),
        updateMany: jest.fn(async () => ({ count: 0 })),
      },
    };

    service = new NotificacoesService(prisma);

    // O serviço registra em log o tipo sem categoria e a falha engolida. Sem
    // silenciar, a saída do Jest fica poluída de vermelho em testes que
    // passam — e vermelho que não significa nada é como um erro de verdade
    // passa despercebido.
    jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  const criar = (tipo: string) =>
    service.criarSeQuiser(7, tipo, 'Título', 'Mensagem', { coletaId: 1 });

  it('grava quando a categoria está ausente da preferência (padrão ligado)', async () => {
    preferenciasDoUsuario = { notificacoes: { negocio: false } };

    await criar('pagamento_confirmado');

    expect(criadas).toHaveLength(1);
    expect(criadas[0].tipo).toBe('pagamento_confirmado');
  });

  it('grava quando o usuário nunca abriu Configurações (coluna nula)', async () => {
    preferenciasDoUsuario = null;

    await criar('pagamento_confirmado');

    expect(criadas).toHaveLength(1);
  });

  it('NÃO grava quando a categoria está desligada', async () => {
    preferenciasDoUsuario = { notificacoes: { pagamento: false } };

    await criar('pagamento_confirmado');

    expect(criadas).toEqual([]);
    expect(prisma.notificacao.create).not.toHaveBeenCalled();
  });

  it('desligar uma categoria não desliga as outras', async () => {
    preferenciasDoUsuario = { notificacoes: { pagamento: false } };

    await criar('pagamento_confirmado'); // pagamento — silenciada
    await criar('compra_aceita'); // negocio    — passa
    await criar('mensagem_chat'); // mensagem   — passa

    expect(criadas.map((n) => n.tipo)).toEqual([
      'compra_aceita',
      'mensagem_chat',
    ]);
  });

  it('a categoria obrigatória grava mesmo marcada como desligada', async () => {
    // Por `sistema` passa aviso de segurança e de falha. O DTO recusa a
    // chave, mas a coluna pode ter sido escrita por fora da rota — PATCH
    // /users/me aceita corpo livre. Esta é a defesa da leitura.
    preferenciasDoUsuario = {
      notificacoes: { [CATEGORIA_OBRIGATORIA]: false },
    };

    await criar('alerta_sistema');

    expect(criadas).toHaveLength(1);
    expect(criadas[0].tipo).toBe('alerta_sistema');
  });

  it('tipo sem categoria no mapa é gravado assim mesmo, com aviso em log', () => {
    // Entre perder um aviso e mostrar um aviso que o usuário poderia ter
    // silenciado, perder é pior. O warning é o que torna o caso achável.
    const aviso = jest
      .spyOn(Logger.prototype, 'warn')
      .mockImplementation(() => undefined);

    return criar('tipo_que_ninguem_mapeou').then(() => {
      expect(criadas).toHaveLength(1);
      expect(aviso).toHaveBeenCalled();
    });
  });

  it('não grava para usuário inexistente, e não lança', async () => {
    usuarioExiste = false;

    await expect(criar('compra_aceita')).resolves.toBeUndefined();
    expect(criadas).toEqual([]);
  });

  it('NÃO LANÇA quando a leitura da preferência falha', async () => {
    // O efeito de negócio já aconteceu quando este método é chamado. Deixar a
    // exceção subir derrubaria a resposta de uma operação já gravada.
    prisma.usuario.findUnique = jest.fn(async () => {
      throw new Error('banco fora do ar');
    });

    await expect(criar('compra_aceita')).resolves.toBeUndefined();
    expect(criadas).toEqual([]);
  });

  it('NÃO LANÇA quando a gravação falha', async () => {
    prisma.notificacao.create = jest.fn(async () => {
      throw new Error('coluna cheia');
    });

    await expect(criar('compra_aceita')).resolves.toBeUndefined();
  });
});
