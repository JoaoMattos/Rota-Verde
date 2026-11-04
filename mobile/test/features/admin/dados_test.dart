import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/admin/data/dados.dart';
import 'package:rota_verde/features/admin/data/pagina.dart';
import 'package:rota_verde/features/admin/data/pedidos.dart';

import '../../support/admin_de_mentira.dart';

void main() {
  group('leitura tolerante do JSON do painel', () {
    test('número chega como número ou como texto (Decimal do Prisma)', () {
      expect(numeroDe(2220.5), 2220.5);
      expect(numeroDe('2220.50'), 2220.5);
      expect(numeroDe(' 7 '), 7);
      expect(numeroDe('abc'), isNull);
      expect(numeroDe(null), isNull);
      expect(inteiroDe('42'), 42);
      expect(inteiroDe(42.9), 42);
      expect(inteiroDe('4x'), isNull);
    });

    test('texto vazio ou só espaços é ausente', () {
      expect(textoDe('  oi  '), 'oi');
      expect(textoDe('   '), isNull);
      expect(textoDe(null), isNull);
      expect(textoDe(5), '5');
    });

    test('lista e mapa de outro tipo viram vazios, sem quebrar', () {
      expect(mapaDe('x'), isEmpty);
      expect(mapaDe(null), isEmpty);
      expect(listaDe({'a': 1}), isEmpty);
      expect(
        listaDe([
          1,
          'x',
          {'a': 1},
        ]),
        [
          {'a': 1},
        ],
      );
      expect(textosDe([1, null, 'b']), ['1', 'b']);
      expect(numerosDe([1, '2', null, 'x']), [1.0, 2.0, 0.0, 0.0]);
    });

    test('a pessoa citada precisa de id; sem nome vira "Conta #id"', () {
      expect(ParteAdmin.de({'id': 7, 'nome': 'Ana'})!.nome, 'Ana');
      expect(ParteAdmin.de({'id': 7})!.nome, 'Conta #7');
      expect(ParteAdmin.de({'nome': 'Ana'}), isNull);
      expect(ParteAdmin.de(null), isNull);
    });

    test('data ISO volta no relógio do aparelho; lixo é ausente', () {
      final d = dataDe('2026-10-25T12:00:00.000Z')!;
      expect(d.isUtc, isFalse);
      expect(dataDe('ontem'), isNull);
      expect(dataDe(5), isNull);
    });
  });

  group('formatação (só mostra, nunca refaz a conta)', () {
    test('reais em padrão brasileiro, com número ou texto', () {
      expect(reais(2220.5), 'R\$ 2.220,50');
      expect(reais('2220.50'), 'R\$ 2.220,50');
      expect(reais(0), 'R\$ 0,00');
      expect(reais(null), '—');
      expect(reaisInteiros(231000), 'R\$ 231.000');
      expect(reaisInteiros(null), '—');
    });

    test('número com milhar, percentual e bytes', () {
      expect(numeroBr(1234567), '1.234.567');
      expect(numeroBr(null), '—');
      expect(percentual(0.0153), '1,5%');
      expect(percentual(0.02, casas: 0), '2%');
      expect(percentual(null), '—');
      expect(bytesBr(500), '500 B');
      expect(bytesBr(52428800), '50,0 MB');
      expect(bytesBr(1536), '1,5 KB');
      expect(bytesBr(null), '—');
    });

    test('duração em dias, horas e minutos', () {
      expect(duracaoBr(600), '10 min');
      expect(duracaoBr(18000), '5 h 0 min');
      expect(duracaoBr(90061), '1 d 1 h');
      expect(duracaoBr(null), '—');
    });

    test('data e hora no aparelho, sem segundos nem ano', () {
      expect(
        dataHora('2026-10-25T12:00:00.000Z'),
        quando('2026-10-25T12:00:00.000Z'),
      );
      expect(
        horaCurta('2026-10-25T12:00:00.000Z'),
        horaDe('2026-10-25T12:00:00.000Z'),
      );
      expect(dataHora(null), '—');
      expect(dataHora('lixo'), '—');
      expect(diaDaChave('2026-10-29'), '29/10/2026');
      expect(diaDaChave('2026-10-29T00:00:00.000Z'), '29/10/2026');
      expect(diaDaChave(null), '—');
    });

    test('papéis e situações com o rótulo da tela', () {
      expect(rotuloDoPapel('gerador'), 'Vendedor (gerador)');
      expect(rotuloDoPapel('admin'), 'Administrador');
      expect(rotuloDoPapel('novo'), 'novo');
      expect(rotuloDoPagamento('em_custodia'), 'Em custódia');
      expect(rotuloDoMeio('credito'), 'Crédito');
      expect(situacoesDeExcecao, containsAll(['recusado', 'expirado']));
    });
  });

  group('a página do painel', () {
    test('lê itens, total e fichas; linha ilegível fica de fora', () {
      final p = PaginaAdmin.fromJson({
        'total': 3,
        'pagina': 2,
        'porStatus': {'a': 1, 'b': '2'},
        'itens': [
          pedidoJson(1),
          {'sem': 'id'},
          pedidoJson(2),
        ],
      }, PedidoResumo.fromJson);
      expect(p.itens.map((i) => i.id), [1, 2]);
      expect(p.total, 3);
      expect(p.pagina, 2);
      expect(p.fichas, {'a': 1, 'b': 2});
      expect(p.disponivel, isTrue);
    });

    test('tabela que não existe vem como indisponível, com o motivo', () {
      final p = PaginaAdmin.fromJson(
        pedidosJson([], disponivel: false, motivo: 'Falta a migração.'),
        PedidoResumo.fromJson,
      );
      expect(p.disponivel, isFalse);
      expect(p.motivo, 'Falta a migração.');
      expect(p.itens, isEmpty);
    });

    test('resposta que não é um objeto vira página vazia', () {
      final p = PaginaAdmin.fromJson(null, PedidoResumo.fromJson);
      expect(p.itens, isEmpty);
      expect(p.total, 0);
    });
  });
}
