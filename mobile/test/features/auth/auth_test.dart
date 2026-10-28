import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/api/endpoints/auth_api.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/storage/secure_storage_service.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/features/auth/data/auth_repository.dart';
import 'package:rota_verde/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rota_verde/features/auth/presentation/screens/auth_form.dart';
import 'package:rota_verde/features/auth/presentation/screens/auth_gate.dart';
import 'package:rota_verde/features/auth/presentation/screens/login_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/register_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const profile = {
    'id': 1,
    'nomeCompleto': 'Ana',
    'email': 'ana@example.test',
    'roles': ['gerador'],
  };
  late SecureStorageService storage;
  late ApiClient client;
  late AuthRepository repository;
  late AuthController controller;

  void configure(FutureOr<http.Response> Function(http.Request) handler) {
    client = ApiClient(
      baseUrl: 'https://example.test/api',
      client: MockClient(
        (request) async => request.url.path.endsWith('/documentos/provedor')
            ? http.Response('{}', 200)
            : handler(request),
      ),
    );
    repository = AuthRepository(
      api: AuthApi(client),
      storage: storage,
      client: client,
    );
    controller = AuthController(repository);
    addTearDown(controller.dispose);
    addTearDown(client.close);
  }

  http.Response success(http.Request request) {
    if (request.url.path.endsWith('/users/me')) {
      expect(request.headers['Authorization'], 'Bearer token');
      return http.Response(jsonEncode(profile), 200);
    }
    return http.Response(
      jsonEncode({'access_token': 'token', 'user': profile}),
      200,
    );
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = SecureStorageService(storage: const FlutterSecureStorage());
  });

  test('login armazena token e perfil e mantém papel explícito', () async {
    configure(success);
    await controller.login(email: 'ana@example.test', password: 'Senha123!');
    expect(controller.state.status, AuthStatus.authenticated);
    expect(controller.state.roles, [UserRole.gerador]);
    expect(await storage.getToken(), 'token');
    expect(client.token, 'token');
    expect((await storage.getUser())!.email, 'ana@example.test');
  });

  test(
    'cooperativa entra e restaura os três papéis sem apagar a sessão',
    () async {
      final cooperative = {
        ...profile,
        'roles': ['cooperativa', 'comprador', 'transportadora'],
      };
      configure(
        (request) => http.Response(
          jsonEncode(
            request.url.path.endsWith('/users/me')
                ? cooperative
                : {'access_token': 'token', 'user': cooperative},
          ),
          200,
        ),
      );
      await controller.login(email: 'ana@example.test', password: 'Senha123!');
      expect(controller.state.status, AuthStatus.authenticated);
      await controller.restoreSession();
      expect(controller.state.status, AuthStatus.authenticated);
      expect(controller.state.roles, [
        UserRole.cooperativa,
        UserRole.comprador,
        UserRole.transportadora,
      ]);
      expect(await storage.getToken(), 'token');
      expect((await storage.getUser())!.roles, controller.state.roles);
      expect(client.token, 'token');
    },
  );

  test('restaura sessão validando perfil no servidor', () async {
    configure(success);
    await storage.saveToken('token');
    await controller.restoreSession();
    expect(controller.state.status, AuthStatus.authenticated);
    expect(controller.state.user!.nomeCompleto, 'Ana');
  });

  test('sem token remove perfil antigo e não consulta a API', () async {
    configure((_) => throw StateError('Não deve chamar API'));
    await storage.saveUser(User.fromJson(profile));
    await controller.restoreSession();
    expect(controller.state.status, AuthStatus.unauthenticated);
    expect(await storage.getUser(), isNull);
  });

  test('401 em qualquer endpoint limpa sessão sem recursão', () async {
    var expired = false;
    configure(
      (request) => expired ? http.Response('{}', 401) : success(request),
    );
    await controller.login(email: 'ana@example.test', password: 'Senha123!');
    expired = true;
    await expectLater(
      client.get('coletas'),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(controller.state.status, AuthStatus.unauthenticated);
    expect(client.token, isNull);
    expect(await storage.getToken(), isNull);
    expect(await storage.getUser(), isNull);
  });

  test('restauração com 401 retorna null e apaga credenciais', () async {
    configure((_) => http.Response('{}', 401));
    await storage.saveToken('expirado');
    expect(await repository.restoreSession(), isNull);
    expect(controller.state.status, AuthStatus.unauthenticated);
    expect(await storage.getToken(), isNull);
  });

  test(
    'falha de rede ao restaurar é visível e preserva token para nova tentativa',
    () async {
      configure((_) => throw http.ClientException('offline'));
      await storage.saveToken('token');
      await controller.restoreSession();
      expect(controller.state.status, AuthStatus.error);
      expect(controller.state.message, contains('conexão'));
      expect(await storage.getToken(), 'token');
    },
  );

  for (final roles in [
    null,
    <String>[],
    ['administrador'],
  ]) {
    test('rejeita papel inválido $roles com mensagem explícita', () async {
      configure(
        (_) => http.Response(
          jsonEncode({
            'access_token': 'token',
            'user': {...profile, 'roles': roles},
          }),
          200,
        ),
      );
      await controller.login(email: 'ana@example.test', password: 'Senha123!');
      expect(controller.state.status, AuthStatus.error);
      expect(
        controller.state.message,
        contains('Papel de usuário desconhecido'),
      );
      expect(await storage.getToken(), isNull);
      expect(client.token, isNull);
    });
  }

  test('papel desconhecido no perfil restaurado informa erro', () async {
    configure(
      (_) => http.Response(
        jsonEncode({
          ...profile,
          'roles': ['admin'],
        }),
        200,
      ),
    );
    await storage.saveToken('token');
    await controller.restoreSession();
    expect(controller.state.status, AuthStatus.error);
    expect(controller.state.message, contains('Papel de usuário desconhecido'));
    expect(await storage.getToken(), isNull);
  });

  test('falha no perfil após login remove token parcial', () async {
    configure(
      (request) => request.url.path.endsWith('/users/me')
          ? http.Response('{}', 500)
          : success(request),
    );
    await controller.login(email: 'ana@example.test', password: 'Senha123!');
    expect(controller.state.status, AuthStatus.error);
    expect(await storage.getToken(), isNull);
    expect(client.token, isNull);
  });

  test('logout durante login impede sessão tardia', () async {
    final response = Completer<http.Response>();
    configure((_) => response.future);
    final login = controller.login(
      email: 'ana@example.test',
      password: 'Senha123!',
    );
    await controller.logout();
    response.complete(
      http.Response(
        jsonEncode({'access_token': 'token', 'user': profile}),
        200,
      ),
    );
    await login;
    expect(controller.state.status, AuthStatus.unauthenticated);
    expect(await storage.getToken(), isNull);
    expect(client.token, isNull);
  });

  test(
    'cadastro envia perfil de operação e campos exigidos pelo servidor',
    () async {
      configure((request) {
        if (request.url.path.endsWith('/auth/register')) {
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          expect(data['perfis'], ['compradora']);
          expect(data['endereco'], 'Rua A');
          expect(data['userType'], 'Empresa');
        }
        return success(request);
      });
      await controller.register(
        name: 'Ana',
        email: 'ana@example.test',
        password: 'Senha123!',
        role: UserRole.comprador,
        address: 'Rua A',
        postalCode: '01001000',
        number: '1',
        userType: 'Empresa',
      );
      expect(controller.state.status, AuthStatus.authenticated);
      expect(await storage.getToken(), 'token');
    },
  );

  test('troca e recuperação de senha usam os contratos existentes', () async {
    final paths = <String>[];
    configure((request) {
      paths.add(request.url.path);
      if (request.url.path.endsWith('/auth/senha')) {
        expect(request.method, 'PATCH');
        expect(jsonDecode(request.body), {
          'senhaAtual': 'antiga',
          'novaSenha': 'Nova123!',
        });
      }
      return http.Response('{}', 200);
    });
    await repository.changePassword(
      currentPassword: 'antiga',
      newPassword: 'Nova123!',
    );
    await repository.recoverPassword('ana@example.test');
    await repository.verifyCode(email: 'ana@example.test', code: '123456');
    await repository.resetPassword(
      email: 'ana@example.test',
      code: '123456',
      newPassword: 'Nova123!',
    );
    expect(paths, [
      '/api/auth/senha',
      '/api/auth/forgot-password',
      '/api/auth/verify-code',
      '/api/auth/reset-password',
    ]);
  });

  testWidgets('login valida obrigatórios e formato de email sem chamar API', (
    tester,
  ) async {
    configure((_) => throw StateError('Formulário inválido não envia'));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: LoginScreen(controller: controller),
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();
    expect(find.text('Campo obrigatório.'), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).first, 'invalido');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();
    expect(find.text('Informe um e-mail válido.'), findsOneWidget);
  });

  testWidgets('cadastro exige papel e confirmação de senha', (tester) async {
    configure(success);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: RegisterScreen(controller: controller),
      ),
    );
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(2), 'Senha123!');
    await tester.enterText(fields.at(3), 'Outra123!');
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Criar conta'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Criar conta'));
    await tester.pump();
    expect(find.text('Selecione um papel.'), findsOneWidget);
    expect(find.text('As senhas não coincidem.'), findsOneWidget);
  });

  testWidgets('401 remove rota privada e exibe login', (tester) async {
    var expired = false;
    configure(
      (request) => expired ? http.Response('{}', 401) : success(request),
    );
    await controller.login(email: 'ana@example.test', password: 'Senha123!');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: AuthGate(
          controller: controller,
          themeController: ThemeController(),
        ),
      ),
    );
    final scaffoldState = tester.firstState<ScaffoldState>(
      find.byType(Scaffold),
    );
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meu Perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alterar senha'));
    await tester.pumpAndSettle();
    expect(find.text('Senha atual'), findsOneWidget);
    expired = true;
    await expectLater(
      client.get('coletas'),
      throwsA(isA<UnauthorizedException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Senha atual'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recuperação informa limitação real do servidor', (tester) async {
    configure(success);
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(controller: controller)),
    );
    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();
    expect(find.text(recoveryNotice), findsOneWidget);
  });
}
