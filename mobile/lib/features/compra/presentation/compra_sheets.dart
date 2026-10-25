import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/calendario.dart';
import '../../../core/ui/dinheiro.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../mapa/data/oferta.dart';
import '../data/janela.dart';
import 'compra_controller.dart';

/// Abre a compra pelo preço anunciado (telas 4.3 a 4.6 e 4.17).
///
/// Devolve `true` se algo mudou no servidor (a oferta foi reservada, enviada
/// ao vendedor ou devolvida ao mapa), para quem chamou recarregar as ofertas.
Future<bool> mostrarCompra(
  BuildContext context, {
  required Oferta oferta,
}) async {
  final servicos = AppScope.of(context);
  final controller = CompraController(
    oferta: oferta,
    compras: servicos.compras,
    coletas: servicos.coletas,
  );
  unawaited(controller.iniciar());
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _CompraFluxo(controller: controller),
  );
  final mudou =
      controller.reservada ||
      controller.etapa == EtapaDaCompra.desfeita ||
      controller.etapa == EtapaDaCompra.aguardandoVendedor;
  controller.dispose();
  return mudou;
}

class _CompraFluxo extends StatefulWidget {
  const _CompraFluxo({required this.controller});

  final CompraController controller;

  @override
  State<_CompraFluxo> createState() => _CompraFluxoState();
}

class _CompraFluxoState extends State<_CompraFluxo> {
  /// Mês que o calendário mostra. Enquanto a pessoa não navegou, é o do
  /// primeiro dia com horário (e não o mês de hoje, que pode estar vazio).
  DateTime? _mesEscolhido;

  DateTime get _mes => _mesEscolhido ?? c.diaEscolhido ?? DateTime.now();

  CompraController get c => widget.controller;

