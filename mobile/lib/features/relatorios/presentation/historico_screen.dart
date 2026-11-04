import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/periodo.dart';
import '../data/recolha.dart';
import 'botao_de_compartilhar.dart';
import 'recolha_detalhe_screen.dart';
import 'relatorios_controller.dart';

/// O histórico de recolhas (tela 9.2): a tabela da web vira uma lista de
/// cartões, com busca e filtro por estado, no período escolhido no relatório.
class HistoricoScreen extends StatefulWidget {
  const HistoricoScreen({
    super.key,
    required this.controller,
    required this.usuarioId,
  });

  final RelatoriosController controller;
  final int usuarioId;

  @override
  State<HistoricoScreen> createState() => _HistoricoScreenState();
}

class _HistoricoScreenState extends State<HistoricoScreen> {
  late final TextEditingController _busca = TextEditingController(
    text: widget.controller.busca,
  );

  RelatoriosController get _c => widget.controller;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  void _abrir(Recolha r) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              RecolhaDetalheScreen(recolha: r, usuarioId: widget.usuarioId),
        ),
      ),
    );
  }

  void _limpar() {
    _busca.clear();
    _c.buscar('');
    _c.escolherGrupo(null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JNavBar(
              back: 'Relatórios',
              actions: [BotaoDeCompartilhar(controller: _c)],
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: _c,
                builder: (context, _) => RefreshIndicator(
                  color: p.tint,
                  backgroundColor: p.card,
                  onRefresh: () => _c.carregar(silencioso: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    children: _filhos(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _filhos(BuildContext context) {
    final c = _c;
    final cabecalho = <Widget>[
      JLargeTitle('Histórico', subtitle: c.periodo.rotulo),
    ];
    if (c.estado == EstadoDaLista.carregando) {
      return [...cabecalho, const JLoading(label: 'Carregando o histórico…')];
    }
    if (c.estado == EstadoDaLista.erro) {
      return [
        ...cabecalho,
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
    }
    if (c.resumo.vazio) {
      return [
        ...cabecalho,
        JEmpty(
          icon: Icons.inventory_2_outlined,
          title: 'Nenhuma recolha',
          text: c.periodo.ehTudo
              ? 'Quando você vender, comprar ou transportar, a lista aparece aqui.'
              : 'Não há recolhas em ${c.periodo.rotuloEmFrase}.',
          action: c.periodo.ehTudo ? null : 'Ver todo o período',
          onAction: () => c.escolherPeriodo(const PeriodoDoRelatorio.tudo()),
        ),
      ];
    }
    final lista = c.historico;
    return [
      ...cabecalho,
      _CampoDeBusca(controller: _busca, aoMudar: c.buscar),
      _Fichas(controller: c),
      const SizedBox(height: 12),
      if (lista.isEmpty)
        JEmpty(
          icon: Icons.search_off_rounded,
          title: 'Nada encontrado',
          text: 'Nenhuma recolha combina com a busca e o estado escolhidos.',
          action: 'Limpar filtros',
          onAction: _limpar,
        )
      else
        JGroup(
          dividerInset: 16,
          children: [
            for (final r in lista)
              _LinhaDoHistorico(recolha: r, aoTocar: () => _abrir(r)),
          ],
        ),
    ];
  }
}

class _CampoDeBusca extends StatelessWidget {
  const _CampoDeBusca({required this.controller, required this.aoMudar});

  final TextEditingController controller;
  final ValueChanged<String> aoMudar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.fill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 20, color: p.fg2),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                textField: true,
                label: 'Buscar por material, empresa ou número',
                child: TextField(
                  controller: controller,
                  textInputAction: TextInputAction.search,
                  onChanged: aoMudar,
                  cursorColor: p.tint,
                  style: AppTypography.bodyLarge.copyWith(color: p.fg),
                  decoration: InputDecoration(
                    isDense: true,
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Buscar material, empresa ou número',
                    hintStyle: AppTypography.bodyLarge.copyWith(color: p.fg2),
                  ),
                ),
              ),
            ),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.text.isEmpty
                  ? const SizedBox.shrink()
                  : Semantics(
                      button: true,
                      label: 'Limpar a busca',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          controller.clear();
                          aoMudar('');
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.cancel_rounded,
                            size: 18,
                            color: p.fg3,
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fichas extends StatelessWidget {
  const _Fichas({required this.controller});

  final RelatoriosController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final itens = <(String, GrupoDeRecolha?)>[
      ('Todas', null),
      ('Realizadas', GrupoDeRecolha.realizada),
      ('Pendentes', GrupoDeRecolha.pendente),
      ('Canceladas', GrupoDeRecolha.cancelada),
    ];
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: itens.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (rotulo, grupo) = itens[i];
          return JChip(
            '$rotulo · ${c.quantas(grupo)}',
            selected: c.grupo == grupo,
            onTap: () => c.escolherGrupo(grupo),
          );
        },
      ),
    );
  }
}

class _LinhaDoHistorico extends StatelessWidget {
  const _LinhaDoHistorico({required this.recolha, required this.aoTocar});

  final Recolha recolha;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final r = recolha;
    final quantidade = r.oferta.quantidade?.trim() ?? '';
    final peso = r.pesoKg;
    final porte = quantidade.isNotEmpty
        ? quantidade
        : (peso == null ? null : '≈ ${kg(peso)}');
    return JRow(
      title: r.titulo,
      subtitle: [r.contraparte ?? r.papel.frase, ?porte].join(' · '),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          JPill(r.estado, tone: r.tom),
          const SizedBox(height: 4),
          Text(
            diaEMes(r.referencia),
            style: AppTypography.bodySmall.copyWith(color: p.fg2),
          ),
        ],
      ),
      onTap: aoTocar,
    );
  }
}
