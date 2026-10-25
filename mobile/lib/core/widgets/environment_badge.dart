import 'package:flutter/material.dart';

import '../config/env.dart';
import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// O selo de ambiente no canto da barra.
///
/// Âmbar fora de produção, verde em produção. As cores vêm da paleta do tema,
/// então trocam sozinhas entre claro e escuro.
class EnvironmentBadge extends StatelessWidget {
  const EnvironmentBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final chamaAtencao = !AppConfig.isPrd;
    final fundo = chamaAtencao ? p.warnBg : p.tintBg;
    final cor = chamaAtencao ? p.warn : p.tint;

    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Text(
        AppConfig.environmentTag,
        style: AppTypography.pill.copyWith(color: cor),
      ),
    );
  }
}
