import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/exportacao.dart';

/// A folha que pergunta em que arquivo o relatório sai: PDF ou planilha.
/// Devolve o escolhido, ou `null` se a pessoa só fechou.
Future<FormatoDoRelatorio?> mostrarFormatosDoRelatorio(BuildContext context) {
  return showModalBottomSheet<FormatoDoRelatorio>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: context.j.dim,
    builder: (ctx) {
      final p = ctx.j;
      return SafeArea(
        top: false,
        child: JSheetSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Compartilhar o relatório',
                      style: AppTypography.displayMedium.copyWith(color: p.fg),
                    ),
                  ),
                  JCircleButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Fechar',
                    foreground: p.fg2,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              JCells(
                dividerInset: 16,
                margin: const EdgeInsets.only(bottom: 16),
                children: [
                  for (final formato in FormatoDoRelatorio.values)
                    JRow(
                      title: formato.rotulo,
                      subtitle: formato.descricao,
                      leading: Icon(
                        formato == FormatoDoRelatorio.pdf
                            ? Icons.picture_as_pdf_outlined
                            : Icons.table_chart_outlined,
                        size: 22,
                        color: p.tint,
                      ),
                      chevron: true,
                      onTap: () => Navigator.of(ctx).pop(formato),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
