import 'package:flutter/material.dart';

import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/nav.dart';

/// Uma folha com o detalhe de uma linha de lista (uma chamada à API, um evento
/// de auditoria): título, subtítulo e o [corpo], que rola se não couber.
Future<void> mostrarDetalheEmFolha(
  BuildContext context, {
  required String titulo,
  required String subtitulo,
  required List<Widget> corpo,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: context.j.dim,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.88,
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: JSheetSurface(
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(ctx).bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: JSheetHeader(
                  title: titulo,
                  subtitle: subtitulo,
                  onClose: () => Navigator.of(ctx).pop(),
                ),
              ),
              const SizedBox(height: 12),
              ...corpo,
            ],
          ),
        ),
      ),
    ),
  );
}
