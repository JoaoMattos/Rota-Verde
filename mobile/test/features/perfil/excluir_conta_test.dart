import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/fields.dart';
import 'package:rota_verde/features/perfil/presentation/excluir_conta_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fila_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/perfil_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

/// Excluir a conta (tela 11.8): só aparece quando o servidor diz que sabe
/// excluir, pede a senha de novo, e sai da conta só depois que o servidor
/// confirmou.
void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = servidorDoPerfil();
  });

  final botao = find.widgetWithText(JButton, 'Excluir minha conta');

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder campoDaSenha() => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is JTextField && w.label == 'Sua senha',
    ),
    matching: find.byType(TextField),
  );

  /// Abre a tela com o servidor dizendo (ou não) que sabe excluir a conta.
  Future<AppHarness> abrir(
    WidgetTester tester, {
    required bool servidorExclui,
  }) async {
    servidor.json('GET health', {
      'status': 'ok',
      'recursos': {'idempotencia': true, 'exclusaoDeConta': servidorExclui},
    });
    final h = await abrirTelaDoPerfil(
      tester,
      servidor,
      (_, _) => const ExcluirContaScreen(),
    );
    final s = servicosDa<ExcluirContaScreen>(tester);
    await s.conexao.sondar();
    await tester.pumpAndSettle();
    addTearDown(() => encerrarFilaDe(s));
    return h;
  }

  Future<void> preencher(
    WidgetTester tester, {
    String senha = 'Senha123!',
  }) async {
    await tester.enterText(campoDaSenha(), senha);
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Entendo que a exclusão é definitiva'));
  }

  group('o servidor não sabe excluir ainda', () {
    testWidgets(
      'a tela manda pedir por e-mail e não tem botão que não faz nada',
      (tester) async {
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
        await abrir(tester, servidorExclui: false);

        expect(find.text('Por enquanto, pelo e-mail'), findsOneWidget);
        expect(find.text('Peça pelo e-mail.'), findsOneWidget);
        expect(botao, findsNothing);
        expect(campoDaSenha(), findsNothing);

        await tocar(tester, find.text('Pedir a exclusão'));
        expect(copiados, ['contato@rotaverde.com.br']);
        expect(servidor.de('DELETE users/me'), isEmpty);
      },
    );
  });

  group('o servidor sabe excluir', () {
    testWidgets('mostra o que sai, o que pode ficar e pede a senha', (
      tester,
    ) async {
      await abrir(tester, servidorExclui: true);

      expect(find.text('Isso não pode ser desfeito.'), findsOneWidget);
      expect(find.text('O que é apagado'), findsOneWidget);
      expect(find.text('O que pode ficar'), findsOneWidget);
      expect(find.text('Por enquanto, pelo e-mail'), findsNothing);
      expect(campoDaSenha(), findsOneWidget);
    });

    testWidgets('o botão só liga com a senha e a confirmação', (tester) async {
      await abrir(tester, servidorExclui: true);

      bool ligado() => tester.widget<JButton>(botao).onPressed != null;
      expect(ligado(), isFalse);

      await tester.enterText(campoDaSenha(), 'Senha123!');
      await tester.pumpAndSettle();
      expect(ligado(), isFalse, reason: 'falta marcar que entendeu');

      await tocar(tester, find.text('Entendo que a exclusão é definitiva'));
      expect(ligado(), isTrue);

      await tocar(tester, find.text('Entendo que a exclusão é definitiva'));
      expect(ligado(), isFalse, reason: 'desmarcou');
    });

    testWidgets('exclui no servidor e só então sai da conta', (tester) async {
      servidor.rota('DELETE users/me', (_) => http.Response('', 204));
      final h = await abrir(tester, servidorExclui: true);
      expect(h.auth.state.user, isNotNull);

      await preencher(tester);
      await tester.ensureVisible(botao);
      await tester.pumpAndSettle();
      await tester.tap(botao);
      // Depois do sucesso o botão fica girando até a entrada tomar o lugar da
      // tela (aqui não há entrada): não dá para esperar o app "assentar".
      await tester.pump(const Duration(seconds: 1));

      final chamada = servidor.de('DELETE users/me').single;
      expect(chamada.corpo, {'senha': 'Senha123!'});
      expect(h.auth.state.user, isNull, reason: 'saiu da conta');
      expect(find.text('Conta excluída'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('senha errada (403) fica no campo e a conta continua', (
      tester,
    ) async {
      servidor.erro('DELETE users/me', 'Senha incorreta.', status: 403);
      final h = await abrir(tester, servidorExclui: true);

      await preencher(tester, senha: 'errada');
      await tocar(tester, botao);

      expect(find.text('Senha incorreta'), findsOneWidget);
      expect(h.auth.state.user, isNotNull, reason: 'não saiu da conta');
      expect(find.text('Conta excluída'), findsNothing);

      // Digitar de novo limpa o erro.
      await tester.enterText(campoDaSenha(), 'outra');
      await tester.pumpAndSettle();
      expect(find.text('Senha incorreta'), findsNothing);
    });

    testWidgets('operações em andamento (409): mostra a razão do servidor', (
      tester,
    ) async {
      servidor.erro(
        'DELETE users/me',
        'Há entregas em andamento. Conclua antes de excluir a conta.',
        status: 409,
      );
      final h = await abrir(tester, servidorExclui: true);

      await preencher(tester);
      await tocar(tester, botao);

      expect(
        find.text(
          'Há entregas em andamento. Conclua antes de excluir a conta.',
        ),
        findsOneWidget,
      );
      expect(h.auth.state.user, isNotNull);
    });

    testWidgets('sem conexão: avisa, mantém a conta e deixa tentar de novo', (
      tester,
    ) async {
      servidor.rota(
        'DELETE users/me',
        (_) => throw http.ClientException('sem rede'),
      );
      final h = await abrir(tester, servidorExclui: true);

      await preencher(tester);
      await tocar(tester, botao);

      expect(
        find.text('Sem conexão com o servidor. Tente de novo.'),
        findsOneWidget,
      );
      expect(h.auth.state.user, isNotNull);
      expect(tester.widget<JButton>(botao).onPressed, isNotNull);
    });
  });
}
