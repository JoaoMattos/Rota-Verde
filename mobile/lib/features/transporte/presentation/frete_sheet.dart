import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/format/coleta.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../mensagens/data/conversa.dart';
import '../../mensagens/presentation/conversa_screen.dart';
import '../data/frete.dart';
import 'fretes_controller.dart';
import 'proposta_de_frete_sheet.dart';
import 'transporte_widgets.dart';

/// De onde o frete foi aberto: a lista de cards abertos (onde se aceita ou se
/// propõe) ou a das propostas da pessoa (onde se acompanha).
enum OrigemDoFrete { disponiveis, propostas }

/// O detalhe de um frete (telas 7.2, 7.3 e 7.6): a carga, a retirada, a data e o
/// valor. Num card de preço fixo se aceita com um toque (depois de confirmar);
/// num leilão se envia a proposta. Aceito o frete, a folha vira a confirmação
/// com os próximos passos.
///
/// Devolve `true` se algo mudou no servidor, para a lista recarregar.
/// [aoVerNaRota] leva à aba Rota (a folha não enxerga a navegação da casca).
Future<bool> mostrarFrete(
  BuildContext context, {
  required FretesController controller,
  required FreteDaTransportadora frete,
  required int usuarioId,
  OrigemDoFrete origem = OrigemDoFrete.disponiveis,
  VoidCallback? aoVerNaRota,
}) async {
  controller.limparErroDeAcao();
  final mudou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _FreteFolha(
      controller: controller,
      frete: frete,
      usuarioId: usuarioId,
      origem: origem,
      aoVerNaRota: aoVerNaRota,
    ),
  );
  return mudou ?? false;
}

class _FreteFolha extends StatefulWidget {
  const _FreteFolha({
    required this.controller,
    required this.frete,
    required this.usuarioId,
    required this.origem,
    required this.aoVerNaRota,
  });

  final FretesController controller;
  final FreteDaTransportadora frete;
  final int usuarioId;
  final OrigemDoFrete origem;
  final VoidCallback? aoVerNaRota;

  @override
  State<_FreteFolha> createState() => _FreteFolhaState();
}

class _FreteFolhaState extends State<_FreteFolha> {
  bool _aceito = false;

  FretesController get c => widget.controller;
  FreteDaTransportadora get f => widget.frete;
  bool get _deAceitar => widget.origem == OrigemDoFrete.disponiveis;

  void _fechar({bool mudou = false}) => Navigator.of(context).pop(mudou);

