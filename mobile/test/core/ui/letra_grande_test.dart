import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/lists.dart';
import 'package:rota_verde/features/auth/presentation/screens/login_screen.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';

/// Quem usa a letra do aparelho maior ("texto maior" nos ajustes de
/// acessibilidade) não pode ver tela cortada. Os três pontos que estouravam
/// com a letra a 150 % ficam travados aqui, nos dois tamanhos que mais
/// aparecem (150 % e 200 %). Para varrer o aplicativo todo, rode a suíte com
/// `ESCALA_DE_TEXTO=1.5` (ver `docs/testes.md`).
void main() {
  setUpAll(cargarFontes);

  const escalas = [1.5, 2.0];

  void letra(WidgetTester tester, double escala) {
    tester.platformDispatcher.textScaleFactorTestValue = escala;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final escala in escalas) {
    group('com a letra a ${(escala * 100).round()} %', () {
      testWidgets('linha de lista: o valor comprido quebra e o título fica', (
        tester,
      ) async {
        usarTelaDeCelular(tester);
        letra(tester, escala);
        final h = await AppHarness.criar(entrar: false);
        addTearDown(h.dispose);
        const email = 'ana.souza@empresa-de-reciclagem.example.test';
        await tester.pumpWidget(
          h.appCom(
            const Scaffold(
              body: SafeArea(
                child: JGroup(
                  margin: EdgeInsets.all(16),
                  children: [
                    JRow(title: 'E-mail', value: email, chevron: true),
                    JRow(title: 'Documento', value: '12.345.678/0001-90'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('E-mail'), findsOneWidget);
        // O valor nunca toma mais que a metade da linha.
        expect(
          tester.getSize(find.text(email)).width,
          lessThanOrEqualTo(390 / 2),
        );
      });

      testWidgets('entrar: a pergunta do cadastro cabe na largura', (
        tester,
      ) async {
        usarTelaDeCelular(tester);
        letra(tester, escala);
        final h = await AppHarness.criar(entrar: false);
        addTearDown(h.dispose);
        await tester.pumpWidget(h.appCom(LoginScreen(controller: h.auth)));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Cadastre-se', skipOffstage: false), findsOneWidget);
      });

      testWidgets('mapa: a busca da folha cresce com a letra, sem cortar', (
        tester,
      ) async {
        usarTelaDeCelular(tester);
        letra(tester, escala);
        final h = await AppHarness.criar(entrar: false);
        addTearDown(h.dispose);
        await tester.pumpWidget(
          h.appCom(
            MapaScreen(
              usuario: const User(
                id: 1,
                nomeCompleto: 'Ana Souza',
                email: 'ana@example.test',
                roles: [UserRole.comprador],
                latitude: -22.9056,
                longitude: -47.0608,
              ),
              repositorio: RepositorioDeMentira([oferta(id: 1)]),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Buscar material ou empresa'), findsWidgets);
      });
    });
  }
}
