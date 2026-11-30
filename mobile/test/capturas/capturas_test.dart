import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/login_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/planos_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/register_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/suporte_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/termos_screen.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';
import 'package:rota_verde/features/shell/models/modos.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';

import '../support/app_harness.dart';
import '../support/capturas.dart';
import '../support/fontes.dart';
import '../support/ofertas.dart';

/// Gera PNGs das telas, com as fontes de verdade, para conferir o desenho sem
/// emulador. Pulado quando `CAPTURAS` não está definida.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  Future<void> tirar(WidgetTester tester, Widget app, String nome) async {
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  for (final escuro in [false, true]) {
    final sufixo = escuro ? 'escuro' : 'claro';

    testWidgets('entrada $sufixo', (tester) async {
      usarTelaDeCelular(tester);
      tester.platformDispatcher.platformBrightnessTestValue = escuro
          ? Brightness.dark
          : Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);

      await tirar(tester, h.app(), '1.1-boas-vindas-$sufixo');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('1.4-entrar-$sufixo.png'),
      );
    }, skip: pular != null);
  }

  testWidgets('telas de entrada em sequência', (tester) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);

    Future<void> mostrar(Widget tela, String nome) async {
      await tester.pumpWidget(h.appCom(tela));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$nome.png'),
      );
    }

    await mostrar(RegisterScreen(controller: h.auth), '1.5-cadastro-dados');
    await tester.tap(find.text('Empresa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comprador'));
    await tester.tap(find.text('Gerador'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('1.5-cadastro-empresa.png'),
    );
    await mostrar(ForgotPasswordScreen(controller: h.auth), '1.7-recuperar');
    await mostrar(PlanosScreen(controller: h.auth), '1.2-planos');
    await mostrar(const SuporteScreen(), '1.3-suporte');
    await mostrar(const TermosScreen(), '1.10-termos');
    await mostrar(LoginScreen(controller: h.auth), '1.4-entrar-vazio');
  }, skip: pular != null);

  Future<void> casca(
    WidgetTester tester,
    List<UserRole> roles,
    String prefixo, {
    bool escuro = false,
  }) async {
    usarTelaDeCelular(tester);
    tester.platformDispatcher.platformBrightnessTestValue = escuro
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final h = await AppHarness.criar(roles: roles);
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$prefixo-mais.png'),
    );
  }

  testWidgets('mais da empresa (claro)', (tester) async {
    await casca(tester, [UserRole.gerador, UserRole.comprador], '2.1-empresa');
  }, skip: pular != null);

  testWidgets('mais da empresa (escuro)', (tester) async {
    await casca(
      tester,
      [UserRole.gerador, UserRole.comprador],
      '2.1-empresa-escuro',
      escuro: true,
    );
  }, skip: pular != null);

  testWidgets('mais da transportadora e atuando como', (tester) async {
    await casca(tester, [
      UserRole.cooperativa,
      UserRole.comprador,
      UserRole.transportadora,
    ], '2.2-cooperativa');
    await tester.tap(find.text('Atuando como'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('2.3-atuando-como.png'),
    );
  }, skip: pular != null);

  testWidgets('abas do administrador', (tester) async {
    await casca(tester, [UserRole.admin], '13.18-admin');
  }, skip: pular != null);

  // --- Mapa e card da oferta (módulos 3 e 4) ---------------------------------
  final ofertas = [
    oferta(id: 1),
    oferta(
      id: 2,
      titulo: 'Filme stretch PEBD',
      preco: 96000,
      quantidade: 'Aprox. 800 kg',
      modelo: 'fixo_negociavel',
      lat: -22.8219,
      lng: -47.2669,
      modalidades: ['terceirizada'],
      frete: 14000,
    ),
    oferta(
      id: 3,
      titulo: 'Papelão OCC',
      categoria: 'papelao',
      preco: 115200,
      quantidade: 'Aprox. 1.800 kg',
      lat: -22.95,
      lng: -47.12,
      geradorId: 3,
      geradorNome: 'Vale Verde Papéis',
      modalidades: ['retirada'],
    ),
    oferta(
      id: 4,
      titulo: 'PET cristal prensado',
      preco: null,
      modelo: 'negociavel',
      quantidade: 'Aprox. 3.000 kg',
      lat: -22.88,
      lng: -47.03,
      geradorId: 5,
      geradorNome: 'EcoPack Indústria',
      modalidades: ['terceirizada'],
    ),
    oferta(
      id: 5,
      titulo: 'Big bag de PP',
      preco: 38000,
      quantidade: 'Aprox. 450 kg',
      lat: -22.90561,
      lng: -47.06082,
      modalidades: ['entrega_gerador'],
    ),
  ];

  Future<AppHarness> abrirMapa(
    WidgetTester tester, {
    bool escuro = false,
    List<UserRole> roles = const [UserRole.comprador, UserRole.gerador],
  }) async {
    usarTelaDeCelular(tester);
    tester.platformDispatcher.platformBrightnessTestValue = escuro
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final h = await AppHarness.criar(roles: roles);
    addTearDown(h.dispose);
    final repo = RepositorioDeMentira(ofertas);
    await tester.pumpWidget(
      h.app(
        abaBuilder: (c, aba, u) => aba == AbaId.mapa
            ? MapaScreen(usuario: u, repositorio: repo)
            : telaPadraoDaAba(c, aba, u),
      ),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Future<void> expandir(WidgetTester tester) async {
    await tester.fling(
      find.text('Buscar material ou empresa').first,
      const Offset(0, -700),
      3000,
    );
    await tester.pumpAndSettle();
  }

  for (final escuro in [false, true]) {
    final s = escuro ? 'escuro' : 'claro';
    testWidgets('mapa $s', (tester) async {
      await abrirMapa(tester, escuro: escuro);
      await foto(tester, '3.1-mapa-$s');
      await expandir(tester);
      await foto(tester, '3.7-mapa-lista-$s');
      await tester.tap(find.text('Aparas de PEAD'));
      await tester.pumpAndSettle();
      await foto(tester, '4.1-card-preco-fixo-$s');
    }, skip: pular != null);
  }

  testWidgets('mapa: card com proposta, só proposta e filtros', (tester) async {
    await abrirMapa(tester);
    await expandir(tester);
    await tester.tap(find.text('Filme stretch PEBD'));
    await tester.pumpAndSettle();
    await foto(tester, '4.2-card-aceita-proposta');
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PET cristal prensado'));
    await tester.pumpAndSettle();
    await foto(tester, '4.2b-card-so-proposta');
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
    await foto(tester, '3.2-filtros');
  }, skip: pular != null);

  testWidgets('mapa: busca e bolha', (tester) async {
    await abrirMapa(tester);
    await tester.tap(find.text('Buscar material ou empresa').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'plast');
    await foto(tester, '3.3-busca');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').first);
    await tester.pumpAndSettle();
    await foto(tester, '3.4-bolha');
  }, skip: pular != null);
}