  /// Fechar a compra no meio: se a oferta está reservada e a data ainda não foi
  /// enviada, sair desfaz a compra e devolve a oferta ao mapa (a pessoa
  /// confirma antes).
  Future<void> _sair() async {
    final etapa = c.etapa;
    final emAndamento =
        c.reservada &&
        (etapa == EtapaDaCompra.escolhendoData ||
            (etapa == EtapaDaCompra.erro));
    if (!emAndamento) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final desfazer = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: context.j.dim,
      builder: (ctx) => _SairSemAgendar(
        aoContinuar: () => Navigator.of(ctx).pop(false),
        aoDesfazer: () => Navigator.of(ctx).pop(true),
      ),
    );
    if (desfazer != true || !mounted) return;
    final ok = await c.desistir();
    if (!mounted) return;
    if (ok) {
      showJToast(
        context,
        title: 'Compra desfeita',
        text: 'A oferta voltou ao mapa.',
        tone: JTone.info,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_sair());
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.94,
        ),
        child: JSheetSurface(
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Cabecalho(
                  titulo: switch (c.etapa) {
                    EtapaDaCompra.aguardandoVendedor => 'Data enviada',
                    EtapaDaCompra.erro => 'Não foi possível comprar',
                    _ => 'Data e horário',
                  },
                  subtitulo:
                      '${c.oferta.titulo}'
                      '${c.oferta.precoCentavos == null ? '' : ' · ${brl(c.oferta.precoCentavos!)}'}',
                  aoFechar: () => unawaited(_sair()),
                ),
                Expanded(child: _corpo(context, p)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _corpo(BuildContext context, JPalette p) {
    switch (c.etapa) {
      case EtapaDaCompra.reservando:
        return const JLoading(label: 'Reservando a oferta…');
      case EtapaDaCompra.enviando:
        return const JLoading(label: 'Enviando ao vendedor…');
      case EtapaDaCompra.desistindo:
        return const JLoading(label: 'Desfazendo a compra…');
      case EtapaDaCompra.desfeita:
        return const SizedBox.shrink();
      case EtapaDaCompra.erro:
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JBanner(
                tone: JTone.bad,
                text: c.erro ?? 'Algo deu errado. Tente de novo.',
              ),
              const SizedBox(height: 16),
              JButton(
                'Tentar de novo',
                size: JButtonSize.capsule,
                onPressed: () => unawaited(c.iniciar()),
              ),
              const SizedBox(height: 8),
              JButton(
                'Fechar',
                kind: JButtonKind.alt,
                size: JButtonSize.capsule,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      case EtapaDaCompra.aguardandoVendedor:
        return _Aguardando(
          controller: c,
          aoFechar: () => Navigator.of(context).pop(),
        );
      case EtapaDaCompra.escolhendoData:
        return _escolha(context, p);
    }
  }

  Widget _escolha(BuildContext context, JPalette p) {
    final porDia = c.porDia;
    final dias = porDia.keys.toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const JBanner(
                  tone: JTone.info,
                  text:
                      'Escolha o dia e o horário da coleta. A oferta fica '
                      'reservada para você por 30 minutos.',
                ),
                if (c.erro != null) ...[
                  const SizedBox(height: 10),
                  JBanner(tone: JTone.bad, text: c.erro!),
                ],
                const SizedBox(height: 12),
                if (c.janelas.isEmpty)
                  Column(
                    children: [
                      const JEmpty(
                        icon: Icons.event_busy_rounded,
                        title: 'Nenhum horário disponível',
                        text:
                            'O vendedor ainda não cadastrou horários para esta '
                            'oferta, ou eles já foram reservados.',
                      ),
                      const SizedBox(height: 16),
                      JButton(
                        'Recarregar',
                        kind: JButtonKind.tonal,
                        size: JButtonSize.medium,
                        block: false,
                        onPressed: () => unawaited(c.carregarJanelas()),
                      ),
                    ],
                  )
                else ...[
                  JCalendar(
                    mes: _mes,
                    disponiveis: dias,
                    selecionado: c.diaEscolhido,
                    hoje: DateTime.now(),
                    onSelecionar: c.escolherDia,
                    onMes: (d) => setState(
                      () => _mesEscolhido = DateTime(_mes.year, _mes.month + d),
                    ),
                  ),
                  if (c.diaEscolhido != null) ...[
                    JSheetHeading(diaExtenso(c.diaEscolhido!)),
                    for (final j in c.janelasDoDia) ...[
                      _JanelaTile(
                        janela: j,
                        selecionada: c.janelaEscolhida?.id == j.id,
                        onTap: j.semModalidade
                            ? null
                            : () => c.escolherJanela(j),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                  if (c.precisaEscolherModalidade) ...[
                    const JSheetHeading('Como o material chega'),
                    for (final m in c.janelaEscolhida!.modalidades) ...[
                      JOptionCard(
                        title: _tituloDaModalidade(m),
                        subtitle: _detalheDaModalidade(m, c.oferta),
                        selected: c.modalidade == m,
                        onTap: () => c.escolherModalidade(m),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ] else if (c.janelaEscolhida?.modalidadeUnica != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${_tituloDaModalidade(c.janelaEscolhida!.modalidadeUnica!)}: '
                        'é a única forma de entrega desta janela.',
                        style: AppTypography.bodySmall.copyWith(color: p.fg2),
                      ),
                    ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JButton(
                'Confirmar data',
                size: JButtonSize.capsule,
                onPressed: c.podeConfirmar
                    ? () => unawaited(c.confirmar())
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'O vendedor tem 48 h para aceitar a compra.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _tituloDaModalidade(Modalidade m) => switch (m) {
  Modalidade.retirada => 'Você retira no local',
  Modalidade.entregaGerador => 'O vendedor entrega',
  Modalidade.terceirizada => 'Transportadora',
};

String _detalheDaModalidade(Modalidade m, Oferta o) {
  if (m == Modalidade.retirada) return 'Sem frete.';
  final frete = o.freteCentavos;
  return frete == null
      ? 'O frete entra no total.'
      : 'O frete de ${brl(frete)} entra no total.';
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({
    required this.titulo,
    required this.subtitulo,
    required this.aoFechar,
  });

  final String titulo;
  final String subtitulo;
  final VoidCallback aoFechar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: AppTypography.displayMedium.copyWith(color: p.fg),
              ),
              Text(
                subtitulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
            ],
          ),
        ),
        JCircleButton(
          icon: Icons.close_rounded,
          tooltip: 'Fechar',
          foreground: p.fg2,
          onTap: aoFechar,
        ),
      ],
    );
  }
}

class _JanelaTile extends StatelessWidget {
  const _JanelaTile({
    required this.janela,
    required this.selecionada,
    required this.onTap,
  });

  final Janela janela;
  final bool selecionada;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Opacity(
      opacity: janela.semModalidade ? 0.5 : 1,
      child: JPressable(
        onTap: onTap,
        semanticLabel: 'Horário ${janela.faixa}',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selecionada ? p.tintBg : p.cell,
            borderRadius: BorderRadius.circular(14),
            border: selecionada ? Border.all(color: p.tint, width: 2) : null,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      janela.faixa,
                      style: AppTypography.bodyLarge.copyWith(color: p.fg),
                    ),
                    const SizedBox(height: 4),
                    if (janela.semModalidade)
                      Text(
                        'Sem forma de entrega cadastrada',
                        style: AppTypography.bodySmall.copyWith(color: p.fg2),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final m in janela.modalidades)
                            JPill(m.label, tone: JTone.neutral),
                        ],
                      ),
                  ],
                ),
              ),
              Icon(
                selecionada
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selecionada ? p.tint : p.fg3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Aguardando extends StatelessWidget {
  const _Aguardando({required this.controller, required this.aoFechar});

  final CompraController controller;
  final VoidCallback aoFechar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final j = c.janelaEscolhida;
    final prazo = c.prazoDoVendedor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Icon(
                    Icons.hourglass_top_rounded,
                    size: 54,
                    color: p.tint,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Aguardando o vendedor',
                  textAlign: TextAlign.center,
                  style: AppTypography.titleLarge.copyWith(color: p.fg),
                ),
                const SizedBox(height: 6),
                Text(
                  'O vendedor tem ${c.prazoHoras} h para aceitar a compra. '
                  'Você é avisado quando ele responder.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                const SizedBox(height: 16),
                JCells(
                  solid: true,
                  children: [
                    if (j != null)
                      JRow(
                        title: 'Coleta',
                        value: '${diaCurto(j.dia)} · ${j.faixa}',
                      ),
                    if (c.modalidade != null)
                      JRow(title: 'Como chega', value: c.modalidade!.label),
                    if (prazo != null)
                      JRow(
                        title: 'Resposta até',
                        value:
                            '${diaCurto(prazo)} às ${hora(prazo.hour, prazo.minute)}',
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const JBanner(
                  tone: JTone.neutral,
                  text:
                      'Se o vendedor recusar ou não responder no prazo, a '
                      'oferta volta ao mapa e nada é cobrado.',
                ),
              ],
            ),
          ),
        ),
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
                'Entendi',
                size: JButtonSize.capsule,
                onPressed: aoFechar,
              ),
              const SizedBox(height: 8),
              JButton(
                'Desistir da compra',
                kind: JButtonKind.danger,
                size: JButtonSize.capsule,
                onPressed: () async {
                  final navegador = Navigator.of(context);
                  final ok = await c.desistir();
                  if (ok && navegador.mounted) navegador.pop();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SairSemAgendar extends StatelessWidget {
  const _SairSemAgendar({required this.aoContinuar, required this.aoDesfazer});

  final VoidCallback aoContinuar;
  final VoidCallback aoDesfazer;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JSheetSurface(
      child: Padding(
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sair sem agendar?',
              style: AppTypography.displayMedium.copyWith(color: p.fg),
            ),
            const SizedBox(height: 6),
            Text(
              'Se você sair agora, a compra é desfeita e a oferta volta para '
              'o mapa, para qualquer pessoa comprar.',
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            ),
            const SizedBox(height: 18),
            JButton(
              'Continuar a compra',
              size: JButtonSize.capsule,
              onPressed: aoContinuar,
            ),
            const SizedBox(height: 8),
            JButton(
              'Desfazer a compra',
              kind: JButtonKind.danger,
              size: JButtonSize.capsule,
              onPressed: aoDesfazer,
            ),
          ],
        ),
      ),
    );
  }
}

/// Enviar proposta (tela 4.3): valor em reais, justificativa opcional e a
/// diferença para o preço anunciado.
///
/// Devolve `true` se a proposta foi enviada.
Future<bool> mostrarProposta(
  BuildContext context, {
  required Oferta oferta,
  required User usuario,
}) async {
  final servicos = AppScope.of(context);
  final enviou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _PropostaSheet(oferta: oferta, servicos: servicos),
  );
  return enviou ?? false;
}

