import 'package:flutter/material.dart';

import 'core/config/env.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_radius.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Antes de desenhar qualquer coisa: se o `--dart-define=ENV` veio errado, o
  // aplicativo falha aqui, com a mensagem certa, em vez de subir apontando
  // para o ambiente errado em silêncio.
  AppConfig.validar();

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
      home: const TelaDeAndaime(),
    );
  }
}

/// A tela vazia que a tarefa #59 pede: prova que o projeto compila, que o
/// tema funciona nos dois modos e que a configuração de ambiente chegou.
///
/// Nenhuma regra de negócio mora aqui. Quando as telas de produto chegarem
/// (#64 em diante), esta sai.
class TelaDeAndaime extends StatelessWidget {
  const TelaDeAndaime({super.key});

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
            Expanded(
              child: Text('Rota Verde', style: textos.titleLarge),
            ),
            const _SeloDeAmbiente(),
          ],
        ),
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

/// O selo de ambiente no canto da barra.
///
/// Amarelo fora de produção, verde em produção — e com as cores trocadas
/// conforme o tema, porque `yellow-100` sobre fundo escuro é exatamente o
/// tipo de mancha clara que o tema escuro existe para evitar.
class _SeloDeAmbiente extends StatelessWidget {
  const _SeloDeAmbiente();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final escuro = tema.brightness == Brightness.dark;
    final chamaAtencao = !AppConfig.isPrd;

    final Color fundo;
    final Color borda;
    final Color texto;

    if (chamaAtencao) {
      fundo = escuro
          ? AppColors.warningBackgroundDark
          : AppColors.warningBackground;
      borda = AppColors.warning;
      texto = escuro ? AppColors.warningTextDark : AppColors.warningText;
    } else {
      fundo = escuro
          ? AppColors.primaryDarkContainer
          : AppColors.primaryBackground;
      borda = AppColors.primary;
      texto = escuro ? AppColors.primaryLight : AppColors.primaryDark;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: AppRadius.full,
        border: Border.all(color: borda),
      ),
      child: Text(
        AppConfig.environmentTag,
        style: tema.textTheme.labelSmall?.copyWith(color: texto),
      ),
    );
  }
}
