import 'dart:async';

import 'package:flutter/material.dart';

import 'core/api/api_client.dart';
import 'core/api/endpoints/auth_api.dart';
import 'core/config/env.dart';
import 'core/storage/secure_storage_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/environment_badge.dart';
import 'core/widgets/theme_mode_selector.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/controllers/auth_controller.dart';
import 'features/auth/presentation/screens/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
class RotaVerdeApp extends StatelessWidget {
  const RotaVerdeApp({
    super.key,
    required this.themeController,
    this.authController,
  });

  final ThemeController themeController;
  final AuthController? authController;

  @override
  Widget build(BuildContext context) {
    // `ListenableBuilder` reconstrói só o `MaterialApp` quando o tema muda —
    // é o que faz a troca aparecer na hora, sem reiniciar o aplicativo.
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Rota Verde',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeController.themeMode,
          home: authController == null
              ? TelaDeAndaime(themeController: themeController)
              : AuthGate(
                  controller: authController!,
                  themeController: themeController,
                ),
        );
      },
    );
  }
}

/// A tela vazia que a tarefa #59 pede: prova que o projeto compila, que o
/// tema funciona nos dois modos e que a configuração de ambiente chegou.
///
/// Nenhuma regra de negócio mora aqui. Quando as telas de produto chegarem
/// (#64 em diante), esta sai.
class TelaDeAndaime extends StatelessWidget {
  const TelaDeAndaime({super.key, required this.themeController});

  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    // TUDO que é cor de texto sai daqui, do tema. Nenhum `style:` desta tela
    // aponta para um token de tipografia direto — foi assim que a primeira
    // versão ficou invisível no escuro. Ver `app_typography.dart`.
    final textos = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.eco, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text('Rota Verde', style: textos.titleLarge)),
            const EnvironmentBadge(),
          ],
        ),
        actions: [
          ThemeModeSelector(controller: themeController),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.primaryBackground,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.eco,
                  size: 40,
                  // Fixo de propósito: o círculo tem fundo claro nos dois
                  // temas, então o ícone precisa da cor escura nos dois.
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Rota Verde Mobile',
                style: textos.displayMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Ambiente: ${AppConfig.environmentName}',
                style: textos.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'API: ${AppConfig.apiBaseUrl}',
                style: textos.bodySmall,
                textAlign: TextAlign.center,
              ),
              if (AppConfig.apiUrlFoiSobrescrita) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Endereco vindo de --dart-define=API_URL',
                  style: textos.bodySmall?.copyWith(color: AppColors.warning),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Fundacao e andaime prontos para as proximas tarefas.',
                style: textos.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