class _PropostaSheet extends StatefulWidget {
  const _PropostaSheet({required this.oferta, required this.servicos});

  final Oferta oferta;
  final AppServices servicos;

  @override
  State<_PropostaSheet> createState() => _PropostaSheetState();
}

class _PropostaSheetState extends State<_PropostaSheet> {
  final _valor = TextEditingController();
  final _justificativa = TextEditingController();
  bool _enviando = false;
  String? _erro;

  @override
  void dispose() {
    _valor.dispose();
    _justificativa.dispose();
    super.dispose();
  }

  int? get _centavos => centavosDoTexto(_valor.text);

  Future<void> _enviar() async {
    final centavos = _centavos;
    if (centavos == null || centavos <= 0) {
      setState(() => _erro = 'Informe um valor maior que zero.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await widget.servicos.compras.criarProposta(
        widget.oferta.id,
        valorProposto: centavos,
        justificativa: _justificativa.text.trim().isEmpty
            ? null
            : _justificativa.text.trim(),
      );
      if (!mounted) return;
      showJToast(
        context,
        title: 'Proposta enviada',
        text: 'Aguarde a resposta do vendedor.',
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _erro = e.message);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final anunciado = widget.oferta.precoCentavos;
    final valor = _centavos;
    String? diferenca;
    if (valor != null && valor > 0 && anunciado != null && anunciado > 0) {
      final d = valor - anunciado;
      final pct = (d.abs() * 100 / anunciado).round();
      diferenca = d == 0
          ? 'Igual ao preço anunciado.'
          : '${brl(d)} ($pct%) em relação ao anunciado.';
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: JSheetSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Cabecalho(
                titulo: 'Enviar proposta',
                subtitulo: widget.oferta.titulo,
                aoFechar: () => Navigator.of(context).pop(false),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (anunciado != null)
                        JCells(
                          solid: true,
                          children: [
                            JRow(title: 'Anunciado', value: brl(anunciado)),
                          ],
                        ),
                      const SizedBox(height: 10),
                      JFieldGroup(
                        children: [
                          JTextField(
                            label: 'Valor da proposta (R\$)',
                            controller: _valor,
                            hint: '0,00',
                            keyboardType: TextInputType.number,
                            inputFormatters: const [FormatadorDeReais()],
                            onChanged: (_) => setState(() => _erro = null),
                          ),
                          JTextField(
                            label: 'Justificativa (opcional)',
                            controller: _justificativa,
                            hint: 'Por que esse valor?',
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                          ),
                        ],
                      ),
                      if (diferenca != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                          child: Text(
                            diferenca,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ),
                      if (_erro != null) ...[
                        const SizedBox(height: 10),
                        JBanner(tone: JTone.bad, text: _erro!),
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
                  'Enviar proposta',
                  size: JButtonSize.capsule,
                  loading: _enviando,
                  onPressed: (valor ?? 0) > 0 ? _enviar : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
