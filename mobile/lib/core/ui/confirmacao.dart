import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';
import 'nav.dart';

/// Pergunta de confirmação numa folha de vidro, para uma ação que não dá para
/// desfazer. Devolve `true` só se a pessoa confirmar; fechar a folha equivale a
/// continuar.
///
/// Com [destrutiva] (desistir, recusar) o botão de confirmar é vermelho e vem
/// depois de "continuar", que é o verde. Sem ela (confirmar um recebimento) o
/// de confirmar é o verde, em cima, e "continuar" é o cinza.
Future<bool> confirmarEmFolha(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String confirmar,
  required String continuar,
  bool destrutiva = true,
}) async {
  final p = context.j;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: p.dim,
    builder: (ctx) {
      final aceitar = JButton(
        confirmar,
        kind: destrutiva ? JButtonKind.danger : JButtonKind.primary,
        size: JButtonSize.capsule,
        onPressed: () => Navigator.of(ctx).pop(true),
      );
      final voltar = JButton(
        continuar,
        kind: destrutiva ? JButtonKind.primary : JButtonKind.alt,
        size: JButtonSize.capsule,
        onPressed: () => Navigator.of(ctx).pop(false),
      );
      return JSheetSurface(
        child: Padding(
          padding: EdgeInsets.only(
            top: 8,
            bottom: MediaQuery.paddingOf(ctx).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                titulo,
                style: AppTypography.displayMedium.copyWith(color: p.fg),
              ),
              const SizedBox(height: 6),
              Text(
                texto,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
              const SizedBox(height: 18),
              if (destrutiva) ...[
                voltar,
                const SizedBox(height: 8),
                aceitar,
              ] else ...[
                aceitar,
                const SizedBox(height: 8),
                voltar,
              ],
            ],
          ),
        ),
      );
    },
  );
  return ok ?? false;
}
