import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/negociacao.dart';
import '../data/proposta.dart';
import 'compra_sheets.dart';
import 'historico_das_rodadas.dart';
import 'minhas_compras_controller.dart';

/// O que a pessoa fez na folha da negociação, para a lista reagir.
enum RespostaDaNegociacao {
  /// Fechou sem responder.
  nada,

  /// Aceitou a contraproposta: é hora de escolher a data.
  aceitou,

  /// Recusou ou respondeu com outro valor: a lista é relida.
  respondeu,
}

/// A negociação de uma proposta, do lado de quem compra (RF23): o que a pessoa
/// propôs, o que o vendedor sugeriu e o histórico das rodadas. Com a
/// contraproposta aberta, a pessoa aceita, recusa ou manda outro valor (este,
/// só antes da quinta rodada: na última cabe aceitar ou recusar).
///
/// Aceitar tem o mesmo efeito de o vendedor aceitar uma proposta: a pessoa
/// passa a ser a compradora, pelo valor dele, e segue para escolher a data.
Future<RespostaDaNegociacao> mostrarNegociacao(
  BuildContext context, {
  required MinhasComprasController controller,
  required Proposta proposta,
}) async {
  controller.limparErroDeAcao();
  final r = await showModalBottomSheet<RespostaDaNegociacao>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) =>
        _NegociacaoFolha(controller: controller, proposta: proposta),
  );
  return r ?? RespostaDaNegociacao.nada;
}

class _NegociacaoFolha extends StatefulWidget {
  const _NegociacaoFolha({required this.controller, required this.proposta});

  final MinhasComprasController controller;
  final Proposta proposta;

  @override
  State<_NegociacaoFolha> createState() => _NegociacaoFolhaState();
}

class _NegociacaoFolhaState extends State<_NegociacaoFolha> {
  HistoricoDaNegociacao? _historico;
  bool _carregando = false;

  MinhasComprasController get c => widget.controller;
  Proposta get pr => widget.proposta;

  @override
  void initState() {
    super.initState();
    // A primeira rodada sem resposta não tem histórico a mostrar: só a
    // própria proposta, que já está na folha.
    if (pr.temHistorico) unawaited(_carregarHistorico());
  }

  Future<void> _carregarHistorico() async {
    setState(() => _carregando = true);
    final h = await c.carregarRodadas(pr.contraproposta?.id ?? pr.id);
    if (!mounted) return;
    setState(() {
      _historico = h;
      _carregando = false;
    });
  }

