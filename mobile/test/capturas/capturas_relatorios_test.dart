import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/relatorios_de_mentira.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas do módulo de relatórios: o resumo do mês, a folha de período, o
/// histórico, uma recolha, o impacto e os estados vazio e de erro (telas 9.1 a
/// 9.4). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> rolarAteofim(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
  }

  ServidorDeMentira servidorCompleto() => ServidorDeMentira()
    ..json('GET coletas', {'data': coletasDeOutubro()})
    ..json('GET coletas/4', {
      ...coletasDeOutubro()[3],
      'comprador': {'nomeCompleto': 'Coop. Recicla Norte'},
      'disponibilidades': [],
    })
    ..json('GET compras/4/transacao', transacaoDeVenda())
    ..json('GET coletas/7', {
      ...coletasDeOutubro()[6],
      'comprador': null,
      'disponibilidades': [],
    });

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('resumo $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirRelatorios(tester, servidorCompleto());
      await foto(tester, '9.1-relatorios-$s');

      await rolarAteofim(tester);
      await foto(tester, '9.1-relatorios-fim-$s');

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Outubro de 2026'));
      await foto(tester, '9.1-periodo-$s');
    }, skip: pular != null);

    testWidgets('histórico $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirRelatorios(tester, servidorCompleto());
      await rolarAteofim(tester);
      await tocar(tester, find.text('Histórico de recolhas'));
      await foto(tester, '9.2-historico-$s');

      await tocar(tester, find.text('Realizadas · 5'));
      await foto(tester, '9.2-historico-realizadas-$s');
    }, skip: pular != null);

    testWidgets('recolha $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirRelatorios(tester, servidorCompleto());
      await rolarAteofim(tester);
      await tocar(tester, find.text('Histórico de recolhas'));
      await tocar(tester, find.text('Filme PEBD'));
      await foto(tester, '9.3-recolha-venda-$s');

      await tocar(tester, find.text('Histórico'));
      await tocar(tester, find.text('Vidro plano'));
      await foto(tester, '9.3-recolha-cancelada-$s');
    }, skip: pular != null);

    testWidgets('impacto $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirRelatorios(tester, servidorCompleto());
      await rolarAteofim(tester);
      await tocar(tester, find.text('Impacto ambiental'));
      await foto(tester, '9.4-impacto-$s');
    }, skip: pular != null);

    testWidgets('vazio e erro $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirRelatorios(
        tester,
        ServidorDeMentira()..json('GET coletas', {
          'data': [
            coletaDoRelatorio(10, finalizadaEm: '2026-08-10T15:00:00.000Z'),
          ],
        }),
      );
      await foto(tester, '9.1-vazio-$s');
    }, skip: pular != null);

    testWidgets('erro $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirRelatorios(
        tester,
        ServidorDeMentira()
          ..erro('GET coletas', 'Servidor fora do ar.', status: 500),
      );
      await foto(tester, '9.1-erro-$s');
    }, skip: pular != null);
  }
}
