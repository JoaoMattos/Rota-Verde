import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/periodo.dart';

/// A folha para trocar o período do relatório (tela 9.1): os meses que têm
/// recolha, o mês atual e "todo o período". Devolve o escolhido, ou `null` se a
/// pessoa só fechou.
Future<PeriodoDoRelatorio?> mostrarPeriodos(
  BuildContext context, {
  required List<PeriodoDoRelatorio> periodos,
  required PeriodoDoRelatorio atual,
}) {
  return showModalBottomSheet<PeriodoDoRelatorio>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: context.j.dim,
    builder: (ctx) {
      final p = ctx.j;
      final altura = MediaQuery.sizeOf(ctx).height;
      return SafeArea(
        top: false,
        child: JSheetSurface(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: altura * 0.7),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Período',
                          style: AppTypography.displayMedium.copyWith(
                            color: p.fg,
                          ),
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
                      for (final periodo in periodos)
                        JRow(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          title: periodo.rotulo,
                          trailing: periodo == atual
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 22,
                                  color: p.tint,
                                )
                              : null,
                          onTap: () => Navigator.of(ctx).pop(periodo),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
