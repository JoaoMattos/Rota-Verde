import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';
import 'nav.dart';

/// Pergunta de confirmação numa folha de vidro, para uma ação que não dá para
/// desfazer (desistir de uma compra, recusar). Devolve `true` só se a pessoa
/// confirmar; fechar a folha equivale a continuar.
Future<bool> confirmarEmFolha(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String confirmar,
  required String continuar,
}) async {
  final p = context.j;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: p.dim,
    builder: (ctx) => JSheetSurface(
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
            Text(texto, style: AppTypography.bodyMedium.copyWith(color: p.fg2)),
            const SizedBox(height: 18),
            JButton(
              continuar,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(height: 8),
            JButton(
              confirmar,
              kind: JButtonKind.danger,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    ),
  );
  return ok ?? false;
}
