import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/aviso.dart';
import 'assunto_do_aviso.dart';
import 'avisos_controller.dart';
import 'estilo_do_aviso.dart';
import 'preferencias_de_avisos_screen.dart';

/// A central de notificações (tela 10.1): os avisos agrupados por dia, cada um
/// com o ícone da categoria, o texto e a hora; a bolinha marca os não lidos e
/// tocar leva ao assunto (ver [abrirAssuntoDoAviso]).
///
/// Com o [controller] do shell, a lista é a mesma que alimenta o número da aba
/// Mais e o banner; sem ele (tela solta), a tela cria o seu e cuida da consulta.
class NotificacoesScreen extends StatefulWidget {
  const NotificacoesScreen({
    super.key,
    required this.usuario,
    this.controller,
    this.irParaAba,
    this.aCada,
    this.agora,
  });

  final User usuario;
  final AvisosController? controller;
  final IrParaAba? irParaAba;

  /// Intervalo da consulta e relógio, só quando a tela cria o próprio
  /// controlador (sem [aCada], lê uma vez).
  final Duration? aCada;
  final DateTime Function()? agora;

  @override
  State<NotificacoesScreen> createState() => _NotificacoesScreenState();
}

class _NotificacoesScreenState extends State<NotificacoesScreen> {
  AvisosController? _c;
  bool _doShell = true;
  bool _abrindo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final externo = widget.controller;
    if (externo != null) {
      _c = externo;
      unawaited(externo.carregar(silencioso: true));
    } else {
      _doShell = false;
      _c = AvisosController(
        api: AppScope.of(context).notificacoes,
        aCada: widget.aCada,
        agora: widget.agora,
      )..retomar();
    }
  }

  @override
  void dispose() {
    if (!_doShell) _c?.dispose();
    super.dispose();
  }

  Future<void> _abrir(Aviso a) async {
    if (_abrindo) return;
    _abrindo = true;
    try {
      await abrirAssuntoDoAviso(
        context,
        a,
        usuario: widget.usuario,
        irParaAba: widget.irParaAba,
        voltar: 'Notificações',
      );
    } finally {
      _abrindo = false;
    }
  }

  Future<void> _marcarLidas() async {
    final c = _c!;
    final deu = await c.marcarLidas();
    if (deu || !mounted) return;
    showJToast(
      context,
      title: 'Não foi possível marcar como lidas',
      text: c.erroDeAcao,
      tone: JTone.bad,
    );
  }

  void _preferencias() => unawaited(
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const PreferenciasDeAvisosScreen()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JNavBar(
                back: 'Mais',
                actions: [
                  JNavAction(
                    'Marcar lidas',
                    onTap: c.naoLidas > 0 && !c.marcando
                        ? () => unawaited(_marcarLidas())
                        : null,
                  ),
                ],
              ),
              Expanded(
                child: RefreshIndicator(
                  color: p.tint,
                  backgroundColor: p.card,
                  onRefresh: () => c.carregar(silencioso: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    children: _filhos(context, c),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _filhos(BuildContext context, AvisosController c) {
    const titulo = JLargeTitle('Notificações');
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return [titulo, const JLoading(label: 'Carregando os avisos…')];
      case EstadoDaLista.erro:
        return [
          titulo,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: JBanner(
              tone: JTone.bad,
              title: 'Não foi possível carregar',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
          ),
        ];
      case EstadoDaLista.pronto:
        break;
    }
    final grupos = agruparPorDia(c.avisos, c.agora);
    return [
      titulo,
      if (grupos.isEmpty)
        const JEmpty(
          icon: Icons.notifications_none_rounded,
          title: 'Nenhuma notificação',
          text:
              'Quando chegar uma proposta, um pagamento ou uma entrega, o '
              'aviso aparece aqui.',
        )
      else
        for (final g in grupos) ...[
          JSectionHeader(g.titulo),
          JGroup(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            dividerInset: 62,
            children: [
              for (final a in g.avisos)
                _LinhaDeAviso(
                  aviso: a,
                  agora: c.agora,
                  aoTocar: a.coletaId == null ? null : () => _abrir(a),
                ),
            ],
          ),
        ],
      if (c.comLimite)
        const JSectionFooter('Mostrando os 50 avisos mais recentes.'),
      const SizedBox(height: 8),
      JGroup(
        children: [
          JRow(
            title: 'Escolher o que avisar',
            chevron: true,
            onTap: _preferencias,
          ),
        ],
      ),
      const JSectionFooter(
        'Os avisos aparecem enquanto o aplicativo está aberto. Com ele '
        'fechado, o aplicativo ainda não envia notificação.',
      ),
    ];
  }
}

class _LinhaDeAviso extends StatelessWidget {
  const _LinhaDeAviso({
    required this.aviso,
    required this.agora,
    required this.aoTocar,
  });

  final Aviso aviso;
  final DateTime agora;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final a = aviso;
    final estilo = estiloDaCategoria(p, a.categoria);
    final titulo = a.titulo.isEmpty ? a.mensagem : a.titulo;
    final corpo = a.titulo.isEmpty || a.mensagem == a.titulo
        ? null
        : a.mensagem;
    final linha = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: estilo.fundo,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(estilo.icone, size: 19, color: estilo.texto),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: AppTypography.bodyMedium.copyWith(
                    color: p.fg,
                    fontVariations: [FontVariation('wght', a.lida ? 500 : 650)],
                  ),
                ),
                if (corpo != null)
                  Text(
                    corpo,
                    style: AppTypography.footnote.copyWith(color: p.fg2),
                  ),
                const SizedBox(height: 2),
                Text(
                  horaDoAviso(a.criadoEm, agora),
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ],
            ),
          ),
          if (!a.lida)
            Semantics(
              label: 'Não lida',
              child: Container(
                margin: const EdgeInsets.only(left: 10, top: 6),
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: p.tint,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
    if (aoTocar == null) return linha;
    return JPressable(onTap: aoTocar, semanticLabel: titulo, child: linha);
  }
}
