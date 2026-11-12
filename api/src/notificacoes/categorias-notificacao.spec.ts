import { NotificacaoTipo } from '@prisma/client';
import {
  CATEGORIAS_NOTIFICACAO,
  CATEGORIA_OBRIGATORIA,
  CATEGORIA_POR_TIPO,
  ROTULOS_CATEGORIA,
  categoriaDoTipo,
  categoriaEstaLigada,
} from './categorias-notificacao';

/**
 * O contrato entre o enum do banco e a tela de Configurações.
 *
 * O teste que importa é o primeiro: ele percorre `NotificacaoTipo` em RUNTIME
 * e falha se algum valor ficou sem categoria. Sem ele, acrescentar um valor
 * ao enum e esquecer o mapa faria esse aviso cair numa categoria por acaso —
 * ou, pior, ser governado por um interruptor que o usuário nunca associou a
 * ele.
 *
 * O tipo `Record<NotificacaoTipo, CategoriaNotificacao>` já cobre isso em
 * tempo de compilação, e mesmo assim o teste existe: o `tsc` só acusa se o
 * client do Prisma tiver sido regerado depois da mudança no schema, e
 * `prisma generate` esquecido é exatamente o acidente em questão.
 */
describe('categorias de notificação', () => {
  const todosOsTipos = Object.values(NotificacaoTipo);

  it('o mapa cobre TODOS os valores de NotificacaoTipo', () => {
    const semCategoria = todosOsTipos.filter(
      (tipo) => !CATEGORIA_POR_TIPO[tipo],
    );

    expect(semCategoria).toEqual([]);
  });

  it('o enum tem os 27 valores conhecidos, e o mapa tem o mesmo tamanho', () => {
    // O número está escrito aqui de propósito. Se um valor for acrescentado
    // ao enum, este teste falha JUNTO com a conferência de cobertura acima,
    // e a falha dupla deixa claro que houve mudança de contrato — não é só
    // um mapa desatualizado.
    expect(todosOsTipos).toHaveLength(27);
    expect(Object.keys(CATEGORIA_POR_TIPO)).toHaveLength(27);
  });

  it('nenhum tipo aponta para categoria fora do catálogo', () => {
    const fora = Object.entries(CATEGORIA_POR_TIPO).filter(
      ([, categoria]) => !CATEGORIAS_NOTIFICACAO.includes(categoria),
    );

    expect(fora).toEqual([]);
  });

  it('toda categoria do catálogo tem rótulo e descrição', () => {
    for (const categoria of CATEGORIAS_NOTIFICACAO) {
      expect(ROTULOS_CATEGORIA[categoria].titulo).toBeTruthy();
      expect(ROTULOS_CATEGORIA[categoria].descricao).toBeTruthy();
    }
  });

  it('toda categoria do catálogo é usada por pelo menos um tipo', () => {
    // Categoria sem nenhum tipo seria um interruptor na tela que não governa
    // nada: o usuário o desliga e continua recebendo tudo.
    const usadas = new Set(Object.values(CATEGORIA_POR_TIPO));
    const orfas = CATEGORIAS_NOTIFICACAO.filter((c) => !usadas.has(c));

    expect(orfas).toEqual([]);
  });

  it('os avisos de segurança e falha estão na categoria obrigatória', () => {
    expect(CATEGORIA_POR_TIPO.alerta_sistema).toBe(CATEGORIA_OBRIGATORIA);
    expect(CATEGORIA_POR_TIPO.lembrete).toBe(CATEGORIA_OBRIGATORIA);
  });

  describe('categoriaDoTipo', () => {
    it('resolve um tipo conhecido', () => {
      expect(categoriaDoTipo('pagamento_confirmado')).toBe('pagamento');
    });

    it('devolve undefined para tipo desconhecido, em vez de chutar', () => {
      // Chutar uma categoria aqui faria um aviso novo ser silenciado por uma
      // preferência que o usuário marcou para outra coisa.
      expect(categoriaDoTipo('tipo_que_nao_existe')).toBeUndefined();
    });
  });

  describe('categoriaEstaLigada', () => {
    it('categoria ausente na preferência vale LIGADA', () => {
      expect(categoriaEstaLigada({ notificacoes: {} }, 'pagamento')).toBe(true);
    });

    it('preferências nulas valem LIGADA (nunca abriu Configurações)', () => {
      expect(categoriaEstaLigada(null, 'pagamento')).toBe(true);
      expect(categoriaEstaLigada(undefined, 'negocio')).toBe(true);
    });

    it('somente `false` explícito desliga', () => {
      expect(
        categoriaEstaLigada(
          { notificacoes: { pagamento: false } },
          'pagamento',
        ),
      ).toBe(false);
      expect(
        categoriaEstaLigada({ notificacoes: { pagamento: true } }, 'pagamento'),
      ).toBe(true);
    });

    it('a categoria obrigatória fica ligada mesmo marcada como desligada', () => {
      // Este é o caso do dado que entrou por fora da rota: o DTO recusa a
      // chave, mas PATCH /users/me aceita corpo livre e a coluna não tem
      // validação no banco. A leitura precisa ser a segunda defesa.
      expect(
        categoriaEstaLigada(
          { notificacoes: { [CATEGORIA_OBRIGATORIA]: false } },
          CATEGORIA_OBRIGATORIA,
        ),
      ).toBe(true);
    });

    it('conteúdo malformado na coluna não silencia ninguém', () => {
      // Qualquer coisa que não seja um objeto com bloco `notificacoes`
      // utilizável cai no padrão LIGADA. Tratar o malformado como
      // "desligado" faria um dado estranho calar as notificações de um
      // usuário sem erro visível em lugar nenhum.
      const lixos: unknown[] = [
        'texto',
        42,
        [],
        { notificacoes: 'texto' },
        { notificacoes: [] },
        { notificacoes: null },
        { notificacoes: { pagamento: 'false' } },
        { notificacoes: { pagamento: 0 } },
      ];

      for (const lixo of lixos) {
        expect(categoriaEstaLigada(lixo, 'pagamento')).toBe(true);
      }
    });
  });
});
