import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/dinheiro.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/frete.dart';
import 'fretes_controller.dart';

/// Enviar (ou atualizar) a proposta de frete num leilão (tela 7.4): o valor, o
/// prazo e uma observação. O comprador decide se aceita.
///
/// O app não mostra o que sobra depois da taxa de transporte: essa conta é do
/// servidor, e inventá-la aqui criaria uma segunda verdade, livre para divergir
/// da que ele paga. A folha diz em palavras que a taxa sai no repasse.
///
/// Devolve `true` se a proposta foi enviada.
Future<bool> mostrarPropostaDeFrete(
  BuildContext context, {
  required FretesController controller,
  required FreteDaTransportadora frete,
  required int usuarioId,
}) async {
  controller.limparErroDeAcao();
  final enviou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _PropostaDeFreteFolha(
      controller: controller,
      frete: frete,
      usuarioId: usuarioId,
    ),
  );
  return enviou ?? false;
}

class _PropostaDeFreteFolha extends StatefulWidget {
  const _PropostaDeFreteFolha({
    required this.controller,
    required this.frete,
    required this.usuarioId,
  });

  final FretesController controller;
  final FreteDaTransportadora frete;
  final int usuarioId;

  @override
  State<_PropostaDeFreteFolha> createState() => _PropostaDeFreteFolhaState();
}

class _PropostaDeFreteFolhaState extends State<_PropostaDeFreteFolha> {
  late final TextEditingController _valor;
  late final TextEditingController _prazo;
  late final TextEditingController _observacoes;
  String? _erroDoValor;

  FretesController get c => widget.controller;
  FreteDaTransportadora get f => widget.frete;
  bool get _atualizando => f.jaProposto(widget.usuarioId);

  @override
  void initState() {
    super.initState();
    _valor = TextEditingController(
      text: _atualizando && f.propostoCentavos != null
          ? reaisSemSimbolo(f.propostoCentavos!)
          : '',
    );
    _prazo = TextEditingController(text: _atualizando ? (f.prazo ?? '') : '');
    _observacoes = TextEditingController(
      text: _atualizando ? (f.observacoes ?? '') : '',
    );
  }

  @override
  void dispose() {
    _valor.dispose();
    _prazo.dispose();
    _observacoes.dispose();
    super.dispose();
  }

  int? get _centavos => centavosDoTexto(_valor.text);

  Future<void> _enviar() async {
    final centavos = _centavos;
    if (centavos == null || centavos <= 0) {
      setState(
        () => _erroDoValor = 'Informe um valor de frete maior que zero.',
      );
      return;
    }
    final prazo = _prazo.text.trim();
    final observacoes = _observacoes.text.trim();
    final ok = await c.propor(
      f,
      valorCentavos: centavos,
      prazo: prazo.isEmpty ? null : prazo,
      observacoes: observacoes.isEmpty ? null : observacoes,
    );
    if (!mounted || !ok) return;
    showJToast(
      context,
      title: _atualizando ? 'Proposta atualizada' : 'Proposta enviada',
      text: 'O comprador foi avisado e decide se aceita o valor.',
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: JSheetSurface(
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) {
              final agindo = c.agindoEm == f.id;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JSheetHeader(
                    title: _atualizando
                        ? 'Atualizar proposta'
                        : 'Enviar proposta',
                    subtitle: f.titulo,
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
                              JRow(title: 'Retirada', value: f.regiao),
                              if (f.quantidadeTexto != null)
                                JRow(
                                  title: 'Quantidade',
                                  value: f.quantidadeTexto,
                                ),
                              if (f.coletaMarcada != null)
                                JRow(title: 'Coleta', value: f.coletaMarcada),
                            ],
                          ),
                          const SizedBox(height: 10),
                          JFieldGroup(
                            children: [
                              JTextField(
                                label: 'Seu valor de frete (R\$)',
                                controller: _valor,
                                hint: '0,00',
                                error: _erroDoValor,
                                keyboardType: TextInputType.number,
                                inputFormatters: const [FormatadorDeReais()],
                                onChanged: (_) {
                                  setState(() => _erroDoValor = null);
                                  c.limparErroDeAcao();
                                },
                              ),
                              JTextField(
                                label: 'Prazo estimado (opcional)',
                                controller: _prazo,
                                hint: 'Ex.: 2 dias úteis',
                                maxLength: 100,
                                textCapitalization:
                                    TextCapitalization.sentences,
                              ),
                              JTextField(
                                label: 'Observações (opcional)',
                                controller: _observacoes,
                                hint: 'Algo que o comprador deva saber',
                                maxLines: 3,
                                textCapitalization:
                                    TextCapitalization.sentences,
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                            child: Text(
                              _centavos != null && _centavos! > 0
                                  ? 'Você propõe ${brl(_centavos!)}. A taxa de '
                                        'transporte da plataforma é descontada no '
                                        'repasse.'
                                  : 'A taxa de transporte da plataforma é '
                                        'descontada no repasse.',
                              style: AppTypography.bodySmall.copyWith(
                                color: p.fg2,
                              ),
                            ),
                          ),
                          if (f.outraProposta(widget.usuarioId)) ...[
                            const SizedBox(height: 10),
                            const JBanner(
                              tone: JTone.info,
                              text:
                                  'Outra transportadora já fez uma proposta que '
                                  'o comprador ainda não respondeu. Enviar a '
                                  'sua substitui a dela.',
                            ),
                          ],
                          if (c.erroDeAcao != null) ...[
                            const SizedBox(height: 10),
                            JBanner(tone: JTone.bad, text: c.erroDeAcao!),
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
                      _atualizando ? 'Atualizar proposta' : 'Enviar proposta',
                      size: JButtonSize.capsule,
                      loading: agindo,
                      onPressed: c.agindoEm != null
                          ? null
                          : () => unawaited(_enviar()),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
