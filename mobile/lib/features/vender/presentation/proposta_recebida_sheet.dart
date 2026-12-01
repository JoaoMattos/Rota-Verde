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
import '../../compra/data/negociacao.dart';
import '../../compra/data/proposta.dart';
import '../../compra/presentation/compra_sheets.dart';
import '../../compra/presentation/historico_das_rodadas.dart';
import '../data/proposta_recebida.dart';
import 'minhas_coletas_controller.dart';

/// Decidir uma proposta (tela 6.13): o valor proposto contra o anunciado, a
/// justificativa e quem propôs. Aceitar encerra as outras propostas pendentes
/// do anúncio, e a folha diz isso antes.
///
/// Além de aceitar e recusar, o vendedor pode **contrapropor** (RF23): sugerir
/// outro valor, que o comprador aceita, recusa ou responde. A negociação vai
/// até a quinta rodada; na quinta só cabe aceitar ou recusar, e o botão some.
/// Com mais de uma rodada, a folha mostra o histórico, em ordem.
///
/// [anunciadoCentavos] vem da lista de anúncios (a rota de propostas não traz o
/// preço). Devolve `true` se a proposta foi aceita, recusada ou respondida.
Future<bool> mostrarPropostaRecebida(
  BuildContext context, {
  required MinhasColetasController controller,
  required PropostaRecebida proposta,
  int? anunciadoCentavos,
}) async {
  controller.limparErroDeAcao();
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

class _PropostaFolha extends StatefulWidget {
  const _PropostaFolha({
    required this.controller,
    required this.proposta,
    required this.anunciadoCentavos,
  });

  final MinhasColetasController controller;
  final PropostaRecebida proposta;
  final int? anunciadoCentavos;

  @override
  State<_PropostaFolha> createState() => _PropostaFolhaState();
}

class _PropostaFolhaState extends State<_PropostaFolha> {
  HistoricoDaNegociacao? _historico;
  bool _carregando = false;

  MinhasColetasController get controller => widget.controller;
  PropostaRecebida get proposta => widget.proposta;

  @override
  void initState() {
    super.initState();
    // A primeira rodada sem resposta não tem histórico além dela mesma.
    if (proposta.temHistorico) unawaited(_carregarHistorico());
  }

  Future<void> _carregarHistorico() async {
    setState(() => _carregando = true);
    final h = await controller.carregarRodadas(proposta.id);
    if (!mounted) return;
    setState(() {
      _historico = h;
      _carregando = false;
    });
  }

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

  /// O valor da contraproposta, na mesma folha de valor da proposta. A
  /// recusa do servidor (limite de rodadas, proposta já respondida) aparece
  /// nela, sem fechar.
  Future<void> _contrapropor(BuildContext context) async {
    final enviou = await mostrarFolhaDeValor(
      context,
      titulo: 'Contrapropor',
      subtitulo: '${proposta.proponente} · ${proposta.titulo}',
      anunciadoCentavos: widget.anunciadoCentavos,
      referencia: ('Proposta do comprador', proposta.valorCentavos),
      rotuloDoValor: 'Valor que você sugere (R\$)',
      rotuloDoBotao: 'Enviar contraproposta',
      avisoTitulo: 'Contraproposta enviada',
      avisoTexto: 'O comprador tem 48 h para responder.',
      enviar: (valor, justificativa) async {
        final ok = await controller.contrapropor(
          proposta,
          valorCentavos: valor,
          justificativa: justificativa,
        );
        return ok
            ? null
            : (controller.erroDeAcao ??
                  'Não foi possível enviar a contraproposta.');
      },
    );
    if (enviou && context.mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final pr = proposta;
    final anunciado = widget.anunciadoCentavos;
    String? diferenca;
    if (anunciado != null && anunciado > 0) {
      final d = pr.valorCentavos - anunciado;
      final pct = (d.abs() * 100 / anunciado).round();
      diferenca = d == 0 ? 'Igual ao anunciado' : '${brl(d)} ($pct%)';
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final agora = controller.agora;
        final agindo = controller.agindoEm == pr.id;
        final ocupado = controller.agindoEm != null;
        final responder = pr.podeResponder(agora);
        // A regra da lista (antes da quinta rodada) decide de saída; se o
        // histórico já chegou e o servidor avaliou a rodada pendente, a
        // palavra dele vale mais.
        final h = _historico;
        final contrapropor =
            pr.podeContrapropor(agora) &&
            (h == null || h.pendente == null || h.podeContrapropor);
        final contra = pr.contraproposta;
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
                              JRow(
                                title: 'Rodada',
                                value: '${pr.rodada} de ${pr.maxRodadas}',
                              ),
                            if (contra != null)
                              JRow(
                                title: 'Você sugeriu',
                                value: brl(contra.valorCentavos),
                                valueSub: situacaoDaContraproposta(
                                  contra,
                                  agora,
                                ),
                              ),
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
                        if (responder) ...[
                          const JBanner(
                            tone: JTone.info,
                            text:
                                'Aceitar esta proposta recusa automaticamente '
                                'as demais propostas pendentes.',
                          ),
                          if (!contrapropor) ...[
                            const SizedBox(height: 8),
                            const JBanner(
                              tone: JTone.neutral,
                              text:
                                  'Esta é a última rodada da negociação: só '
                                  'dá para aceitar ou recusar.',
                            ),
                          ],
                        ] else
                          JBanner(
                            tone: JTone.neutral,
                            text: pr.vencida(agora)
                                ? 'Esta proposta passou do prazo e não pode '
                                      'mais ser respondida.'
                                : contra != null
                                ? 'Você respondeu esta proposta com outro '
                                      'valor.'
                                : 'Esta proposta já foi respondida.',
                          ),
                        if (controller.erroDeAcao != null) ...[
                          const SizedBox(height: 10),
                          JBanner(
                            tone: JTone.bad,
                            text: controller.erroDeAcao!,
                          ),
                        ],
                        if (pr.temHistorico)
                          HistoricoDasRodadas(
                            carregando: _carregando,
                            historico: _historico,
                            meuPapel: PapelNaNegociacao.vendedor,
                            agora: agora,
                          ),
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
                          onPressed: ocupado
                              ? null
                              : () => unawaited(_aceitar(context)),
                        ),
                        if (contrapropor) ...[
                          const SizedBox(height: 8),
                          JButton(
                            'Contrapropor',
                            kind: JButtonKind.tonal,
                            size: JButtonSize.capsule,
                            onPressed: ocupado
                                ? null
                                : () => unawaited(_contrapropor(context)),
                          ),
                        ],
                        const SizedBox(height: 8),
                        JButton(
                          'Recusar',
                          kind: JButtonKind.danger,
                          size: JButtonSize.capsule,
                          onPressed: ocupado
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

/// Onde está a contraproposta do vendedor, vista por ele, numa frase.
String situacaoDaContraproposta(RodadaDaNegociacao contra, DateTime agora) {
  final prazo = contra.expiraEm;
  return switch (contra.estadoEm(agora)) {
    StatusProposta.pendente =>
      prazo == null
          ? 'Aguardando o comprador'
          : 'Aguardando o comprador até ${diaCurto(prazo)} às '
                '${hora(prazo.hour, prazo.minute)}',
    StatusProposta.aceita => 'O comprador aceitou',
    StatusProposta.recusada => 'O comprador recusou',
    StatusProposta.expirada => 'Passou do prazo sem resposta',
    StatusProposta.contraProposta => 'O comprador respondeu com outro valor',
  };
}