  Future<void> _aceitar(RodadaDaNegociacao contra) async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Aceitar a contraproposta?',
      texto:
          'Você passa a ser o comprador por ${brl(contra.valorCentavos)}. Em '
          'seguida escolhe a data da coleta.',
      confirmar: 'Aceitar contraproposta',
      continuar: 'Voltar',
      destrutiva: false,
    );
    if (!sim || !mounted) return;
    final ok = await c.aceitarContraproposta(pr);
    if (ok && mounted) Navigator.of(context).pop(RespostaDaNegociacao.aceitou);
  }

  Future<void> _recusar() async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Recusar a contraproposta?',
      texto: 'O vendedor é avisado e a negociação deste anúncio termina.',
      confirmar: 'Recusar contraproposta',
      continuar: 'Voltar',
    );
    if (!sim || !mounted) return;
    final ok = await c.recusarContraproposta(pr);
    if (!ok || !mounted) return;
    showJToast(
      context,
      title: 'Contraproposta recusada',
      text: 'O vendedor foi avisado.',
      tone: JTone.info,
    );
    Navigator.of(context).pop(RespostaDaNegociacao.respondeu);
  }

  Future<void> _novaProposta(RodadaDaNegociacao contra) async {
    final enviou = await mostrarRespostaComNovaProposta(
      context,
      coletaId: pr.coletaId,
      titulo: pr.titulo,
      contrapropostaId: contra.id,
      sugeridoCentavos: contra.valorCentavos,
      anunciadoCentavos: pr.anunciadoCentavos,
    );
    if (enviou && mounted) {
      Navigator.of(context).pop(RespostaDaNegociacao.respondeu);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) => _corpo(context),
  );

  Widget _corpo(BuildContext context) {
    final p = context.j;
    final agora = c.agora;
    final contra = pr.contraproposta;
    final aberta = pr.contrapropostaAberta(agora);
    // A regra da lista (antes da quinta rodada) decide de saída; se o
    // histórico já chegou e o servidor avaliou a rodada pendente, a palavra
    // dele vale mais.
    final h = _historico;
    final novaProposta =
        pr.podeResponderComNovaProposta(agora) &&
        (h == null || h.pendente == null || h.podeContrapropor);
    final agindo = c.agindoEm != null;
    final prazo = contra?.expiraEm;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: JSheetSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JSheetHeader(
              title: aberta
                  ? 'Contraproposta de ${brl(contra!.valorCentavos)}'
                  : 'Proposta de ${brl(pr.valorCentavos)}',
              subtitle: '${pr.vendedor} · ${pr.titulo}',
              onClose: () => Navigator.of(context).pop(),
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
                        if (pr.anunciadoCentavos != null)
                          JRow(
                            title: 'Anunciado',
                            value: brl(pr.anunciadoCentavos!),
                          ),
                        JRow(
                          title: 'Você propôs',
                          value: brl(pr.valorCentavos),
                        ),
                        if (contra != null)
                          JRow(
                            title: 'O vendedor sugeriu',
                            trailing: Text(
                              brl(contra.valorCentavos),
                              style: AppTypography.titleMedium.copyWith(
                                color: p.tint,
                              ),
                            ),
                          ),
                        JRow(
                          title: 'Rodada',
                          value:
                              '${contra?.rodada ?? pr.rodada} de '
                              '${pr.maxRodadas}',
                        ),
                        if (aberta && prazo != null)
                          JRow(
                            title: 'Responda até',
                            value:
                                '${diaCurto(prazo)} às '
                                '${hora(prazo.hour, prazo.minute)}',
                          ),
                      ],
                    ),
                    if (contra?.justificativa != null) ...[
                      const SizedBox(height: 8),
                      JCells(
                        solid: true,
                        children: [
                          JRow(
                            title: 'Justificativa do vendedor',
                            subtitle: contra!.justificativa,
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (aberta) ...[
                      JBanner(
                        tone: JTone.info,
                        text:
                            'Aceitar fecha a compra por '
                            '${brl(contra!.valorCentavos)}: em seguida você '
                            'escolhe a data da coleta.',
                      ),
                      if (!novaProposta) ...[
                        const SizedBox(height: 8),
                        const JBanner(
                          tone: JTone.neutral,
                          text:
                              'Esta é a última rodada: só dá para aceitar ou '
                              'recusar.',
                        ),
                      ],
                    ] else
                      JBanner(
                        tone: JTone.neutral,
                        text: situacaoDaProposta(pr, agora),
                      ),
                    if (c.erroDeAcao != null) ...[
                      const SizedBox(height: 10),
                      JBanner(tone: JTone.bad, text: c.erroDeAcao!),
                    ],
                    if (pr.temHistorico)
                      HistoricoDasRodadas(
                        carregando: _carregando,
                        historico: _historico,
                        meuPapel: PapelNaNegociacao.comprador,
                        agora: agora,
                      ),
                  ],
                ),
              ),
            ),
            if (aberta)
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
                      'Aceitar ${brl(contra!.valorCentavos)}',
                      size: JButtonSize.capsule,
                      loading: c.agindoEm == contra.id,
                      onPressed: agindo
                          ? null
                          : () => unawaited(_aceitar(contra)),
                    ),
                    if (novaProposta) ...[
                      const SizedBox(height: 8),
                      JButton(
                        'Nova proposta',
                        kind: JButtonKind.tonal,
                        size: JButtonSize.capsule,
                        onPressed: agindo
                            ? null
                            : () => unawaited(_novaProposta(contra)),
                      ),
                    ],
                    const SizedBox(height: 8),
                    JButton(
                      'Recusar',
                      kind: JButtonKind.danger,
                      size: JButtonSize.capsule,
                      onPressed: agindo ? null : () => unawaited(_recusar()),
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
  }
}

/// Onde a negociação de uma proposta está, do lado de quem compra, numa frase.
String situacaoDaProposta(Proposta pr, DateTime agora) {
  final contra = pr.contraproposta;
  if (contra != null) {
    return switch (contra.estadoEm(agora)) {
      StatusProposta.pendente => 'O vendedor sugeriu outro valor.',
      StatusProposta.aceita => 'Você aceitou a contraproposta do vendedor.',
      StatusProposta.recusada => 'Você recusou a contraproposta do vendedor.',
      StatusProposta.expirada =>
        'A contraproposta do vendedor passou do prazo.',
      StatusProposta.contraProposta =>
        'Você respondeu à contraproposta com outro valor.',
    };
  }
  return switch (pr.status) {
    StatusProposta.pendente => 'Aguardando a resposta do vendedor.',
    StatusProposta.aceita => 'O vendedor aceitou a sua proposta.',
    StatusProposta.recusada => 'O vendedor recusou este valor.',
    StatusProposta.expirada => 'A proposta passou do prazo.',
    StatusProposta.contraProposta => 'O vendedor sugeriu outro valor.',
  };
}