  Future<void> _aceitar() async {
    final valor = f.freteCentavos;
    if (valor == null) return;
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Aceitar este frete?',
      texto:
          'Você assume o transporte de ${f.titulo}: retira em ${f.regiao} e '
          'leva ao comprador, por ${brl(valor)}. A taxa de transporte da '
          'plataforma é descontada no repasse. O comprador e o vendedor são '
          'avisados.',
      confirmar: 'Aceitar frete',
      continuar: 'Voltar',
      destrutiva: false,
    );
    if (!sim || !mounted) return;
    final ok = await c.aceitar(f);
    if (!mounted || !ok) return;
    setState(() => _aceito = true);
  }

  Future<void> _propor() async {
    final enviou = await mostrarPropostaDeFrete(
      context,
      controller: c,
      frete: f,
      usuarioId: widget.usuarioId,
    );
    if (enviou && mounted) _fechar(mudou: true);
  }

  void _verNaRota() {
    final aoVer = widget.aoVerNaRota;
    _fechar(mudou: true);
    aoVer?.call();
  }

  /// Depois do aceite a transportadora é parte da coleta e já pode combinar a
  /// retirada com o vendedor.
  void _combinarComOVendedor() => unawaited(
    mostrarConversa(
      context,
      coletaId: f.coletaId,
      usuarioId: widget.usuarioId,
      papel: PapelNaConversa.transportadora,
      nome: f.vendedor,
      detalhe: f.titulo,
      statusColeta: f.coletaStatus ?? 'agendada',
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      child: JSheetSurface(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) =>
              _aceito ? _corpoAceito(context) : _corpoDoFrete(context),
        ),
      ),
    );
  }

  /// A confirmação do frete aceito, com os próximos passos (tela 7.6).
  Widget _corpoAceito(BuildContext context) {
    final p = context.j;
    final cores = coresDoTom(p, JTone.ok);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JSheetHeader(
          title: 'Frete aceito',
          subtitle: f.titulo,
          onClose: () => _fechar(mudou: true),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.cell,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      JTile(
                        icon: Icons.check_circle_rounded,
                        background: cores.fundo,
                        foreground: cores.texto,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'O transporte é seu. O comprador e o vendedor já '
                          'foram avisados.',
                          style: AppTypography.bodyMedium.copyWith(color: p.fg),
                        ),
                      ),
                    ],
                  ),
                ),
                const JSheetHeading('Próximos passos'),
                const JCells(
                  solid: true,
                  children: [
                    JRow(
                      title: 'Veja a retirada na sua rota',
                      subtitle:
                          'O endereço, o horário e o contato do vendedor.',
                    ),
                    JRow(
                      title: 'Retire a carga e inicie a viagem',
                      subtitle:
                          'Isso avisa o comprador de que ela está a caminho.',
                    ),
                    JRow(
                      title: 'O comprador confirma o recebimento',
                      subtitle: 'Só então o frete é liberado.',
                    ),
                  ],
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
              if (widget.aoVerNaRota != null) ...[
                JButton(
                  'Ver na minha rota',
                  size: JButtonSize.capsule,
                  icon: Icons.route_rounded,
                  onPressed: _verNaRota,
                ),
                const SizedBox(height: 8),
              ],
              JButton(
                'Combinar com o vendedor',
                kind: JButtonKind.tonal,
                size: JButtonSize.capsule,
                icon: Icons.forum_rounded,
                onPressed: _combinarComOVendedor,
              ),
              const SizedBox(height: 8),
              JButton(
                'Fechar',
                kind: JButtonKind.alt,
                size: JButtonSize.capsule,
                onPressed: () => _fechar(mudou: true),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _corpoDoFrete(BuildContext context) {
    final p = context.j;
    final agindo = c.agindoEm == f.id;
    final aberto = !_deAceitar || c.estaDisponivel(f.id);
    final jaPropus = f.jaProposto(widget.usuarioId);
    final tom = _deAceitar ? f.modelo.tom : f.status.tom;
    final cores = coresDoTom(p, tom);
    final rotulo = _deAceitar ? f.modelo.rotulo : f.status.rotulo;
    final km = f.distanciaKm;
    final valor = _deAceitar
        ? (f.leilao ? (jaPropus ? f.propostoCentavos : null) : f.freteCentavos)
        : f.valorCentavos;
    final legenda = f.leilao && (jaPropus || !_deAceitar)
        ? 'sua proposta'
        : 'frete';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JSheetHeader(
          title: f.titulo,
          subtitle: [
            ?f.quantidadeTexto,
            if (f.regiao.isNotEmpty) f.regiao,
          ].join(' · '),
          onClose: _fechar,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.cell,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      JTile(
                        icon: _deAceitar
                            ? iconeDoModelo(f.modelo)
                            : Icons.local_shipping_rounded,
                        background: cores.fundo,
                        foreground: cores.texto,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rotulo,
                              style: AppTypography.titleMedium.copyWith(
                                color: p.fg,
                              ),
                            ),
                            Text(
                              _frase(jaPropus),
                              style: AppTypography.bodyMedium.copyWith(
                                color: p.fg2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (c.erroDeAcao != null) ...[
                  const SizedBox(height: 10),
                  JBanner(tone: JTone.bad, text: c.erroDeAcao!),
                ],
                if (!aberto) ...[
                  const SizedBox(height: 10),
                  const JBanner(
                    tone: JTone.neutral,
                    text:
                        'Este frete não está mais disponível: outra '
                        'transportadora pode tê-lo aceitado.',
                  ),
                ],
                if (valor != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          brl(valor),
                          style: AppTypography.displayMedium.copyWith(
                            color: p.fg,
                          ),
                        ),
                        Text(
                          '$legenda · a taxa de transporte da plataforma é '
                          'descontada no repasse',
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                ],
                const JSheetHeading('A viagem'),
                JCells(
                  solid: true,
                  children: [
                    JRow(
                      title: 'Retirada',
                      subtitle: f.origem.isEmpty
                          ? 'Endereço não informado'
                          : f.origem,
                    ),
                    JRow(
                      title: 'Entrega',
                      subtitle: f.destino ?? 'Combinada com o comprador',
                    ),
                    if (f.coletaMarcada != null)
                      JRow(title: 'Coleta', value: f.coletaMarcada)
                    else
                      const JRow(title: 'Coleta', value: 'Sem data marcada'),
                    if (km != null)
                      JRow(title: 'Distância', value: distanciaEmLinhaReta(km)),
                  ],
                ),
                const JSheetHeading('A carga'),
                JCells(
                  solid: true,
                  children: [
                    JRow(
                      title: 'Material',
                      subtitle: [f.titulo, ?f.outrosMateriais].join(' '),
                    ),
                    JRow(
                      title: 'Quantidade',
                      value: f.quantidadeTexto ?? 'Não informada',
                    ),
                    if (f.vendedor != null)
                      JRow(
                        title: 'Vendedor',
                        value: f.vendedor,
                        valueSub: f.lugarDoVendedor,
                      ),
                    if (!_deAceitar && f.coletaStatus != null)
                      JRow(
                        title: 'Coleta',
                        value: rotuloDaColeta(f.coletaStatus),
                      ),
                    if (f.prazo != null)
                      JRow(title: 'Prazo informado', value: f.prazo),
                  ],
                ),
                if (f.observacoes != null && !_deAceitar) ...[
                  const SizedBox(height: 8),
                  JCells(
                    solid: true,
                    children: [
                      JRow(title: 'Suas observações', subtitle: f.observacoes),
                    ],
                  ),
                ],
                if (_deAceitar &&
                    !f.leilao &&
                    f.freteCentavos == null &&
                    aberto) ...[
                  const SizedBox(height: 10),
                  const JBanner(
                    tone: JTone.warn,
                    text:
                        'Este card não tem valor de frete informado. Fale com '
                        'o comprador antes de assumir a viagem.',
                  ),
                ],
              ],
            ),
          ),
        ),
        _acoes(agindo, aberto, jaPropus),
      ],
    );
  }

  String _frase(bool jaPropus) {
    if (_deAceitar) {
      return f.leilao
          ? (jaPropus
                ? 'Sua proposta está com o comprador. Você pode atualizá-la.'
                : 'Proponha o seu valor; o comprador decide se aceita.')
          : 'O comprador já pagou. Aceite e o transporte é seu.';
    }
    return switch (f.status) {
      StatusDoFrete.pendente =>
        'Sua proposta está com o comprador. Você pode atualizá-la até ele '
            'responder.',
      StatusDoFrete.aceita => 'Frete aceito. A viagem está na sua rota.',
      StatusDoFrete.recusada => 'O comprador recusou esta proposta.',
      StatusDoFrete.expirada => 'Esta proposta expirou.',
    };
  }

  Widget _acoes(bool agindo, bool aberto, bool jaPropus) {
    final botoes = <Widget>[];
    final ocupado = c.agindoEm != null;
    if (_deAceitar && aberto) {
      if (!f.leilao && f.freteCentavos != null) {
        botoes.add(
          JButton(
            'Aceitar frete por ${brl(f.freteCentavos!)}',
            size: JButtonSize.capsule,
            icon: Icons.check_rounded,
            loading: agindo,
            onPressed: ocupado ? null : () => unawaited(_aceitar()),
          ),
        );
      } else if (f.leilao) {
        botoes.add(
          JButton(
            jaPropus ? 'Atualizar proposta' : 'Enviar proposta',
            size: JButtonSize.capsule,
            onPressed: ocupado ? null : () => unawaited(_propor()),
          ),
        );
      }
    } else if (!_deAceitar) {
      if (f.status == StatusDoFrete.pendente && f.leilao) {
        botoes.add(
          JButton(
            'Atualizar proposta',
            size: JButtonSize.capsule,
            onPressed: ocupado ? null : () => unawaited(_propor()),
          ),
        );
      } else if (f.status == StatusDoFrete.aceita &&
          widget.aoVerNaRota != null) {
        botoes.add(
          JButton(
            'Ver na minha rota',
            size: JButtonSize.capsule,
            icon: Icons.route_rounded,
            onPressed: _verNaRota,
          ),
        );
      }
    }
    if (botoes.isEmpty) {
      return SizedBox(height: MediaQuery.paddingOf(context).bottom + 12);
    }
    return Padding(
      padding: EdgeInsets.only(
        top: 8,
        bottom: MediaQuery.paddingOf(context).bottom + 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < botoes.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            botoes[i],
          ],
        ],
      ),
    );
  }
}
