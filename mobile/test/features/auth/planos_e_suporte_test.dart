import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/auth/presentation/screens/planos_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/register_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/suporte_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';

void main() {
  setUpAll(cargarFontes);

  Future<AppHarness> abrir(
    WidgetTester tester,
    Widget Function(AppHarness h) tela,
  ) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(h.appCom(tela(h)));
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('planos (1.2)', () {
    testWidgets('mostram os dois planos e dizem que não há cobrança', (
      tester,
    ) async {
      await abrir(tester, (h) => PlanosScreen(controller: h.auth));

      expect(find.text('Escolha seu plano'), findsOneWidget);
      expect(find.text('Cidadão'), findsOneWidget);
      expect(find.text('Grátis'), findsOneWidget);
      expect(find.text('Empresas e geradoras'), findsOneWidget);
      expect(find.text('Mais popular'), findsOneWidget);
      expect(find.text('Selo Empresa Sustentável'), findsOneWidget);
      expect(
        find.text(
          'Hoje não existe cobrança de assinatura: os dois botões levam ao '
          'cadastro.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('os dois botões levam ao cadastro', (tester) async {
      await abrir(tester, (h) => PlanosScreen(controller: h.auth));

      await tocar(tester, find.text('Criar conta grátis'));
      expect(find.byType(RegisterScreen), findsOneWidget);

      // O "voltar" do cadastro é o do JNavBar (texto "Entrar"), não o do sistema.
      await tocar(tester, find.text('Entrar'));
      expect(find.byType(RegisterScreen), findsNothing);
      await tocar(tester, find.text('Assinar plano Empresa'));
      expect(find.byType(RegisterScreen), findsOneWidget);
    });
  });

  group('suporte (1.3)', () {
    testWidgets(
      'abre com a saudação, o aviso de que é só exemplo e os atalhos',
      (tester) async {
        await abrir(tester, (_) => const SuporteScreen());

        expect(find.text(SuporteScreen.saudacao), findsOneWidget);
        expect(find.text('Em fase de integração'), findsOneWidget);
        expect(find.text('Ver planos'), findsOneWidget);
        expect(find.text('contato@rotaverde.com'), findsOneWidget);
      },
    );

    testWidgets('a mensagem vai para a conversa e a resposta fixa chega', (
      tester,
    ) async {
      await abrir(tester, (_) => const SuporteScreen());

      await tester.enterText(find.byType(TextField), 'Como vendo plástico?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();

      expect(find.text('Como vendo plástico?'), findsOneWidget);
      expect(
        find.text(SuporteScreen.resposta),
        findsNothing,
        reason: 'ainda não',
      );

      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(SuporteScreen.resposta), findsOneWidget);
      // O campo foi limpo.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    });

    testWidgets('mensagem vazia não envia nada', (tester) async {
      await abrir(tester, (_) => const SuporteScreen());

      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump(const Duration(seconds: 1));

      expect(find.text(SuporteScreen.resposta), findsNothing);
    });

    testWidgets('sair da tela antes da resposta não quebra', (tester) async {
      await abrir(tester, (_) => const SuporteScreen());
      await tester.enterText(find.byType(TextField), 'Oi');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
