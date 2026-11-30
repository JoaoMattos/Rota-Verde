import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/negociacao.dart';

/// O histórico de uma negociação (RF29), em ordem de rodada: o número, quem
/// propôs, o valor e a situação de cada uma. Lido de
/// `GET /compras/negociacao/:id/rodadas`, e usado pelos dois lados (o
/// comprador em Comprar, o vendedor em Vender).
///
/// [meuPapel] escreve "Você" nas rodadas da própria pessoa. Enquanto carrega,
/// uma linha de espera; se não carregou, a linha diz que ele não está
/// disponível (o resto da folha segue com o que a lista deu).
class HistoricoDasRodadas extends StatelessWidget {
  const HistoricoDasRodadas({
    super.key,
    required this.carregando,
    required this.historico,
    required this.meuPapel,
    required this.agora,
  });

  final bool carregando;
  final HistoricoDaNegociacao? historico;
  final PapelNaNegociacao meuPapel;
  final DateTime agora;

  String _quem(RodadaDaNegociacao r) {
    if (r.papel == meuPapel) return 'Você';
    final papel = r.papel?.rotulo ?? 'Proposta';
    final nome = r.proponenteNome;
    return nome == null ? papel : '$papel · $nome';
  }

  @override
  Widget build(BuildContext context) {
    final h = historico;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JSheetHeading('Histórico da negociação'),
        JCells(
          solid: true,
          children: [
            if (carregando)
              const JRow(title: 'Carregando as rodadas…')
            else if (h == null || h.rodadas.isEmpty)
              const JRow(
                title: 'Histórico indisponível',
                subtitle: 'Não foi possível ler as rodadas desta negociação.',
              )
            else
              for (final r in h.rodadas)
                JRow(
                  leading: JAvatar(
                    '${r.rodada}',
                    size: 30,
                    kind: r.papel == PapelNaNegociacao.vendedor
                        ? JAvatarKind.azul
                        : JAvatarKind.verde,
                  ),
                  title: _quem(r),
                  subtitle: [
                    situacaoDaRodada(r, agora),
                    if (r.justificativa != null) '“${r.justificativa}”',
                  ].join(' · '),
                  value: brl(r.valorCentavos),
                  valueSub: 'Rodada ${r.rodada} de ${h.maxRodadas}',
                ),
          ],
        ),
      ],
    );
  }
}
