import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/core/ui/nav.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/transporte_de_mentira.dart';
import '../../support/vendas_de_mentira.dart' show custodiaDa;

/// A transportadora no aplicativo inteiro, com as abas Fretes e Rota que a casca
/// monta sozinha: aceitar um frete e ver a viagem na rota, na mesma sessão.
void main() {
  setUpAll(cargarFontes);

  http.Response json(Object? corpo, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(corpo)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  testWidgets('a aba escondida não busca; ao voltar a ela, lê de novo', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    var leituras = 0;
    final h = await AppHarness.criar(
      roles: [UserRole.transportadora],
      handler: (request) {
        final rota =
            '${request.method} ${request.url.path.replaceFirst('/api/', '')}';
        if (rota == 'GET transporte/disponiveis') leituras++;
        return switch (rota) {
          'GET transporte/disponiveis' ||
          'GET transporte/minhas-propostas' => json({'data': []}),
          _ => json({'message': 'sem rota: $rota'}, 404),
        };
      },
    );
    addTearDown(h.dispose);
    await tester.pumpWidget(
      h.app(
        abaBuilder: (context, aba, usuario) => aba == AbaId.mapa
            ? const SizedBox.shrink()
            : telaPadraoDaAba(context, aba, usuario),
      ),
    );
    await tester.pumpAndSettle();
    // Cada aba lê uma vez ao abrir, mesmo escondida (é de onde vem o selo).
    expect(leituras, 1);

    // O Mapa está na frente: passa o tempo de várias atualizações e a aba
    // Fretes, escondida, não busca nada.
    await tester.pump(const Duration(seconds: 65));
    expect(leituras, 1);

    // Ao voltar à aba, lê de novo na hora.
    await tester.tap(
      find.descendant(of: find.byType(JTabBar), matching: find.text('Fretes')),
    );
    await tester.pumpAndSettle();
    expect(leituras, 2);

    // À vista, ela volta a se atualizar sozinha.
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(leituras, 3);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('aceita um frete e a viagem aparece na rota, com o selo na aba', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    var aceito = false;
    // A conta do harness é a de id 1.
    final fixo = propostaDeFrete(5, coletaId: 11);
    final aceita = propostaDeFrete(
      5,
      coletaId: 11,
      minha: true,
      status: 'aceita',
      transportadoraId: 1,
      respondidaEm: '2026-10-25T11:00:00.000Z',
    );
    final h = await AppHarness.criar(
      roles: [UserRole.transportadora],
      handler: (request) {
        final rota =
            '${request.method} ${request.url.path.replaceFirst('/api/', '')}';
        return switch (rota) {
          'GET transporte/disponiveis' => json({
            'data': aceito ? [] : [fixo],
          }),
          'GET transporte/minhas-propostas' => json({
            'data': aceito ? [aceita] : [],
          }),
          'PATCH transporte/5/aceitar-fixo' => () {
            aceito = true;
            return json({'message': 'Transporte aceito com sucesso'});
          }(),
          'GET pagamentos/11' => json(custodiaDa(11)),
          // A rota de hoje não tem parada: a viagem é de outro dia.
          'GET rota/minha' => json({'paradas': <Object>[]}),
          _ => json({'message': 'sem rota: $rota'}, 404),
        };
      },
    );
    addTearDown(h.dispose);

    await tester.pumpWidget(
      h.app(
        // O Mapa não é assunto aqui; Fretes e Rota são as telas de verdade.
        abaBuilder: (context, aba, usuario) => aba == AbaId.mapa
            ? const SizedBox.shrink()
            : telaPadraoDaAba(context, aba, usuario),
      ),
    );
    await tester.pumpAndSettle();

    final rotulos = tester
        .widget<JTabBar>(find.byType(JTabBar))
        .items
        .map((i) => i.label)
        .toList();
    expect(rotulos, ['Mapa', 'Fretes', 'Rota', 'Mensagens', 'Mais']);

    Finder seloNaBarra(String n) =>
        find.descendant(of: find.byType(JTabBar), matching: find.text(n));
    // Nenhuma viagem ainda: sem selo.
    expect(seloNaBarra('1'), findsNothing);

    // Fretes: o card aberto.
    await tester.tap(
      find.descendant(of: find.byType(JTabBar), matching: find.text('Fretes')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aparas de PEAD'), findsOneWidget);
    expect(find.text('R\$ 180,00'), findsOneWidget);

    // Aceita, confirma e pede para ver na rota.
    await tester.tap(find.widgetWithText(JButton, 'Ver e aceitar'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(JButton, 'Aceitar frete por R\$ 180,00'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(JButton, 'Aceitar frete'));
    await tester.pumpAndSettle();
    expect(find.text('Frete aceito'), findsOneWidget);

    await tester.tap(find.widgetWithText(JButton, 'Ver na minha rota'));
    await tester.pumpAndSettle();

    // A casca trocou para a aba Rota, já com a viagem e o selo no ícone. A
    // aba abre na rota de hoje; a viagem, de outro dia, vem logo embaixo.
    expect(find.text('Nenhuma parada hoje'), findsOneWidget);
    expect(find.text('VIAGENS EM ABERTO DE OUTROS DIAS'), findsOneWidget);
    expect(find.text('Pronta para sair'), findsOneWidget);
    expect(find.widgetWithText(JButton, 'Iniciar viagem'), findsOneWidget);
    expect(seloNaBarra('1'), findsOneWidget);

    // Desmonta as telas (cancela os temporizadores de atualização).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
