import 'package:flutter/material.dart';

import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';

/// Tela de uma parte do aplicativo que ainda não foi construída.
///
/// Existe para a barra de abas ficar completa e honesta enquanto os módulos
/// chegam um a um: a tela diz o que vem e de qual tarefa do plano. Não finge
/// funcionar.
class EmBreveScreen extends StatelessWidget {
  const EmBreveScreen({
    super.key,
    required this.titulo,
    required this.icone,
    this.descricao,
    this.tarefa,
    this.voltar,
  });

  final String titulo;
  final IconData icone;
  final String? descricao;

  /// Número da tarefa do plano ("#66") que entrega esta tela.
  final String? tarefa;

  /// Texto da seta de voltar; `null` (aba) esconde a seta.
  final String? voltar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return ColoredBox(
      color: p.bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JNavBar(back: voltar),
            JLargeTitle(titulo),
            JEmpty(
              icon: icone,
              title: 'Em construção',
              text:
                  descricao ??
                  'Esta parte do aplicativo ainda está sendo feita'
                      '${tarefa == null ? '' : ' (tarefa $tarefa do plano)'}.',
            ),
          ],
        ),
      ),
    );
  }
}
