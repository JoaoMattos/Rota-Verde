import 'package:flutter/material.dart';

import '../format/brl.dart';
import '../format/quantidade.dart';
import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// O preço de um lote, com o valor por quilo estimado ao lado.
///
/// **O preço real é o do lote**; o por quilo é uma conta de leitura (preço
/// dividido pelo peso lido da quantidade aproximada), escrita com `≈` e que
/// some quando a quantidade não traz um peso confiável. Decisão do João em
/// 25/10/2026. O valor por quilo **nunca** entra em total, pagamento ou
/// documento: esses mostram só o valor do lote.
class PrecoDoLote extends StatelessWidget {
  const PrecoDoLote({
    super.key,
    required this.centavos,
    this.quantidade,
    this.size = PrecoSize.large,
    this.legenda,
  });

  final int centavos;

  /// Texto livre da quantidade aproximada ("Aprox. 1.200 kg"); `null` não
  /// mostra o por quilo.
  final String? quantidade;
  final PrecoSize size;

  /// Texto ao lado do preço ("preço fixo do lote"), em cinza.
  final String? legenda;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final porKg = textoPorKg(centavos, quantidade);
    final estilo = switch (size) {
      PrecoSize.large => AppTypography.money,
      PrecoSize.medium => AppTypography.moneyMedium,
      PrecoSize.small => AppTypography.total,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                brl(centavos),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: estilo.copyWith(color: p.fg),
              ),
            ),
            if (legenda != null) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  legenda!,
                  style: AppTypography.bodyLarge.copyWith(color: p.fg2),
                ),
              ),
            ],
          ],
        ),
        if (porKg != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${porKg.replaceFirst('/kg', ' por kg')}, estimado pela '
              'quantidade aproximada',
              style: AppTypography.footnote.copyWith(color: p.fg2),
            ),
          ),
      ],
    );
  }
}

enum PrecoSize { large, medium, small }

/// Coluna de preço de uma linha de lista: valor do lote e, embaixo, o por
/// quilo estimado (`≈ R$ 1,85/kg`) e uma legenda ("preço fixo").
class PrecoNaLinha extends StatelessWidget {
  const PrecoNaLinha({
    super.key,
    required this.centavos,
    this.quantidade,
    this.legenda,
    this.comCentavos = false,
  });

  final int centavos;
  final String? quantidade;
  final String? legenda;
  final bool comCentavos;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final porKg = textoPorKg(centavos, quantidade);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          brl(centavos, comCentavos: comCentavos),
          style: AppTypography.callout.copyWith(
            color: p.fg,
            fontVariations: const [FontVariation('wght', 600)],
          ),
        ),
        if (porKg != null)
          Text(porKg, style: AppTypography.pill.copyWith(color: p.fg2)),
        if (legenda != null)
          Text(
            legenda!,
            style: AppTypography.pill.copyWith(
              color: p.fg2,
              fontVariations: const [FontVariation('wght', 400)],
            ),
          ),
      ],
    );
  }
}
