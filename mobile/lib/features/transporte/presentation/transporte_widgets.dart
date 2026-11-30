import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';

/// O título de uma seção da lista (caixa alta, cinza).
class SecaoDaLista extends StatelessWidget {
  const SecaoDaLista(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
    child: Text(
      texto.toUpperCase(),
      style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
    ),
  );
}

/// Uma linha de card: ícone pequeno e o texto (retirada, data, distância…).
class LinhaDoCartao extends StatelessWidget {
  const LinhaDoCartao(this.icone, this.texto, {super.key});

  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icone, size: 16, color: p.fg3),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            ),
          ),
        ],
      ),
    );
  }
}

/// A distância em linha reta, escrita como estimativa ("≈ 38 km em linha
/// reta"): não é o caminho de carro.
String distanciaEmLinhaReta(double km) => km < 1
    ? '≈ menos de 1 km em linha reta'
    : '≈ ${km.round()} km em linha reta';
