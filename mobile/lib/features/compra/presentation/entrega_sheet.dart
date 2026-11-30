import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../../mapa/data/oferta.dart';
import 'entrega_controller.dart';
import 'modalidade_textos.dart';
import 'transporte_na_compra.dart';

/// Como o material chega até a pessoa (tela 4.8).
///
/// Devolve a modalidade que ficou gravada, para quem chamou seguir ao
/// pagamento, ou `null` se a pessoa saiu sem confirmar.
Future<Modalidade?> mostrarEntrega(
  BuildContext context, {
  required Oferta oferta,
}) async {
  final controller = EntregaController(
    oferta: oferta,
    compras: AppScope.of(context).compras,
  );
  final escolhida = await showModalBottomSheet<Modalidade>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _EntregaFolha(controller: controller),
  );
  controller.dispose();
  return escolhida;
}

class _EntregaFolha extends StatelessWidget {
  const _EntregaFolha({required this.controller});

  final EntregaController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: JSheetSurface(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JSheetHeader(
                title: 'Como o material chega?',
                subtitle: c.oferta.titulo,
                onClose: () => Navigator.of(context).pop(),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Anúncio todo num modo novo: a pergunta (ou a frase de
                      // quem transporta) e o total do servidor. Senão, as três
                      // modalidades, como era.
                      if (c.modo case final modo?)
                        TransporteDoCheckout(
                          modo: modo,
                          oferta: c.oferta,
                          escolhida: c.escolhida,
                          onEscolher: c.escolher,
                          previa: c.previa,
                        )
                      else ...[
                        for (final m in Modalidade.values) ...[
                          Opacity(
                            opacity: c.oferecida(m) ? 1 : 0.5,
                            child: JOptionCard(
                              title: tituloDaModalidade(m),
                              subtitle: c.oferecida(m)
                                  ? detalheDaModalidade(m, c.oferta)
                                  : 'O vendedor não oferece esta forma.',
                              selected: c.escolhida == m,
                              onTap: c.oferecida(m)
                                  ? () => c.escolher(m)
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        const SizedBox(height: 4),
                        const JBanner(
                          tone: JTone.info,
                          text:
                              'A entrega aumenta o preço final, como um '
                              'frete. O total, com a taxa da plataforma, '
                              'aparece no pagamento.',
                        ),
                      ],
                      if (c.erro != null) ...[
                        const SizedBox(height: 10),
                        JBanner(tone: JTone.bad, text: c.erro!),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: 8,
                  bottom: MediaQuery.paddingOf(context).bottom + 12,
                ),
                child: JButton(
                  'Confirmar e ir para o pagamento',
                  size: JButtonSize.capsule,
                  loading: c.enviando,
                  onPressed: c.podeConfirmar
                      ? () => unawaited(_confirmar(context))
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmar(BuildContext context) async {
    final navegador = Navigator.of(context);
    final ok = await controller.confirmar();
    if (ok && navegador.mounted) navegador.pop(controller.escolhida);
  }
}
