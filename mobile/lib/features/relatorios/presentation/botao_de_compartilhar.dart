import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import 'folha_de_formato.dart';
import 'relatorios_controller.dart';

/// O botão de compartilhar da barra (telas 9.1, 9.2 e 9.4): pergunta se o
/// relatório sai em PDF ou em planilha (CSV) e o entrega, com o resumo em
/// texto, à folha de compartilhamento do sistema.
///
/// Fica apagado enquanto não há o que compartilhar (carregando, erro ou
/// período sem recolhas).
class BotaoDeCompartilhar extends StatelessWidget {
  const BotaoDeCompartilhar({super.key, required this.controller});

  final RelatoriosController controller;

  Future<void> _compartilhar(BuildContext context) async {
    final servicos = AppScope.of(context);
    final formato = await mostrarFormatosDoRelatorio(context);
    if (formato == null || !context.mounted) return;
    final entregue = await controller.compartilhar(
      servicos.compartilhador,
      formato: formato,
    );
    if (entregue || !context.mounted) return;
    showJToast(
      context,
      title: 'Não foi possível compartilhar',
      text: controller.erroDeAcao,
      tone: JTone.bad,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final pronto =
          controller.estado == EstadoDaLista.pronto &&
          !controller.resumo.vazio &&
          !controller.compartilhando;
      return Opacity(
        opacity: pronto ? 1 : 0.4,
        child: JCircleButton(
          icon: Icons.ios_share_rounded,
          tooltip: 'Compartilhar o relatório',
          onTap: pronto ? () => unawaited(_compartilhar(context)) : null,
        ),
      );
    },
  );
}
