import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/features/shell/widgets/atualizacao_obrigatoria.dart';
import 'package:rota_verde/main.dart';

import '../../support/app_harness.dart';
import '../../support/dispositivos.dart';
import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

/// A tela 12.10: quando o servidor diz que esta versão do app é velha demais,
/// o aplicativo para e pede a atualização; quando não diz nada, nada muda.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  /// O app inteiro, como o `main` o monta, falando com o servidor de mentira.
  Future<AppServices> abrirApp(WidgetTester tester) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false, handler: servidor.atender);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      RotaVerdeApp(themeController: h.theme, authController: h.auth),
    );
    await tester.pumpAndSettle();
    final s = AppScope.of(tester.element(find.byType(Scaffold).first));
    addTearDown(() => encerrarFilaDe(s));
    return s;
  }

  testWidgets('versão abaixo da mínima: cobre o app e mostra as duas versões', (
    tester,
  ) async {
    servidor.json('GET health', {
      'status': 'ok',
      'app': {'versaoMinima': '9.0.0'},
    });
    await abrirApp(tester);

    expect(find.text('Atualize o Rota Verde'), findsOneWidget);
    expect(find.text('Sua versão'), findsOneWidget);
    expect(find.text('1.0.0'), findsOneWidget);
    expect(find.text('Mínima aceita'), findsOneWidget);
    expect(find.text('9.0.0'), findsOneWidget);
  });

  testWidgets('servidor sem versão mínima: nada muda', (tester) async {
    servidor.json('GET health', {'status': 'ok'});
    await abrirApp(tester);

    expect(find.text('Atualize o Rota Verde'), findsNothing);
  });

  testWidgets('versão igual ou acima da mínima: nada muda', (tester) async {
    servidor.json('GET health', {
      'status': 'ok',
      'app': {'versaoMinima': '1.0.0'},
    });
    await abrirApp(tester);

    expect(find.text('Atualize o Rota Verde'), findsNothing);
  });

  testWidgets('quando o servidor deixa de exigir, a tela sai sozinha', (
    tester,
  ) async {
    servidor.json('GET health', {
      'status': 'ok',
      'app': {'versaoMinima': '9.0.0'},
    });
    final s = await abrirApp(tester);
    expect(find.text('Atualize o Rota Verde'), findsOneWidget);

    servidor.json('GET health', {'status': 'ok'});
    await s.conexao.sondar();
    await tester.pumpAndSettle();

    expect(find.text('Atualize o Rota Verde'), findsNothing);
  });

  group('a loja', () {
    const loja = 'https://play.google.com/store/apps/details?id=rota';

    Future<AbridorDeMentira> mostrar(
      WidgetTester tester, {
      String url = loja,
      bool consegue = true,
    }) async {
      usarTelaDeCelular(tester);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);
      final abridor = AbridorDeMentira(consegue: consegue);
      final s = AppServices(
        client: h.client,
        auth: h.auth,
        theme: h.theme,
        abridorDeLinks: abridor,
      );
      addTearDown(() => encerrarFilaDe(s));
      await tester.pumpWidget(
        h.appCom(
          TelaDeAtualizacao(
            versaoDoApp: '1.0.0',
            versaoMinima: '2.0.0',
            urlDaLoja: url,
          ),
          servicos: s,
        ),
      );
      await tester.pumpAndSettle();
      return abridor;
    }

    testWidgets('sem endereço da loja, só manda abrir a loja', (tester) async {
      await mostrar(tester, url: '');
      expect(find.text('Abrir a loja'), findsNothing);
      expect(
        find.text('Abra a Google Play ou a App Store e atualize o Rota Verde.'),
        findsOneWidget,
      );
    });

    testWidgets('com o endereço, o botão abre a página do app na loja', (
      tester,
    ) async {
      final abridor = await mostrar(tester);
      expect(
        find.text('Abra a Google Play ou a App Store e atualize o Rota Verde.'),
        findsNothing,
      );

      await tester.tap(find.text('Abrir a loja'));
      await tester.pumpAndSettle();

      expect(abridor.abertos.single.toString(), loja);
    });

    testWidgets('a loja que não abre é dita, e o botão continua', (
      tester,
    ) async {
      await mostrar(tester, consegue: false);

      await tester.tap(find.text('Abrir a loja'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Não foi possível abrir a loja. Abra a Google Play ou a App Store e '
          'procure o Rota Verde.',
        ),
        findsOneWidget,
      );
      expect(find.text('Abrir a loja'), findsOneWidget);
    });
  });

  group('o texto da fila', () {
    Future<void> mostrar(WidgetTester tester, int acoes) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TelaDeAtualizacao(
            versaoDoApp: '1.0.0',
            versaoMinima: '2.0.0',
            acoesNaFila: acoes,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sem ação na fila, não fala dela', (tester) async {
      await mostrar(tester, 0);
      expect(find.textContaining('na fila'), findsNothing);
    });

    testWidgets('uma ação, no singular', (tester) async {
      await mostrar(tester, 1);
      expect(
        find.text(
          'A ação que está na fila continua guardada e é enviada depois da '
          'atualização.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('várias ações, no plural', (tester) async {
      await mostrar(tester, 3);
      expect(
        find.text(
          'As 3 ações que estão na fila continuam guardadas e são enviadas '
          'depois da atualização.',
        ),
        findsOneWidget,
      );
    });
  });
}
