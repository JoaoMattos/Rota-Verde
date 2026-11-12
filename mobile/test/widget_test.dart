import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/main.dart';

void main() {
  // Teste de fumaca: prova que o aplicativo monta e desenha.
  //
  // O que ele NAO prova, e vale saber: `find.text` acha o widget
  // independentemente da cor com que ele foi pintado. Foi por isso que a
  // primeira versao deste esqueleto passava neste teste com o texto
  // invisivel no tema escuro. A legibilidade e conferida em
  // `theme_test.dart`, por contraste medido.
  testWidgets('monta e desenha a tela de andaime', (WidgetTester tester) async {
    await tester.pumpWidget(RotaVerdeApp(themeController: ThemeController()));

    expect(find.text('Rota Verde'), findsOneWidget);
    expect(find.text('Rota Verde Mobile'), findsOneWidget);
    expect(find.byIcon(Icons.eco), findsNWidgets(2)); // barra e centro

    // Selo do ambiente padrao.
    expect(find.text('DEV'), findsOneWidget);
  });

  testWidgets('mostra o endereco da API em que foi compilado', (tester) async {
    // A tela existe para responder "com qual servidor este aparelho fala?".
    // Sem isso, descobrir que um teste de campo rodou contra o ambiente
    // errado custa uma tarde.
    await tester.pumpWidget(RotaVerdeApp(themeController: ThemeController()));
    expect(
      find.textContaining('rota-verde-api.onrender.com'),
      findsOneWidget,
    );
  });
}
