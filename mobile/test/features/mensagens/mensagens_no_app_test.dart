import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';

/// A aba Mensagens no aplicativo inteiro: o selo no ícone, a conversa e a volta.
void main() {
  setUpAll(cargarFontes);

  http.Response json(Object? corpo, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(corpo)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  Finder naBarra(String texto) =>
      find.descendant(of: find.byType(JTabBar), matching: find.text(texto));

  Widget app(AppHarness h) => h.app(
    // O Mapa não é assunto aqui; as outras abas são as telas de verdade.
    abaBuilder: (context, aba, usuario) => aba == AbaId.mapa
        ? const SizedBox.shrink()
        : telaPadraoDaAba(context, aba, usuario),
  );

  testWidgets('o selo da aba some quando a conversa é lida', (tester) async {
    usarTelaDeCelular(tester);
    var lido = false;
    final h = await AppHarness.criar(
      roles: [UserRole.transportadora],
      handler: (request) {
        final rota =
            '${request.method} ${request.url.path.replaceFirst('/api/', '')}';
        return switch (rota) {
          'GET mensagens/conversas' => json({
            'data': [
              conversaJson(
                11,
                papel: 'transportadora',
                ultima: ultimaJson(texto: 'Pode vir às 9h.'),
                naoLidas: lido ? 0 : 2,
              ),
            ],
          }),
          // Abrir a conversa a marca como lida, no servidor.
          'GET mensagens/11' => () {
            lido = true;
            return json(
              aberturaJson([mensagemJson(1, texto: 'Pode vir às 9h.')]),
            );
          }(),
          'GET transporte/disponiveis' ||
          'GET transporte/minhas-propostas' => json({'data': []}),
          _ => json({'message': 'sem rota: $rota'}, 404),
        };
      },
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(app(h));
    await tester.pumpAndSettle();

    // A aba está escondida (o Mapa está na frente), mas o selo já aparece.
    expect(naBarra('2'), findsOneWidget);

    await tester.tap(naBarra('Mensagens'));
    await tester.pumpAndSettle();
    expect(find.text('Plasmar Embalagens'), findsOneWidget);
    expect(find.text('Pode vir às 9h.'), findsOneWidget);

    await tester.tap(find.text('Plasmar Embalagens'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Anexar imagem'), findsOneWidget);

    // Voltar relê a lista: o contador zera e o selo da aba some.
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(naBarra('2'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('escondida lê devagar; ao voltar à aba, lê na hora', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    var leituras = 0;
    final h = await AppHarness.criar(
      roles: [UserRole.transportadora],
      handler: (request) {
        final rota =
            '${request.method} ${request.url.path.replaceFirst('/api/', '')}';
        if (rota == 'GET mensagens/conversas') leituras++;
        return switch (rota) {
          'GET mensagens/conversas' ||
          'GET transporte/disponiveis' ||
          'GET transporte/minhas-propostas' => json({'data': []}),
          _ => json({'message': 'sem rota: $rota'}, 404),
        };
      },
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(app(h));
    await tester.pumpAndSettle();
    expect(leituras, 1);

    // Escondida, a aba não lê a cada 20 segundos: só a cada três ciclos.
    await tester.pump(const Duration(seconds: 25));
    expect(leituras, 1);
    await tester.pump(const Duration(seconds: 40));
    expect(leituras, 2);

    await tester.tap(naBarra('Mensagens'));
    await tester.pumpAndSettle();
    expect(leituras, 3);

    // À vista, volta a ler a cada ciclo.
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(leituras, 4);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
