import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/main.dart';

void main() {
  testWidgets('RotaVerdeApp smoke test - inicializa e exibe tela de andaime', (WidgetTester tester) async {
    // Inicializa o app
    await tester.pumpWidget(const RotaVerdeApp());

    // Verifica se os elementos básicos estão presentes
    expect(find.text('Rota Verde'), findsOneWidget);
    expect(find.text('Rota Verde Mobile'), findsOneWidget);
    expect(find.byIcon(Icons.eco), findsNWidgets(2)); // Ícone no AppBar e no centro

    // Verifica se o badge de ambiente padrão (DEV) é exibido
    expect(find.text('DEV'), findsOneWidget);
  });
}
