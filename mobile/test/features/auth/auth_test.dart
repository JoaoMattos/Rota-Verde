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
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/storage/secure_storage_service.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/features/auth/data/auth_repository.dart';
import 'package:rota_verde/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rota_verde/features/auth/presentation/screens/boas_vindas_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/login_screen.dart';
import 'package:rota_verde/features/auth/presentation/screens/register_screen.dart';
import 'package:rota_verde/features/auth/presentation/validators.dart';
import 'package:rota_verde/main.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(cargarFontes);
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
    expect(controller.state.sessaoExpirada, isTrue);
    expect(client.token, isNull);
    expect(await storage.getToken(), isNull);
    expect(await storage.getUser(), isNull);
  });

  group('sessão expirada (tela 12.4)', () {
    test('restaurar a sessão guardada e vencida avisa que expirou', () async {
      configure((_) => http.Response('{}', 401));
      await storage.saveToken('vencido');
      await controller.restoreSession();
      expect(controller.state.status, AuthStatus.unauthenticated);
      expect(controller.state.sessaoExpirada, isTrue);
    });

    test('senha errada no login (401) não é sessão expirada', () async {
      configure((request) {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({'message': 'Credenciais inválidas'}),
            401,
          );
        }
        return success(request);
      });
      await controller.login(email: 'ana@example.test', password: 'errada');
      expect(controller.state.status, isNot(AuthStatus.authenticated));
      expect(controller.state.sessaoExpirada, isFalse);
    });

    test('sair pelo botão não é sessão expirada', () async {
      configure(success);
      await controller.login(email: 'ana@example.test', password: 'Senha123!');
      await controller.logout();
      expect(controller.state.status, AuthStatus.unauthenticated);
      expect(controller.state.sessaoExpirada, isFalse);
    });

    test('entrar de novo tira a marca de expirada', () async {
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
      expect(controller.state.sessaoExpirada, isTrue);

      expired = false;
      await controller.login(email: 'ana@example.test', password: 'Senha123!');
      expect(controller.state.status, AuthStatus.authenticated);
      expect(controller.state.sessaoExpirada, isFalse);
    });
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
          // `admin` já é um papel conhecido (painel de administração).
          'roles': ['visitante'],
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
        roles: [UserRole.comprador],
        address: 'Rua A',
        postalCode: '01001000',
        number: '1',
        userType: 'Empresa',
      );
      expect(controller.state.status, AuthStatus.authenticated);
      expect(await storage.getToken(), 'token');
    },
  );

  test('cadastro aceita vários perfis e os dados da empresa', () async {
    configure((request) {
      if (request.url.path.endsWith('/auth/register')) {
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        expect(data['perfis'], ['geradora', 'compradora']);
        expect(data['cnpj'], '12.345.678/0001-99');
        expect(data['razaoSocial'], 'Recicla Norte');
        expect(data.containsKey('cpf'), isFalse);
      }
      return success(request);
    });
    await controller.register(
      name: 'Fernanda',
      email: 'fernanda@example.test',
      password: 'Senha123!',
      roles: [UserRole.gerador, UserRole.comprador, UserRole.gerador],
      address: 'Rua A',
      postalCode: '13015904',
      number: '1',
      userType: 'Empresa',
      cnpj: '12.345.678/0001-99',
      razaoSocial: 'Recicla Norte',
    );
    expect(controller.state.status, AuthStatus.authenticated);
  });

  test('cadastro nunca pede o papel de administrador', () async {
    configure((request) => throw StateError('Não pode chegar ao servidor'));
    await controller.register(
      name: 'Ana',
      email: 'ana@example.test',
      password: 'Senha123!',
      roles: [UserRole.admin],
      address: 'Rua A',
      postalCode: '01001000',
      number: '1',
      userType: 'Empresa',
    );
    expect(controller.state.status, AuthStatus.error);
    expect(controller.state.message, contains('administrador'));
  });

  test(
    'cadastro sem nenhum papel é recusado antes de chamar o servidor',
    () async {
      configure((request) => throw StateError('Não pode chegar ao servidor'));
      await controller.register(
        name: 'Ana',
        email: 'ana@example.test',
        password: 'Senha123!',
        roles: const [],
        address: 'Rua A',
        postalCode: '01001000',
        number: '1',
        userType: 'Empresa',
      );
      expect(controller.state.status, AuthStatus.error);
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

  Widget telaDe(Widget tela, {ThemeData? tema}) => MaterialApp(
    theme: tema ?? AppTheme.lightTheme,
    builder: (context, child) => AppScope(
      services: AppServices.from(controller, ThemeController()),
      child: child!,
    ),
    home: tela,
  );

  testWidgets('login valida obrigatórios e formato de e-mail sem chamar API', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    configure((_) => throw StateError('Formulário inválido não envia'));
    await tester.pumpWidget(telaDe(LoginScreen(controller: controller)));
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Campo obrigatório.'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).first, 'invalido');
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Informe um e-mail válido.'), findsOneWidget);
  });

  testWidgets('login com senha errada mostra o motivo e não entra', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    configure((request) {
      if (request.url.path.endsWith('/auth/login')) {
        return http.Response(
          jsonEncode({'message': 'Credenciais inválidas'}),
          401,
        );
      }
      return success(request);
    });
    await tester.pumpWidget(telaDe(LoginScreen(controller: controller)));
    await tester.enterText(find.byType(TextField).first, 'ana@example.test');
    await tester.enterText(find.byType(TextField).last, 'errada');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(controller.state.status, isNot(AuthStatus.authenticated));
    expect(find.byIcon(Icons.error_rounded), findsOneWidget);
  });

  testWidgets('cadastro: passo 1 exige papel, e o passo 2 confere a senha', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    configure(success);
    await tester.pumpWidget(telaDe(RegisterScreen(controller: controller)));

    // Passo 1 vazio: pede os dados e o papel.
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    expect(find.text('Selecione um papel.'), findsOneWidget);
    expect(find.text('Campo obrigatório.'), findsWidgets);
    expect(find.text('Passo 1 de 2'), findsOneWidget);

    final campos = find.byType(TextField);
    await tester.enterText(campos.at(0), 'Ana Souza');
    await tester.enterText(campos.at(1), '123.456.789-00');
    await tester.enterText(campos.at(2), 'ana@example.test');
    await tester.tap(find.text('Comprador'));
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Passo 2 de 2'), findsOneWidget);

    // Passo 2: senha diferente da confirmação e sem aceite.
    final passo2 = find.byType(TextField);
    await tester.enterText(passo2.at(3), 'Senha123!');
    await tester.enterText(passo2.at(4), 'Outra123!');
    await tester.ensureVisible(find.text('Criar conta'));
    await tester.tap(find.text('Criar conta'));
    await tester.pump();
    expect(find.text('As senhas não coincidem.'), findsOneWidget);
    expect(find.text('Aceite os termos para criar a conta.'), findsOneWidget);
  });

  testWidgets('cadastro mostra os quatro requisitos de senha ao vivo', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    configure(success);
    await tester.pumpWidget(telaDe(RegisterScreen(controller: controller)));
    final campos = find.byType(TextField);
    await tester.enterText(campos.at(0), 'Ana');
    await tester.enterText(campos.at(1), '123');
    await tester.enterText(campos.at(2), 'ana@example.test');
    await tester.tap(find.text('Gerador'));
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(3), 'abc');
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);

    await tester.enterText(find.byType(TextField).at(3), 'Senha123!');
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(4));
  });

  testWidgets('401 derruba as telas privadas e volta às boas-vindas', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(roles: [UserRole.gerador]);
    addTearDown(h.dispose);
    var expirou = false;
    final cliente = ApiClient(
      baseUrl: 'https://example.test/api',
      client: MockClient(
        (request) async => request.url.path.endsWith('/documentos/provedor')
            ? http.Response('{}', 200)
            : expirou
            ? http.Response('{}', 401)
            : request.url.path.endsWith('/users/me')
            ? http.Response(
                jsonEncode(AppHarness.perfil([UserRole.gerador])),
                200,
              )
            : http.Response(
                jsonEncode({
                  'access_token': 'token',
                  'user': AppHarness.perfil([UserRole.gerador]),
                }),
                200,
              ),
      ),
    );
    addTearDown(cliente.close);
    final autenticacao = AuthController(
      AuthRepository(api: AuthApi(cliente), storage: storage, client: cliente),
    );
    addTearDown(autenticacao.dispose);
    await autenticacao.login(email: 'ana@example.test', password: 'Senha123!');
    final tema = ThemeController();
    addTearDown(tema.dispose);

    await tester.pumpWidget(
      RotaVerdeApp(themeController: tema, authController: autenticacao),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurações'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alterar senha'));
    await tester.pumpAndSettle();
    expect(find.text('Senha atual'), findsOneWidget);

    expirou = true;
    await expectLater(
      cliente.get('coletas'),
      throwsA(isA<UnauthorizedException>()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BoasVindasScreen), findsOneWidget);
    expect(find.text('Senha atual'), findsNothing);
    expect(tester.takeException(), isNull);
    // E diz por que a pessoa voltou à entrada (tela 12.4).
    expect(find.text('Sua sessão expirou'), findsOneWidget);

    // O login repete o aviso até a pessoa tentar entrar.
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Sua sessão expirou'), findsOneWidget);
  });

  testWidgets('sair pelo botão volta às boas-vindas sem o aviso de expirada', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    configure(success);
    await controller.login(email: 'ana@example.test', password: 'Senha123!');
    await controller.logout();
    await tester.pumpWidget(telaDe(BoasVindasScreen(controller: controller)));
    expect(find.text('Sua sessão expirou'), findsNothing);
  });

  testWidgets('recuperação informa a limitação real do servidor', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    configure(success);
    await tester.pumpWidget(telaDe(LoginScreen(controller: controller)));
    await tester.tap(find.text('Esqueceu sua senha?'));
    await tester.pumpAndSettle();
    expect(find.text('Recuperar senha'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ana@example.test');
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();

    // Passo 2: o código não é enviado por e-mail, e a tela diz isso.
    expect(find.text('Verificar código'), findsOneWidget);
    expect(find.text('Envio por e-mail pendente'), findsOneWidget);
    expect(find.text(recoveryNotice), findsOneWidget);
  });

  testWidgets('recuperação: código, nova senha e volta ao login', (
    tester,
  ) async {
    usarTelaDeCelular(tester);
    final chamadas = <String>[];
    configure((request) {
      chamadas.add(request.url.path);
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(telaDe(LoginScreen(controller: controller)));
    await tester.tap(find.text('Esqueceu sua senha?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ana@example.test');
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '481203');
    await tester.pump();
    await tester.tap(find.text('Verificar'));
    await tester.pumpAndSettle();
    expect(find.text('Definir nova senha'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Nova123!');
    await tester.pump();
    await tester.tap(find.text('Redefinir senha'));
    await tester.pumpAndSettle();

    expect(chamadas, [
      '/api/auth/forgot-password',
      '/api/auth/verify-code',
      '/api/auth/reset-password',
    ]);
    expect(find.text('Bem-vindo de volta!'), findsOneWidget);
  });
}
