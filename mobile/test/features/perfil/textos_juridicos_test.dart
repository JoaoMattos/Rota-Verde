import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/auth/presentation/screens/termos_screen.dart';
import 'package:rota_verde/features/perfil/presentation/privacidade_screen.dart';

import '../../support/app_harness.dart';
import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/perfil_de_mentira.dart';

/// Os Termos de Uso e a Política de Privacidade: enquanto o build não traz o
/// endereço público deles, a tela diz que não foram publicados; com o endereço,
/// abre a página no navegador.
void main() {
  setUpAll(cargarFontes);

  const termos = 'https://rotaverde.example/termos';
  const politica = 'https://rotaverde.example/privacidade';

  late AbridorDeMentira abridor;

  setUp(() => abridor = AbridorDeMentira());

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> abrir(WidgetTester tester, TermosScreen Function() tela) async {
    usarTelaDeCelular(tester);
    await abrirTelaDoPerfil(
      tester,
      servidorDoPerfil(),
      (_, _) => tela(),
      abridor: abridor,
    );
  }

  group('termos e privacidade (1.10)', () {
    testWidgets('sem endereço, diz que os textos não foram publicados', (
      tester,
    ) async {
      await abrir(tester, () => const TermosScreen());

      expect(find.text('Textos completos em preparação'), findsOneWidget);
      expect(find.text('Termos de Uso'), findsNothing);
      expect(find.text('Política de Privacidade'), findsNothing);
    });

    testWidgets('com os dois endereços, abre cada página no navegador', (
      tester,
    ) async {
      await abrir(
        tester,
        () => const TermosScreen(urlDosTermos: termos, urlDaPolitica: politica),
      );

      expect(find.text('Textos completos em preparação'), findsNothing);
      await tocar(tester, find.text('Termos de Uso'));
      await tocar(tester, find.text('Política de Privacidade'));

      expect(abridor.abertos.map((u) => u.toString()), [termos, politica]);
    });

    testWidgets(
      'só a política publicada: o outro texto continua "não publicado"',
      (tester) async {
        await abrir(tester, () => const TermosScreen(urlDaPolitica: politica));

        expect(find.text('Política de Privacidade'), findsOneWidget);
        expect(find.text('Termos de Uso'), findsNothing);
        expect(
          find.text('Os Termos de Uso ainda não foram publicados.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a página que não abre é dita, com o endereço', (tester) async {
      abridor.consegue = false;
      await abrir(tester, () => const TermosScreen(urlDaPolitica: politica));

      await tocar(tester, find.text('Política de Privacidade'));

      expect(find.text('Não foi possível abrir a página'), findsOneWidget);
      expect(find.text('Endereço: $politica'), findsOneWidget);
    });
  });

  group('privacidade (11.8)', () {
    Future<void> abrirPrivacidade(
      WidgetTester tester, {
      String termos = '',
      String politica = '',
    }) async {
      usarTelaDeCelular(tester);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(),
        (_, _) =>
            PrivacidadeScreen(urlDosTermos: termos, urlDaPolitica: politica),
        abridor: abridor,
      );
    }

    testWidgets('sem endereço, a linha leva à tela que explica', (
      tester,
    ) async {
      await abrirPrivacidade(tester);

      await tocar(tester, find.text('Política de Privacidade'));

      expect(find.text('Textos completos em preparação'), findsOneWidget);
      expect(abridor.abertos, isEmpty);
    });

    testWidgets('com endereço, a linha abre a página e diz isso', (
      tester,
    ) async {
      await abrirPrivacidade(tester, termos: termos, politica: politica);
      expect(find.text('Abre no navegador'), findsNWidgets(2));

      await tocar(tester, find.text('Política de Privacidade'));

      expect(abridor.abertos.single.toString(), politica);
      expect(find.text('Textos completos em preparação'), findsNothing);
    });
  });
}
