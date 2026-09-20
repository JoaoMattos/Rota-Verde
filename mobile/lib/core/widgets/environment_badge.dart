import 'package:flutter/material.dart';
import '../config/env.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// O selo de ambiente no canto da barra.
///
/// Amarelo fora de produção, verde em produção — e com as cores trocadas
/// conforme o tema, porque `yellow-100` sobre fundo escuro é exatamente o
/// tipo de mancha clara que o tema escuro existe para evitar.
class EnvironmentBadge extends StatelessWidget {
  const EnvironmentBadge({super.key});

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
