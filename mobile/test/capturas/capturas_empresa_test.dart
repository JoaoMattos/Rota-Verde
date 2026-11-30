import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/capturas.dart';
import '../support/empresa_de_mentira.dart';
import '../support/fontes.dart';
import '../support/ofertas.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas da ficha da empresa (3.5) e do perfil completo (3.6). Pulado sem
/// `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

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

  for (final escuro in [false, true]) {
    final s = escuro ? 'escuro' : 'claro';
    testWidgets('ficha e perfil completo $s', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = escuro
          ? Brightness.dark
          : Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final servidor = ServidorDeMentira()
        ..json('GET users/2/profile', perfilPublicoJson());
      await abrirMapaComEmpresa(tester, servidor, [
        oferta(id: 1),
        oferta(
          id: 2,
          titulo: 'Big bag de PP',
          preco: 38000,
          lat: -22.91,
          lng: -47.07,
          quantidade: 'Aprox. 600 kg',
        ),
        oferta(
          id: 3,
          titulo: 'Papelão OCC',
          categoria: 'papel',
          preco: 52000,
          lat: -22.92,
          lng: -47.08,
          quantidade: 'Aprox. 900 kg',
        ),
      ]);
      await tester.fling(
        find.text('Buscar material ou empresa').first,
        const Offset(0, -700),
        3000,
      );
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Aparas de PEAD').first);
      await foto(tester, '3.5-card-com-empresa-$s');
      await tocar(tester, find.text('Ver empresa'));
      await foto(tester, '3.5-ficha-da-empresa-$s');
      await tocar(tester, find.text('Ver perfil completo'));
      await foto(tester, '3.6-perfil-completo-$s');
      tester.view.physicalSize = const Size(1170, 4200);
      await foto(tester, '3.6-perfil-completo-inteiro-$s');
    }, skip: pular != null);
  }
}
