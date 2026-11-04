import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/proposta_recebida.dart';
import 'minhas_coletas_controller.dart';

/// Decidir uma proposta (tela 6.13): o valor proposto contra o anunciado, a
/// justificativa e quem propôs. Aceitar encerra as outras propostas pendentes
/// do anúncio, e a folha diz isso antes.
///
/// [anunciadoCentavos] vem da lista de anúncios (a rota de propostas não traz o
/// preço). Devolve `true` se a proposta foi aceita ou recusada.
Future<bool> mostrarPropostaRecebida(
  BuildContext context, {
  required MinhasColetasController controller,
  required PropostaRecebida proposta,
  int? anunciadoCentavos,
}) async {
  final decidiu = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _PropostaFolha(
      controller: controller,
      proposta: proposta,
      anunciadoCentavos: anunciadoCentavos,
    ),
  );
  return decidiu ?? false;
}

class _PropostaFolha extends StatelessWidget {
  const _PropostaFolha({
    required this.controller,
    required this.proposta,
    required this.anunciadoCentavos,
  });

  final MinhasColetasController controller;
  final PropostaRecebida proposta;
  final int? anunciadoCentavos;

  Future<void> _aceitar(BuildContext context) async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Aceitar esta proposta?',
      texto:
          '${proposta.proponente} passa a ser o comprador por '
          '${brl(proposta.valorCentavos)}. As demais propostas pendentes deste '
          'anúncio são recusadas, e os outros compradores são avisados.',
      confirmar: 'Aceitar proposta',
      continuar: 'Voltar',
      destrutiva: false,
    );
    if (!sim || !context.mounted) return;
    final ok = await controller.aceitarProposta(proposta);
    if (!context.mounted) return;
    if (ok) {
      showJToast(
        context,
        title: 'Proposta aceita',
        text: 'O comprador foi avisado e vai escolher a data.',
      );
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _recusar(BuildContext context) async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Recusar esta proposta?',
      texto:
          '${proposta.proponente} é avisado e pode enviar uma nova proposta.',
      confirmar: 'Recusar proposta',
      continuar: 'Voltar',
    );
    if (!sim || !context.mounted) return;
    final ok = await controller.recusarProposta(proposta);
    if (!context.mounted) return;
    if (ok) {
      showJToast(
        context,
        title: 'Proposta recusada',
        text: 'O comprador poderá enviar outra.',
        tone: JTone.info,
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final pr = proposta;
    final anunciado = anunciadoCentavos;
    String? diferenca;
    if (anunciado != null && anunciado > 0) {
      final d = pr.valorCentavos - anunciado;
      final pct = (d.abs() * 100 / anunciado).round();
      diferenca = d == 0 ? 'Igual ao anunciado' : '${brl(d)} ($pct%)';
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final agindo = controller.agindoEm == pr.id;
        final responder = pr.podeResponder(controller.agora);
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.92,
          ),
          child: JSheetSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JSheetHeader(
                  title: 'Proposta de ${brl(pr.valorCentavos)}',
                  subtitle: '${pr.proponente} · ${pr.titulo}',
                  onClose: () => Navigator.of(context).pop(false),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 14, bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        JCells(
                          solid: true,
                          children: [
                            if (anunciado != null)
                              JRow(title: 'Anunciado', value: brl(anunciado)),
                            JRow(
                              title: 'Proposta',
                              trailing: Text(
                                brl(pr.valorCentavos),
                                style: AppTypography.titleMedium.copyWith(
                                  color: p.tint,
                                ),
                              ),
                            ),
                            if (diferenca != null)
                              JRow(title: 'Diferença', value: diferenca),
                            if (pr.rodada > 1)
                              JRow(title: 'Rodada', value: '${pr.rodada} de 5'),
                          ],
                        ),
                        if (pr.justificativa != null) ...[
                          const SizedBox(height: 8),
                          JCells(
                            solid: true,
                            children: [
                              JRow(
                                title: 'Justificativa do comprador',
                                subtitle: pr.justificativa,
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (responder)
                          const JBanner(
                            tone: JTone.info,
                            text:
                                'Aceitar esta proposta recusa automaticamente '
                                'as demais propostas pendentes.',
                          )
                        else
                          JBanner(
                            tone: JTone.neutral,
                            text: pr.vencida(controller.agora)
                                ? 'Esta proposta passou do prazo e não pode '
                                      'mais ser respondida.'
                                : 'Esta proposta já foi respondida.',
                          ),
                        if (controller.erroDeAcao != null) ...[
                          const SizedBox(height: 10),
                          JBanner(
                            tone: JTone.bad,
                            text: controller.erroDeAcao!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (responder)
                  Padding(
                    padding: EdgeInsets.only(
                      top: 8,
                      bottom: MediaQuery.paddingOf(context).bottom + 12,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        JButton(
                          'Aceitar proposta',
                          size: JButtonSize.capsule,
                          loading: agindo,
                          onPressed: controller.agindoEm != null
                              ? null
                              : () => unawaited(_aceitar(context)),
                        ),
                        const SizedBox(height: 8),
                        JButton(
                          'Recusar',
                          kind: JButtonKind.danger,
                          size: JButtonSize.capsule,
                          onPressed: controller.agindoEm != null
                              ? null
                              : () => unawaited(_recusar(context)),
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(height: MediaQuery.paddingOf(context).bottom + 12),
              ],
            ),
          ),
        );
      },
    );
  }
}
