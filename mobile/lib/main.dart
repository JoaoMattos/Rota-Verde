import 'package:flutter/material.dart';
import 'core/config/env.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_radius.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_typography.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RotaVerdeApp());
}

/// Ponto de entrada do aplicativo Rota Verde.
class RotaVerdeApp extends StatelessWidget {
  const RotaVerdeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rota Verde',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: const ScaffoldPlaceholder(),
    );
  }
}

/// Tela inicial de andaime (vazia / scaffold), conforme especificação do Card #59.
///
/// Não contém regras de negócio ou telas de produto, servindo como base
/// estável e verificável para as tarefas seguintes.
class ScaffoldPlaceholder extends StatelessWidget {
  const ScaffoldPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final isDev = AppConfig.isDev;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.eco, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            const Text(
              'Rota Verde',
              style: AppTypography.titleLarge,
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: isDev ? AppColors.warningBackground : AppColors.primaryBackground,
                borderRadius: AppRadius.full,
                border: Border.all(
                  color: isDev ? AppColors.warning : AppColors.primary,
                  width: 1,
                ),
              ),
              child: Text(
                AppConfig.currentEnvironment.name.toUpperCase(),
                style: TextStyle(
                  fontSize: 11.0,
                  fontWeight: FontWeight.bold,
                  color: isDev ? AppColors.warningText : AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
      ),
      body: Center(
        child: Padding(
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
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Rota Verde Mobile',
                style: AppTypography.displayMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Ambiente: ${AppConfig.environmentName}',
                style: AppTypography.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'API: ${AppConfig.apiBaseUrl}',
                style: AppTypography.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              const Text(
                'Fundação e andaime prontos para as próximas tarefas.',
                style: AppTypography.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
