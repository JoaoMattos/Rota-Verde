import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../data/secao.dart';
import 'consulta_admin.dart';
import 'link_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/secao_view.dart';

/// A tela de detalhe de um item do painel (pedido, anúncio, conta): o título,
/// as seções fixas do alto e, abaixo, as abas. Cada tela só diz **o que
/// mostrar**; a leitura, os estados e a rolagem são os mesmos.
class DetalheAdminScreen<T> extends StatefulWidget {
  const DetalheAdminScreen({
    super.key,
    required this.rotuloDaTela,
    required this.tituloPadrao,
    required this.criarConsulta,
    required this.titulo,
    required this.cabecalho,
    required this.abas,
    required this.secoes,
    this.subtitulo,
    this.blocos,
    this.aoAcao,
  });

  /// O nome curto da tela, na barra do alto ("Pedido").
  final String rotuloDaTela;

  /// O título enquanto os dados não chegaram ("Pedido #12").
  final String tituloPadrao;

  final ConsultaAdmin<T> Function(AppServices servicos) criarConsulta;
  final String Function(T dados) titulo;
  final String? Function(T dados)? subtitulo;

  /// As seções que ficam sempre no alto.
  final List<SecaoAdmin> Function(T dados) cabecalho;

  /// Widgets próprios depois do cabeçalho (o andamento do pedido, as ações da
  /// conta). Recebem a consulta para pedir uma leitura nova.
  final List<Widget> Function(
    BuildContext context,
    T dados,
    ConsultaAdmin<T> consulta,
  )?
  blocos;

  final List<String> abas;
  final List<SecaoAdmin> Function(T dados, int aba) secoes;

  /// O toque num botão de uma seção.
  final Future<void> Function(BuildContext context, T dados, AcaoAdmin acao)?
  aoAcao;

  @override
  State<DetalheAdminScreen<T>> createState() => _DetalheAdminScreenState<T>();
}

class _DetalheAdminScreenState<T> extends State<DetalheAdminScreen<T>> {
  ConsultaAdmin<T>? _c;
  int _aba = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = widget.criarConsulta(AppScope.of(context));
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JNavBar(back: '', title: widget.rotuloDaTela),
            Expanded(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => _corpo(context, c),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _corpo(BuildContext context, ConsultaAdmin<T> c) {
    switch (c.estado) {
      case EstadoDaConsulta.carregando:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JLargeTitle(widget.tituloPadrao, size: 28),
            const Expanded(child: JLoading(label: 'Carregando…')),
          ],
        );
      case EstadoDaConsulta.erro:
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            JLargeTitle(widget.tituloPadrao, size: 28),
            ErroAdmin(
              mensagem: c.erro ?? 'Tente novamente.',
              aoTentar: () => unawaited(c.carregar()),
            ),
          ],
        );
      case EstadoDaConsulta.semAcesso:
        return ListView(
          children: [
            SemAcessoAdmin(
              aoSair: () => unawaited(AppScope.of(context).auth.logout()),
            ),
          ],
        );
      case EstadoDaConsulta.pronto:
        break;
    }
    final dados = c.dados as T;
    final aba = _aba.clamp(0, widget.abas.length - 1);
    return RefreshIndicator(
      onRefresh: () => c.carregar(silencioso: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          JLargeTitle(
            widget.titulo(dados),
            subtitle: widget.subtitulo?.call(dados),
            size: 28,
          ),
          if (c.erroDaAtualizacao != null)
            AvisoDeAtualizacao(c.erroDaAtualizacao!),
          for (final s in widget.cabecalho(dados))
            SecaoView(s, aoAbrirLink: (l) => abrirLinkAdmin(context, l)),
          ...?widget.blocos?.call(context, dados, c),
          const SizedBox(height: 4),
          FichasDeFiltro(
            fichas: [
              for (var i = 0; i < widget.abas.length; i++)
                FichaAdmin('$i', widget.abas[i]),
            ],
            selecionada: '$aba',
            aoEscolher: (k) => setState(() => _aba = int.parse(k)),
          ),
          const SizedBox(height: 14),
          for (final s in widget.secoes(dados, aba))
            SecaoView(
              s,
              aoAbrirLink: (l) => abrirLinkAdmin(context, l),
              aoAcao: widget.aoAcao == null
                  ? null
                  : (a) => unawaited(widget.aoAcao!(context, dados, a)),
            ),
        ],
      ),
    );
  }
}
