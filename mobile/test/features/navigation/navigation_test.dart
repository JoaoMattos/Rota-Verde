import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';
import 'package:rota_verde/core/api/endpoints/auth_api.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/storage/secure_storage_service.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/features/auth/data/auth_repository.dart';
import 'package:rota_verde/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rota_verde/features/navigation/controllers/navigation_controller.dart';
import 'package:rota_verde/features/navigation/models/nav_destination.dart';
import 'package:rota_verde/features/navigation/widgets/navigation_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // O papel ativo e lembrado entre aberturas em SharedPreferences. Cada teste
  // comeca sem escolha salva, a menos que diga o contrario.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Cria um `AuthController` já autenticado com [role], usando o mesmo
  /// mecanismo de `AuthState.authenticated` (ver `auth_test.dart`): sem
  /// atalho por trás das costas do controlador real.
  Future<AuthController> autenticarComPapel(
    UserRole role, {
    List<UserRole>? roles,
  }) async {
    FlutterSecureStorage.setMockInitialValues({});
    final profile = {
      'id': 1,
      'nomeCompleto': 'Ana',
      'email': 'ana@example.test',
      'roles': (roles ?? [role]).map((role) => role.name).toList(),
    };
    final client = ApiClient(
      baseUrl: 'https://example.test/api',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/users/me')) {
          return http.Response(jsonEncode(profile), 200);
        }
        return http.Response(
          jsonEncode({'access_token': 'token', 'user': profile}),
          200,
        );
      }),
    );
    final controller = AuthController(
      AuthRepository(
        api: AuthApi(client),
        storage: SecureStorageService(storage: const FlutterSecureStorage()),
        client: client,
      ),
    );
    await controller.login(email: 'ana@example.test', password: 'Senha123!');
    expect(controller.state.status, AuthStatus.authenticated);
    return controller;
  }

  Widget shellPara(AuthController controller) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: NavigationShell(
        user: controller.state.user!,
        roles: controller.state.roles,
        themeController: ThemeController(),
        authController: controller,
      ),
    );
  }

  List<String> rotulosDaBarra(WidgetTester tester) {
    return tester
        .widgetList<NavigationDestination>(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.byType(NavigationDestination),
          ),
        )
        .map((destino) => destino.label)
        .toList();
  }

  group('destinos por papel', () {
    test('todo destino da barra e da gaveta respeita o papel', () {
      for (final role in UserRole.values) {
        final bottom = NavCatalog.bottomDestinationsFor(role);
        expect(bottom.length, inInclusiveRange(2, 5));
        for (final destination in [
          ...bottom,
          ...NavCatalog.drawerDestinations,
        ]) {
          expect(destination.allowsRole(role), isTrue);
        }
      }
      expect(NavCatalog.bottomDestinationsFor(UserRole.cooperativa), [
        NavCatalog.dashboard,
        NavCatalog.mais,
      ]);
    });

    testWidgets(
      'cooperativa acessa todos os papéis sem ganhar ações de gerador',
      (tester) async {
        final controller = await autenticarComPapel(
          UserRole.cooperativa,
          roles: [
            UserRole.cooperativa,
            UserRole.comprador,
            UserRole.transportadora,
          ],
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(shellPara(controller));
        await tester.pumpAndSettle();
        // Antes abria em `cooperativa`, com a barra so de Inicio e Mais, e a
        // pessoa tinha de descobrir o seletor para trabalhar.
        expect(rotulosDaBarra(tester), [
          'Início',
          'Mapa de Resíduos',
          'Minhas Compras',
          'Propostas Enviadas',
          'Mais',
        ]);
        expect(find.text('Atuando como: '), findsOneWidget);

        Future<void> escolher(String label) async {
          await tester.tap(find.byType(DropdownButton<UserRole>));
          await tester.pumpAndSettle();
          await tester.tap(find.text(label).last);
          await tester.pumpAndSettle();
        }

        await escolher('Comprador');
        expect(rotulosDaBarra(tester), [
          'Início',
          'Mapa de Resíduos',
          'Minhas Compras',
          'Propostas Enviadas',
          'Mais',
        ]);
        await tester.tap(find.text('Minhas Compras'));
        await tester.pumpAndSettle();
        await escolher('Transportadora');
        expect(rotulosDaBarra(tester), [
          'Início',
          'Fretes Disponíveis',
          'Minhas Propostas',
          'Minhas Rotas',
          'Mais',
        ]);
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
        expect(
          tester
              .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
              .canPop,
          isTrue,
        );
        expect(find.text('Cadastrar Resíduo'), findsNothing);

        // `cooperativa` nao e oferecida no seletor: levaria de volta a uma
        // barra sem telas de trabalho.
        await tester.tap(find.byType(DropdownButton<UserRole>));
        await tester.pumpAndSettle();
        expect(find.text('Cooperativa'), findsNothing);
        await tester.tap(find.text('Transportadora').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a escolha de papel e lembrada na proxima abertura', (
      tester,
    ) async {
      final controller = await autenticarComPapel(
        UserRole.cooperativa,
        roles: [
          UserRole.cooperativa,
          UserRole.comprador,
          UserRole.transportadora,
        ],
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(shellPara(controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transportadora').last);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('navegacao.papel_ativo.1'), 'transportadora');

      // Reabre o app do zero: a casca nova le a escolha salva.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(shellPara(controller));
      await tester.pumpAndSettle();
      expect(rotulosDaBarra(tester), [
        'Início',
        'Fretes Disponíveis',
        'Minhas Propostas',
        'Minhas Rotas',
        'Mais',
      ]);
    });

    testWidgets('papel salvo que a conta nao tem mais e ignorado', (
      tester,
    ) async {
      // O servidor manda nos papeis. Uma preferencia antiga nao pode
      // ressuscitar um papel retirado.
      SharedPreferences.setMockInitialValues({
        'navegacao.papel_ativo.1': 'gerador',
      });
      final controller = await autenticarComPapel(
        UserRole.cooperativa,
        roles: [
          UserRole.cooperativa,
          UserRole.comprador,
          UserRole.transportadora,
        ],
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(shellPara(controller));
      await tester.pumpAndSettle();
      expect(find.text('Cadastrar Resíduo'), findsNothing);
      expect(rotulosDaBarra(tester).contains('Minhas Compras'), isTrue);
    });

    testWidgets('mudança de papéis remove destino e histórico anteriores', (
      tester,
    ) async {
      final controller = await autenticarComPapel(UserRole.transportadora);
      addTearDown(controller.dispose);
      final theme = ThemeController();
      addTearDown(theme.dispose);
      Widget build(List<UserRole> roles) => MaterialApp(
        home: NavigationShell(
          user: controller.state.user!,
          roles: roles,
          themeController: theme,
          authController: controller,
        ),
      );
      await tester.pumpWidget(build([UserRole.transportadora]));
      await tester.tap(find.text('Minhas Rotas'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(build([UserRole.cooperativa]));
      await tester.pumpAndSettle();
      expect(rotulosDaBarra(tester), ['Início', 'Mais']);
      expect(find.text('Minhas Rotas'), findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('gerador vê só os destinos do papel gerador', (tester) async {
      final controller = await autenticarComPapel(UserRole.gerador);
      addTearDown(controller.dispose);
      await tester.pumpWidget(shellPara(controller));
      await tester.pumpAndSettle();

      expect(rotulosDaBarra(tester), [
        'Início',
        'Cadastrar Resíduo',
        'Propostas Recebidas',
        'Minhas Coletas',
        'Mais',
      ]);
    });

    testWidgets('comprador vê só os destinos do papel comprador', (
      tester,
    ) async {
      final controller = await autenticarComPapel(UserRole.comprador);
      addTearDown(controller.dispose);
      await tester.pumpWidget(shellPara(controller));
      await tester.pumpAndSettle();

      expect(rotulosDaBarra(tester), [
        'Início',
        'Mapa de Resíduos',
        'Minhas Compras',
        'Propostas Enviadas',
        'Mais',
      ]);
    });

    testWidgets('transportadora vê só os destinos do papel transportadora', (
      tester,
    ) async {
      final controller = await autenticarComPapel(UserRole.transportadora);
      addTearDown(controller.dispose);
      await tester.pumpWidget(shellPara(controller));
      await tester.pumpAndSettle();

      expect(rotulosDaBarra(tester), [
        'Início',
        'Fretes Disponíveis',
        'Minhas Propostas',
        'Minhas Rotas',
        'Mais',
      ]);
    });
  });

  testWidgets('IndexedStack preserva o estado da aba ao trocar de aba', (
    tester,
  ) async {
    final controller = await autenticarComPapel(UserRole.gerador);
    addTearDown(controller.dispose);
    await tester.pumpWidget(shellPara(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Incrementar'));
    await tester.pump();
    expect(find.text('Contador: 1'), findsOneWidget);

    await tester.tap(find.text('Minhas Coletas'));
    await tester.pumpAndSettle();
    expect(find.text('Contador: 1'), findsNothing);

    await tester.tap(find.text('Início'));
    await tester.pumpAndSettle();
    expect(find.text('Contador: 1'), findsOneWidget);
  });

  testWidgets('PopScope volta para a aba anterior antes de fechar o app', (
    tester,
  ) async {
    final controller = await autenticarComPapel(UserRole.gerador);
    addTearDown(controller.dispose);
    await tester.pumpWidget(shellPara(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Minhas Coletas'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Minhas Coletas'), findsOneWidget);

    final popScopeFinder = find.byWidgetPredicate((w) => w is PopScope);
    expect(popScopeFinder, findsOneWidget);
    final popScope = tester.widget(popScopeFinder) as dynamic;
    expect(popScope.canPop, isFalse);

    final context = tester.element(find.byType(NavigationBar));
    final pop = await Navigator.maybePop<void>(context);
    await tester.pumpAndSettle();

    expect(pop, isTrue);
    expect(find.widgetWithText(AppBar, 'Início'), findsOneWidget);
  });

  test('ciclo de vida pausa e retoma o sinalizador de polling', () {
    final controller = NavigationController();
    addTearDown(controller.dispose);
    expect(controller.pollingPaused, isFalse);

    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(controller.pollingPaused, isTrue);

    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(controller.pollingPaused, isFalse);
  });

  testWidgets('Drawer contém os itens comuns aos três papéis', (tester) async {
    final controller = await autenticarComPapel(UserRole.comprador);
    addTearDown(controller.dispose);
    await tester.pumpWidget(shellPara(controller));
    await tester.pumpAndSettle();

    final scaffoldState = tester.firstState<ScaffoldState>(
      find.byType(Scaffold),
    );
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('Mensagens'), findsOneWidget);
    expect(find.text('Relatórios'), findsOneWidget);
    expect(find.text('Meu Perfil'), findsOneWidget);
    expect(find.text('Tema'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);
  });
}
