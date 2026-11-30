import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/api/api_client.dart';
import 'core/api/endpoints/auth_api.dart';
import 'core/app_scope.dart';
import 'core/config/env.dart';
import 'core/erro/tratamento_de_erros.dart';
import 'core/storage/secure_storage_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/controllers/auth_controller.dart';
import 'features/auth/presentation/screens/auth_gate.dart';
import 'features/shell/widgets/app_shell.dart';
import 'features/shell/widgets/atualizacao_obrigatoria.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Um trecho de tela que quebra vira um aviso (e não uma caixa cinza), e os
  // erros ficam no registro da memória (tela 12.7).
  instalarTratamentoDeErros();

  // Antes de desenhar qualquer coisa: se o `--dart-define=ENV` veio errado, o
  // aplicativo falha aqui, com a mensagem certa, em vez de subir apontando
  // para o ambiente errado em silêncio.
  AppConfig.validar();

  final themeController = ThemeController();
  await themeController.carregar();

  final client = ApiClient();
  final authController = AuthController(
    AuthRepository(
      api: AuthApi(client),
      storage: SecureStorageService(),
      client: client,
    ),
  );
  unawaited(authController.restoreSession());
  runApp(
    RotaVerdeApp(
      themeController: themeController,
      authController: authController,
    ),
  );
}

/// Ponto de entrada do aplicativo Rota Verde.
class RotaVerdeApp extends StatefulWidget {
  const RotaVerdeApp({
    super.key,
    required this.themeController,
    required this.authController,
    this.abaBuilder,
  });

  final ThemeController themeController;
  final AuthController authController;

  /// Troca a tela de uma aba, para os testes.
  final AbaBuilder? abaBuilder;

  @override
  State<RotaVerdeApp> createState() => _RotaVerdeAppState();
}

class _RotaVerdeAppState extends State<RotaVerdeApp> {
  late final AppServices _servicos = AppServices.from(
    widget.authController,
    widget.themeController,
  );

  @override
  void initState() {
    super.initState();
    // Confere o servidor já na abertura (versão mínima do app, recursos), antes
    // mesmo do login: uma versão velha demais não pode nem entrar.
    unawaited(_servicos.conexao.iniciar());
  }

  @override
  Widget build(BuildContext context) {
    // `ListenableBuilder` reconstrói só o `MaterialApp` quando o tema muda —
    // é o que faz a troca aparecer na hora, sem reiniciar o aplicativo.
    return ListenableBuilder(
      listenable: widget.themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Rota Verde',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: widget.themeController.themeMode,
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => AppScope(
            services: _servicos,
            child: AtualizacaoObrigatoria(child: child!),
          ),
          home: AuthGate(
            controller: widget.authController,
            abaBuilder: widget.abaBuilder,
          ),
        );
      },
    );
  }
}
