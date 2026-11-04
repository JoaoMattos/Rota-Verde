import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';
import 'support/fontes.dart';

void main() {
  setUpAll(cargarFontes);

  // Teste de fumaça: prova que o aplicativo monta e desenha a primeira tela.
  //
  // O que ele NÃO prova, e vale saber: `find.text` acha o widget
  // independentemente da cor com que ele foi pintado. Foi por isso que a
  // primeira versão do esqueleto passava neste teste com o texto invisível no
  // tema escuro. A legibilidade é conferida em `theme_test.dart`, por
  // contraste medido.
  testWidgets('monta e desenha as boas-vindas', (tester) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();

    expect(find.text('Rota Verde'), findsOneWidget);
    expect(find.text('Resíduo vira negócio'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Criar conta'), findsOneWidget);
    expect(find.text('Ver planos'), findsOneWidget);

    // Selo do ambiente padrão.
    expect(find.text('DEV'), findsOneWidget);
  });
}
