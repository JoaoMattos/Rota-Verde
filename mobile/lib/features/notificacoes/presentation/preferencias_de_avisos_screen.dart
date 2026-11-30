import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/preferencias_de_avisos.dart';
import 'estilo_do_aviso.dart';
import 'preferencias_de_avisos_controller.dart';

/// Notificações, nas Configurações (tela 11.6): os 27 avisos da API em seis
/// categorias, cada uma com o que cobre e um interruptor. "Segurança e
/// sistema" fica travada ligada, com a explicação que o servidor manda: é por
/// ela que a pessoa fica sabendo se algo deu errado na conta.
class PreferenciasDeAvisosScreen extends StatefulWidget {
  const PreferenciasDeAvisosScreen({super.key});

  @override
  State<PreferenciasDeAvisosScreen> createState() =>
      _PreferenciasDeAvisosScreenState();
}

class _PreferenciasDeAvisosScreenState
    extends State<PreferenciasDeAvisosScreen> {
  PreferenciasDeAvisosController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = PreferenciasDeAvisosController(AppScope.of(context).preferencias);
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _alternar(CategoriaDePreferencia cat, bool ligada) async {
    final c = _c!;
    final deu = await c.alternar(cat.chave, ligada);
    if (deu || !mounted) return;
    showJToast(
      context,
      title: 'Preferência não salva',
      text: c.erroDeAcao,
      tone: JTone.bad,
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
            const JNavBar(back: 'Configurações'),
            Expanded(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => ListView(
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
    );
  }

  List<Widget> _filhos(BuildContext context, PreferenciasDeAvisosController c) {
    const titulo = JLargeTitle(
      'Notificações',
      subtitle: 'O que avisamos e o que não avisamos.',
    );
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return [titulo, const JLoading(label: 'Carregando…')];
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
    final p = context.j;
    return [
      titulo,
      JGroup(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        dividerInset: 62,
        children: [
          for (final cat in c.categorias)
            _LinhaDeCategoria(
              categoria: cat,
              salvando: c.salvando(cat.chave),
              aoMudar: (v) => unawaited(_alternar(cat, v)),
            ),
        ],
      ),
      const JSectionFooter(
        'Desligar uma categoria vale para os avisos novos: os que já '
        'chegaram continuam na central. Segurança e sistema não se desliga.',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(32, 6, 32, 0),
        child: Text(
          'Os avisos aparecem com o aplicativo aberto. Com ele fechado, o '
          'aplicativo ainda não envia notificação.',
          style: AppTypography.footnote.copyWith(color: p.fg2),
        ),
      ),
    ];
  }
}

class _LinhaDeCategoria extends StatelessWidget {
  const _LinhaDeCategoria({
    required this.categoria,
    required this.salvando,
    required this.aoMudar,
  });

  final CategoriaDePreferencia categoria;
  final bool salvando;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cat = categoria;
    final estilo = estiloDaCategoria(p, cat.categoria);
    return JRow(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      leading: JTile(
        icon: estilo.icone,
        size: 34,
        radius: 9,
        iconSize: 19,
        background: estilo.fundo,
        foreground: estilo.texto,
      ),
      title: cat.titulo,
      subtitle: cat.descricao,
      trailing: cat.podeDesligar
          ? Opacity(
              opacity: salvando ? 0.5 : 1,
              child: Semantics(
                label: cat.titulo,
                toggled: cat.ligada,
                child: JSwitch(
                  value: cat.ligada,
                  onChanged: salvando ? null : aoMudar,
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 18, color: p.fg3),
                Text(
                  'Sempre ligado',
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ],
            ),
    );
  }
}
