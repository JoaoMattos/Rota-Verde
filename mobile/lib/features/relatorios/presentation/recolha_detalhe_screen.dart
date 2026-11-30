import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/documentos_sheet.dart';
import '../../mensagens/data/conversa.dart';
import '../../mensagens/presentation/conversa_screen.dart';
import '../../vender/data/detalhe_da_coleta.dart';
import '../data/recolha.dart';
import '../data/valores.dart';
import 'recolha_detalhe_controller.dart';

/// Uma recolha do histórico (tela 9.3): em que pé está, a carga, os valores do
/// fechamento e o caminho para os documentos e para a conversa.
class RecolhaDetalheScreen extends StatefulWidget {
  const RecolhaDetalheScreen({
    super.key,
    required this.recolha,
    required this.usuarioId,
    this.voltar = 'Histórico',
  });

  final Recolha recolha;
  final int usuarioId;
  final String voltar;

  @override
  State<RecolhaDetalheScreen> createState() => _RecolhaDetalheScreenState();
}

class _RecolhaDetalheScreenState extends State<RecolhaDetalheScreen> {
  RecolhaDetalheController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = RecolhaDetalheController(
      recolha: widget.recolha,
      coletas: s.coletas,
      compras: s.compras,
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Recolha get _r => widget.recolha;

  PapelNaConversa get _papelNaConversa => switch (_r.papel) {
    PapelNaRecolha.vendeu => PapelNaConversa.gerador,
    PapelNaRecolha.comprou => PapelNaConversa.comprador,
    PapelNaRecolha.transportou => PapelNaConversa.transportadora,
  };

  bool get _temDocumentos =>
      _r.oferta.status == 'finalizada' || _r.oferta.status == 'em_transito';

  bool get _podeConversar =>
      _r.oferta.compradorId != null && _r.grupo != GrupoDeRecolha.cancelada;

  void _documentos() =>
      unawaited(mostrarDocumentos(context, oferta: _r.oferta));

  void _conversar(RecolhaDetalheController c) {
    final outra = _r.papel == PapelNaRecolha.vendeu
        ? c.detalhe?.compradorNome
        : _r.oferta.geradorNome;
    unawaited(
      mostrarConversa(
        context,
        coletaId: _r.id,
        usuarioId: widget.usuarioId,
        papel: _papelNaConversa,
        nome: outra,
        detalhe: _r.titulo,
        statusColeta: _r.oferta.status,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JNavBar(back: widget.voltar),
            Expanded(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => ListView(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    JLargeTitle(
                      _r.titulo,
                      subtitle:
                          'Anúncio nº ${_r.id} · ${_r.papel.frase.toLowerCase()}',
                    ),
                    _Situacao(recolha: _r),
                    const JSectionHeader('Carga'),
                    JGroup(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: _Carga(
                            recolha: _r,
                            detalhe: c.detalhe,
                            usuarioId: widget.usuarioId,
                          ),
                        ),
                      ],
                    ),
                    if (c.temValores) ...[
                      const JSectionHeader('Valores'),
                      _Valores(controller: c),
                    ],
                    if (_temDocumentos || _podeConversar) ...[
                      const JSectionHeader('Acompanhar'),
                      JGroup(
                        children: [
                          if (_temDocumentos)
                            JRow(
                              title: 'Documentos',
                              subtitle: 'NF-e e MTR',
                              trailing: const SimuladoTag(),
                              chevron: true,
                              onTap: _documentos,
                            ),
                          if (_podeConversar)
                            JRow(
                              title: 'Conversa do anúncio',
                              chevron: true,
                              onTap: () => _conversar(c),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Situacao extends StatelessWidget {
  const _Situacao({required this.recolha});

  final Recolha recolha;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final r = recolha;
    final cores = coresDoTom(p, r.tom);
    final motivo = r.grupo == GrupoDeRecolha.cancelada
        ? r.oferta.motivoCancelamento?.trim()
        : null;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          JTile(
            icon: switch (r.grupo) {
              GrupoDeRecolha.realizada => Icons.check_circle_rounded,
              GrupoDeRecolha.cancelada => Icons.cancel_rounded,
              GrupoDeRecolha.pendente => Icons.schedule_rounded,
            },
            background: cores.fundo,
            foreground: cores.texto,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.situacao,
                  style: AppTypography.titleMedium.copyWith(color: p.fg),
                ),
                if (motivo != null && motivo.isNotEmpty)
                  Text(
                    motivo,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Carga extends StatelessWidget {
  const _Carga({
    required this.recolha,
    required this.detalhe,
    required this.usuarioId,
  });

  final Recolha recolha;
  final DetalheDaColeta? detalhe;
  final int usuarioId;

  @override
  Widget build(BuildContext context) {
    final r = recolha;
    final o = r.oferta;
    final peso = r.pesoKg;
    final materiais = o.materiais
        .map((m) => m.descricao.isEmpty ? m.categoria.label : m.descricao)
        .join(', ');
    final quantidade = o.quantidade?.trim() ?? '';
    final comprador = o.compradorId == usuarioId
        ? 'Você'
        : detalhe?.compradorNome;
    final transportadora = o.transportadoraId == usuarioId
        ? 'Você'
        : detalhe?.transportadoraNome;
    return JKeyValues(
      items: [
        JKeyValue('Material', value: materiais.isEmpty ? r.titulo : materiais),
        if (quantidade.isNotEmpty)
          JKeyValue('Quantidade informada', value: quantidade),
        JKeyValue(
          'Peso',
          value: peso == null
              ? 'Sem peso informado'
              : '${kg(peso)} (${r.pesoMedido ? 'medido' : 'informado'})',
        ),
        if (o.tipoLogistica != null)
          JKeyValue('Como sai', value: o.tipoLogistica!.label),
        JKeyValue(
          'Vendedor',
          value: o.geradorId == usuarioId ? 'Você' : o.geradorNome,
        ),
        if (comprador != null) JKeyValue('Comprador', value: comprador),
        if (transportadora != null)
          JKeyValue('Transportadora', value: transportadora),
        if (o.lugar.isNotEmpty) JKeyValue('Local', value: o.lugar),
      ],
    );
  }
}

class _Valores extends StatelessWidget {
  const _Valores({required this.controller});

  final RecolhaDetalheController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = c.transacao;
    if (t != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JGroup(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: JKeyValues(
                  items: [
                    for (final l in linhasDeValores(c.recolha.papel, t))
                      JKeyValue(l.rotulo, value: l.valor, strong: l.forte),
                  ],
                ),
              ),
            ],
          ),
          const JSectionFooter(
            'Valores gravados no fechamento da compra, como o servidor os '
            'registrou.',
          ),
          const SizedBox(height: 10),
        ],
      );
    }
    if (c.carregandoValores) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: JLoading(label: 'Carregando os valores…'),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: JBanner(
        tone: JTone.bad,
        title: 'Valores indisponíveis',
        text:
            c.erroDosValores ??
            'Não foi possível carregar os valores desta recolha.',
        action: 'Tentar de novo',
        onAction: () => unawaited(c.recarregarValores()),
      ),
    );
  }
}
