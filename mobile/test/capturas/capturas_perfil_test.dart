import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/perfil/presentation/aparencia_screen.dart';
import 'package:rota_verde/features/perfil/presentation/conta_screen.dart';
import 'package:rota_verde/features/perfil/presentation/perfil_screen.dart';
import 'package:rota_verde/features/perfil/presentation/privacidade_screen.dart';
import 'package:rota_verde/features/perfil/presentation/sessoes_screen.dart';
import 'package:rota_verde/features/perfil/presentation/sobre_screen.dart';
import 'package:rota_verde/features/shell/screens/configuracoes_screen.dart';

import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/perfil_de_mentira.dart';

/// Capturas do perfil e das configurações (telas 11.1 a 11.9). A 11.6
/// (Notificações) é a do módulo de notificações. Pulado sem `CAPTURAS`.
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

  final conta = contaJson(
    sobre:
        'Cooperativa de catadores de Campinas. Triamos papelão, plásticos e '
        'metais e compramos aparas para reciclagem.',
    certificados: ['ISO 14001'],
  );

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('perfil $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(conta: conta),
        (u, _) => PerfilScreen(usuario: u),
      );
      await foto(tester, '11.1-perfil-$s');

      await tocar(tester, find.text('Editar'));
      await foto(tester, '11.2-editar-perfil-$s');
    }, skip: pular != null);

    testWidgets('perfil incompleto $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(),
        (u, _) => PerfilScreen(usuario: u),
      );
      await foto(tester, '11.1-perfil-incompleto-$s');
    }, skip: pular != null);

    testWidgets('configurações e conta $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(conta: conta),
        (u, tema) => ConfiguracoesScreen(user: u, theme: tema),
      );
      await foto(tester, '11.3-configuracoes-$s');
    }, skip: pular != null);

    testWidgets('conta $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(conta: conta),
        (_, _) => const ContaScreen(),
      );
      await foto(tester, '11.4-conta-$s');

      await tocar(tester, find.text('Alterar senha'));
      await foto(tester, '11.4-alterar-senha-$s');
    }, skip: pular != null);

    testWidgets('aparência $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorDoPerfil(conta: conta)
        ..erro('PATCH preferencias', 'Fora do ar.', status: 500);
      await abrirTelaDoPerfil(
        tester,
        servidor,
        (u, _) => AparenciaScreen(usuario: u),
      );
      await foto(tester, '11.5-aparencia-$s');

      await tocar(tester, find.text('Claro'));
      await foto(tester, '11.5-aparencia-aviso-$s');
    }, skip: pular != null);

    testWidgets('sessões e privacidade $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(),
        (_, _) => const SessoesScreen(),
      );
      await foto(tester, '11.7-sessoes-$s');
    }, skip: pular != null);

    testWidgets('privacidade $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirTelaDoPerfil(
        tester,
        servidorDoPerfil(),
        (_, _) => const PrivacidadeScreen(),
      );
      await foto(tester, '11.8-privacidade-$s');
    }, skip: pular != null);

    testWidgets('sobre o app $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = servidorDoPerfil()
        ..json('GET health', {'status': 'ok', 'database': 'connected'});
      await abrirTelaDoPerfil(tester, servidor, (_, _) => const SobreScreen());
      await foto(tester, '11.9-sobre-$s');
    }, skip: pular != null);
  }
}
