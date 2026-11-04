import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/erro/registro_de_erros.dart';
import 'package:rota_verde/core/erro/tela_com_erro.dart';
import 'package:rota_verde/core/erro/tratamento_de_erros.dart';
import 'package:rota_verde/core/theme/app_theme.dart';

import '../../support/fontes.dart';

class _Quebrada extends StatelessWidget {
  const _Quebrada();

  @override
  Widget build(BuildContext context) => throw StateError('A tela quebrou');
}

void main() {
  setUpAll(cargarFontes);

  group('RegistroDeErros', () {
    test('guarda do mais recente para o mais antigo, com o resumo', () {
      var n = 0;
      final r = RegistroDeErros(
        agora: () => DateTime.utc(2026, 10, 26, 12, n++),
      );

      r.registrar(StateError('primeiro\nlinha dois'), StackTrace.current);
      r.registrar(ArgumentError('segundo'), null);

      expect(r.recentes.map((e) => e.resumo), [
        'Invalid argument(s): segundo',
        'Bad state: primeiro',
      ]);
      expect(r.recentes.first.quando, DateTime.utc(2026, 10, 26, 12, 1));
      expect(r.recentes.last.detalhes, contains('linha dois'));
    });

    test('guarda só os últimos [maximo]', () {
      final r = RegistroDeErros(maximo: 3);
      for (var i = 1; i <= 5; i++) {
        r.registrar(StateError('erro $i'), null);
      }
      expect(r.recentes.map((e) => e.resumo), [
        'Bad state: erro 5',
        'Bad state: erro 4',
        'Bad state: erro 3',
      ]);
    });

    test('corta o erro enorme', () {
      final r = RegistroDeErros();
      r.registrar(StateError('x' * 10000), null);
      expect(
        r.recentes.single.detalhes.length,
        RegistroDeErros.limiteDoTexto + 1,
      );
    });

    test('limpar esvazia', () {
      final r = RegistroDeErros()..registrar(StateError('a'), null);
      r.limpar();
      expect(r.recentes, isEmpty);
    });
  });

  group('instalarTratamentoDeErros', () {
    test('o erro do Flutter e o assíncrono vão para o registro', () {
      final r = RegistroDeErros();
      final desfazer = instalarTratamentoDeErros(registro: r);
      addTearDown(desfazer);

      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('ao desenhar')),
      );
      final tratado = PlatformDispatcher.instance.onError!(
        StateError('assíncrono'),
        StackTrace.current,
      );

      expect(tratado, isTrue, reason: 'o aplicativo continua');
      expect(r.recentes.map((e) => e.resumo), [
        'Bad state: assíncrono',
        'Bad state: ao desenhar',
      ]);
    });

    test('desfazer devolve os tratadores de antes', () {
      final antes = FlutterError.onError;
      final antesDoWidget = ErrorWidget.builder;
      final desfazer = instalarTratamentoDeErros(registro: RegistroDeErros());
      expect(FlutterError.onError, isNot(same(antes)));
      expect(ErrorWidget.builder, isNot(same(antesDoWidget)));

      desfazer();

      expect(FlutterError.onError, same(antes));
      expect(ErrorWidget.builder, same(antesDoWidget));
    });
  });

  group('a tela com erro (12.7)', () {
    testWidgets('um trecho que quebra vira o aviso, e o resto continua', (
      tester,
    ) async {
      final r = RegistroDeErros();
      final antes = FlutterError.onError;
      final desfazer = instalarTratamentoDeErros(registro: r);
      addTearDown(desfazer);
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Column(
              children: [
                Expanded(child: _Quebrada()),
                Text('A barra de abas continua'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Algo deu errado nesta tela'), findsOneWidget);
      expect(find.text('A barra de abas continua'), findsOneWidget);
      expect(find.text('Copiar os detalhes'), findsOneWidget);
      expect(r.recentes.first.resumo, 'Bad state: A tela quebrou');

      desfazer();
      expect(FlutterError.onError, same(antes));
    });

    testWidgets('copiar os detalhes põe o erro na área de transferência', (
      tester,
    ) async {
      final copiados = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiados.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: TelaComErro(
              erro: StateError('falhou ao abrir'),
              pilha: StackTrace.fromString('#0 minha pilha'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Copiar os detalhes'));
      await tester.pumpAndSettle();

      expect(copiados.single, contains('falhou ao abrir'));
      expect(copiados.single, contains('#0 minha pilha'));
      expect(find.text('Detalhes copiados'), findsOneWidget);
    });

    testWidgets('num espaço pequeno vira só o ícone, sem estourar', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 80,
                height: 60,
                child: TelaComErro(erro: StateError('x')),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Algo deu errado nesta tela'), findsNothing);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('funciona até sem MaterialApp acima', (tester) async {
      await tester.pumpWidget(TelaComErro(erro: StateError('sem tema')));
      expect(find.text('Algo deu errado nesta tela'), findsOneWidget);
    });
  });
}
