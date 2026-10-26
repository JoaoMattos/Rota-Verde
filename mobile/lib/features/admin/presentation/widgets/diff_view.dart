import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../data/auditoria.dart';

/// O antes e o depois de um evento da trilha, com o que mudou marcado. Os
/// valores entram como **texto** (o user-agent e o e-mail digitado vêm de quem
/// controla o cliente). A linha que mudou leva "−" (saiu) ou "+" (entrou), de
/// modo que a cor nunca é a única pista.
class DiffView extends StatelessWidget {
  const DiffView(this.diff, {super.key});

  final DiffDeAuditoria diff;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    if (diff.vazio) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Este evento não guardou dados de antes e depois.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(color: p.fg2),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Coluna(
          titulo: 'Antes',
          linhas: diff.antes,
          sinal: '−',
          fundo: p.badBg,
          cor: p.bad,
        ),
        const SizedBox(height: 10),
        _Coluna(
          titulo: 'Depois',
          linhas: diff.depois,
          sinal: '+',
          fundo: p.tintBg,
          cor: p.tint,
        ),
      ],
    );
  }
}

class _Coluna extends StatelessWidget {
  const _Coluna({
    required this.titulo,
    required this.linhas,
    required this.sinal,
    required this.fundo,
    required this.cor,
  });

  final String titulo;
  final List<LinhaDoDiff> linhas;
  final String sinal;
  final Color fundo;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo.toUpperCase(),
          style: AppTypography.labelSmall.copyWith(color: p.fg2),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: p.fill,
            borderRadius: BorderRadius.circular(10),
          ),
          child: linhas.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    '—',
                    style: AppTypography.mono.copyWith(color: p.fg2),
                  ),
                )
              : Column(
                  children: [
                    for (final l in linhas)
                      Container(
                        width: double.infinity,
                        color: l.mudou ? fundo : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        child: SelectableText(
                          '${l.mudou ? '$sinal ' : '  '}"${l.chave}": ${l.valor}',
                          style: AppTypography.mono.copyWith(
                            color: l.mudou ? cor : p.fg,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
