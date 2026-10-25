import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';
import 'package:rota_verde/core/api/endpoints/auth_api.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/storage/secure_storage_service.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/features/auth/data/auth_repository.dart';
import 'package:rota_verde/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rota_verde/features/shell/widgets/app_shell.dart';
import 'package:rota_verde/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Um aplicativo inteiro montado com servidor de mentira, para os testes de
/// tela. O servidor responde ao acordar (`/documentos/provedor`), ao perfil
/// (`/users/me`) e ao login; qualquer outra rota cai em [handler].
class AppHarness {
  AppHarness._(this.client, this.auth, this.theme);

  final ApiClient client;
  final AuthController auth;
  final ThemeController theme;

  static Map<String, Object?> perfil(
    List<UserRole> roles, {
    int id = 1,
    String nome = 'Ana Souza',
  }) => {
    'id': id,
    'nomeCompleto': nome,
    'email': 'ana@example.test',
    'roles': roles.map((r) => r.name).toList(),
    // Campinas: o endereço do cadastro, ponto de referência das distâncias.
    'latitude': -22.9056,
    'longitude': -47.0608,
  };

  /// Cria o harness. [roles] é o papel da conta que entra (ou `null` para um
  /// servidor em que ninguém está logado).
  static Future<AppHarness> criar({
    List<UserRole>? roles,
    FutureOr<http.Response> Function(http.Request request)? handler,
    bool entrar = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final perfilJson = perfil(roles ?? [UserRole.gerador]);
    final client = ApiClient(
      baseUrl: 'https://example.test/api',
      client: MockClient((request) async {
        final caminho = request.url.path;
        if (caminho.endsWith('/documentos/provedor')) {
          return http.Response('{}', 200);
        }
        // Um [handler] do teste manda em tudo, menos em acordar o servidor.
        if (handler != null && !entrar) return handler(request);
        if (caminho.endsWith('/users/me')) {
          return http.Response(jsonEncode(perfilJson), 200);
        }
        if (caminho.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({'access_token': 'token', 'user': perfilJson}),
            200,
          );
        }
        if (handler != null) return handler(request);
        return http.Response('{}', 200);
      }),
    );
    final auth = AuthController(
      AuthRepository(
        api: AuthApi(client),
        storage: SecureStorageService(storage: const FlutterSecureStorage()),
        client: client,
      ),
    );
    final theme = ThemeController();
    final h = AppHarness._(client, auth, theme);
    if (entrar && roles != null) {
      await auth.login(email: 'ana@example.test', password: 'Senha123!');
      expect(auth.state.status, AuthStatus.authenticated);
    } else {
      await auth.restoreSession();
    }
    return h;
  }

  Widget app({AbaBuilder? abaBuilder}) => RotaVerdeApp(
    themeController: theme,
    authController: auth,
    abaBuilder: abaBuilder,
  );

  /// Uma tela solta dentro do tema e do escopo do aplicativo, sem a pilha de
  /// entrada nem a casca. Para testar ou capturar uma tela isolada.
  ///
  /// [servicos] troca os serviços (por exemplo, para falar com um
  /// `ServidorDeMentira` que registra as chamadas).
  Widget appCom(Widget tela, {AppServices? servicos}) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    builder: (context, child) => AppScope(
      services: servicos ?? AppServices.from(auth, theme),
      child: child!,
    ),
    home: tela,
  );

  void dispose() {
    auth.dispose();
    theme.dispose();
    client.close();
  }
}

/// Dá à tela de teste o tamanho de um iPhone (390 × 844 pt), para os layouts
/// serem medidos na largura para a qual foram desenhados.
void usarTelaDeCelular(WidgetTester tester, {double largura = 390}) {
  tester.view.physicalSize = Size(largura * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
