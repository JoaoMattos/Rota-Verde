import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// Pino do mapa: círculo verde de borda branca. Mostra um número (quantas
/// ofertas estão ali) ou um ícone (oferta única); selecionado fica maior, com
/// halo.
class JPin extends StatelessWidget {
  const JPin({
    super.key,
    this.count,
    this.icon,
    this.selected = false,
    this.onTap,
    this.semanticLabel,
  });

  final int? count;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final tamanho = selected ? 48.0 : 38.0;
    final miolo = icon != null
        ? Icon(icon, size: selected ? 24 : 20, color: p.tintInk)
        : Text(
            '${count ?? ''}',
            style: AppTypography.titleMedium.copyWith(
              color: p.tintInk,
              fontSize: selected ? 20 : 16,
              height: 1,
              fontVariations: const [FontVariation('wght', 700)],
            ),
          );
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: tamanho,
          height: tamanho,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.tint,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              if (selected)
                BoxShadow(
                  color: p.tint.withValues(alpha: 0.22),
                  spreadRadius: 7,
                ),
              const BoxShadow(
                color: Color(0x59000000),
                blurRadius: 9,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: miolo,
        ),
      ),
    );
  }
}
