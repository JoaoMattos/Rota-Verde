import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/notificacoes/data/aviso.dart';
import 'package:rota_verde/features/notificacoes/data/preferencias_de_avisos.dart';

import '../../support/notificacoes_de_mentira.dart';

Aviso aviso(
  int id, {
  String tipo = 'lembrete',
  int minutosAtras = 5,
  bool lida = false,
  int? coletaId,
}) => Aviso.tentar(
  avisoJson(
    id,
    tipo,
    minutosAtras: minutosAtras,
    lida: lida,
    coletaId: coletaId,
  ),
)!;

void main() {
  group('as categorias (contrato com o servidor)', () {
    // Os dois arquivos do servidor são a verdade: o app só espelha. Se alguém
    // acrescentar um tipo de aviso ou mudar a categoria de um, este teste acusa.
    final categorias = File(
      '../api/src/notificacoes/categorias-notificacao.ts',
    );
    final schema = File('../api/prisma/schema.prisma');

    test('os arquivos do servidor existem (rode a partir de mobile/)', () {
      expect(categorias.existsSync(), isTrue);
      expect(schema.existsSync(), isTrue);
    });

    test('cada tipo do enum do servidor tem a mesma categoria no app', () {
      final doServidor = <String, String>{};
      final bloco = RegExp(
        r'CATEGORIA_POR_TIPO[^=]*=\s*\{([\s\S]*?)\n\s*\};',
      ).firstMatch(categorias.readAsStringSync())!.group(1)!;
      for (final m in RegExp(
        r"^\s*([a-z_]+):\s*'([a-z]+)'",
        multiLine: true,
      ).allMatches(bloco)) {
        doServidor[m.group(1)!] = m.group(2)!;
      }
      expect(doServidor, hasLength(27));

      final doApp = {
        for (final e in categoriaPorTipoDeAviso.entries) e.key: e.value.chave,
      };
      expect(doApp, doServidor);
    });

    test('os tipos do enum do banco são exatamente os do mapa', () {
      final enumDoBanco = RegExp(
        r'enum NotificacaoTipo \{([\s\S]*?)\n\}',
      ).firstMatch(schema.readAsStringSync())!.group(1)!;
      final tipos = {
        for (final linha in enumDoBanco.split('\n'))
          if (RegExp(r'^\s*[a-z_]+\s*$').hasMatch(linha)) linha.trim(),
      };
      expect(tipos, categoriaPorTipoDeAviso.keys.toSet());
    });

    test('as chaves das categorias são as seis que o servidor lista', () {
      final lista = RegExp(
        r'CATEGORIAS_NOTIFICACAO = \[([\s\S]*?)\] as const',
      ).firstMatch(categorias.readAsStringSync())!.group(1)!;
      final chaves = RegExp(
        r"'([a-z]+)'",
      ).allMatches(lista).map((m) => m.group(1)!).toList();
      expect(CategoriaDeAviso.values.map((c) => c.chave), chaves);
    });
  });

  group('um aviso', () {
    test('lê o que a central mostra, no horário do aparelho', () {
      final a = aviso(1, tipo: 'pagamento_confirmado', coletaId: 12);
      expect(a.tipo, 'pagamento_confirmado');
      expect(a.categoria, CategoriaDeAviso.pagamento);
      expect(a.coletaId, 12);
      expect(a.lida, isFalse);
      expect(a.criadoEm.isUtc, isFalse);
    });

    test('o tipo desconhecido não cai numa categoria por palpite', () {
      expect(aviso(1, tipo: 'tipo_novo').categoria, isNull);
    });

    test('o coletaId vem de número ou de texto, e some se não for número', () {
      Aviso comDados(Map<String, dynamic>? dados) => Aviso.tentar(
        avisoJson(1, 'lembrete', dados: dados ?? {'coletaId': null}),
      )!;
      expect(comDados({'coletaId': '7'}).coletaId, 7);
      expect(comDados({'coletaId': 7.0}).coletaId, 7);
      expect(comDados({'coletaId': 'abc'}).coletaId, isNull);
      expect(comDados({'outra': 1}).coletaId, isNull);
      expect(comDados(null).coletaId, isNull);
    });

    test('linha sem id ou sem data não vira aviso, e não derruba a lista', () {
      expect(Aviso.tentar({'id': 1, 'tipo': 'lembrete'}), isNull);
      expect(
        Aviso.tentar({'tipo': 'lembrete', 'criadoEm': '2026-10-26T12:00:00Z'}),
        isNull,
      );
      expect(Aviso.tentar('texto'), isNull);
      final lista = ListaDeAvisos.tentar({
        'data': [
          avisoJson(1, 'lembrete'),
          {'id': 2},
          avisoJson(3, 'lembrete'),
        ],
        'unreadCount': 9,
      })!;
      expect(lista.avisos.map((a) => a.id), [1, 3]);
      // O número de não lidas é o do servidor (de todos, não só dos 50).
      expect(lista.naoLidas, 9);
    });

    test('sem o contador do servidor, conta os não lidos da lista', () {
      final lista = ListaDeAvisos.tentar({
        'data': [
          avisoJson(1, 'lembrete'),
          avisoJson(2, 'lembrete', lida: true),
        ],
      })!;
      expect(lista.naoLidas, 1);
      expect(ListaDeAvisos.tentar({'qualquer': 'coisa'}), isNull);
      expect(ListaDeAvisos.tentar(null), isNull);
    });

    test('marcar como lida só muda isso', () {
      final a = aviso(1, tipo: 'compra_aceita', coletaId: 3);
      final b = a.comoLida();
      expect(b.lida, isTrue);
      expect(b.id, a.id);
      expect(b.coletaId, 3);
      expect(b.criadoEm, a.criadoEm);
    });
  });

  group('os grupos por dia e a hora', () {
    final agora = agoraDosAvisos;

    test(
      'Hoje, Ontem e o dia por extenso, do mais recente para o mais antigo',
      () {
        final grupos = agruparPorDia([
          aviso(1, minutosAtras: 60 * 24 * 4 + 30),
          aviso(2, minutosAtras: 12),
          aviso(3, minutosAtras: 60 * 20),
          aviso(4, minutosAtras: 3),
        ], agora);
        expect(grupos.map((g) => g.titulo), [
          'Hoje',
          'Ontem',
          'quinta-feira, 22 de outubro',
        ]);
        expect(grupos[0].avisos.map((a) => a.id), [4, 2]);
        expect(grupos[1].avisos.map((a) => a.id), [3]);
        expect(grupos[2].avisos.map((a) => a.id), [1]);
      },
    );

    test('sem avisos, sem grupos', () {
      expect(agruparPorDia(const [], agora), isEmpty);
    });

    test('a hora: agora, há N min, a hora de hoje e a data de antes', () {
      String hora(int minutosAtras) =>
          horaDoAviso(agora.subtract(Duration(minutes: minutosAtras)), agora);
      expect(hora(0), 'agora');
      expect(hora(12), 'há 12 min');
      expect(hora(59), 'há 59 min');
      expect(hora(120), '10:00');
      expect(hora(60 * 20), '25/10 · 16:00');
      // Relógio do aparelho adiantado em relação ao servidor.
      expect(
        horaDoAviso(agora.add(const Duration(minutes: 2)), agora),
        'agora',
      );
    });
  });

  group('as preferências', () {
    test('lê o catálogo do servidor, com a categoria que não se desliga', () {
      final cats = CategoriaDePreferencia.doServidor(
        preferenciasJson(desligadas: {'mensagem'}),
      )!;
      expect(cats.map((c) => c.chave), [
        'negocio',
        'pagamento',
        'transporte',
        'documento',
        'mensagem',
        'sistema',
      ]);
      expect(cats.firstWhere((c) => c.chave == 'mensagem').ligada, isFalse);
      final sistema = cats.last;
      expect(sistema.podeDesligar, isFalse);
      expect(sistema.ligada, isTrue);
      expect(sistema.categoria, CategoriaDeAviso.sistema);
    });

    test('sem a marca podeDesligar, trava; sem ligada, vale ligada', () {
      final c = CategoriaDePreferencia.tentar({
        'chave': 'nova',
        'titulo': 'Nova',
      })!;
      expect(c.podeDesligar, isFalse);
      expect(c.ligada, isTrue);
      expect(c.categoria, isNull);
    });

    test('resposta sem catálogo é nula, e item sem chave é ignorado', () {
      expect(CategoriaDePreferencia.doServidor({'aparencia': {}}), isNull);
      expect(CategoriaDePreferencia.doServidor(null), isNull);
      expect(
        CategoriaDePreferencia.doServidor({
          'categorias': [
            {'titulo': 'sem chave'},
            {'chave': 'ok', 'titulo': 'Ok', 'podeDesligar': true},
          ],
        })!.map((c) => c.chave),
        ['ok'],
      );
    });
  });
}
