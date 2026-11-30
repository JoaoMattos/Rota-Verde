import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/material_visual.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/modalidade_textos.dart';
import '../data/oferta.dart';
import 'mapa_controller.dart';
import 'oferta_sheet.dart';

Future<T?> _folha<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool escurecer = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: escurecer ? context.j.dim : Colors.transparent,
  builder: builder,
);

/// Filtros (tela 3.2). Devolve os filtros escolhidos, ou `null` se a pessoa
/// fechou sem aplicar.
Future<FiltrosDoMapa?> mostrarFiltros(
  BuildContext context,
  MapaController controller,
) => _folha<FiltrosDoMapa>(
  context,
  (_) => _FiltrosSheet(controller: controller),
);

class _FiltrosSheet extends StatefulWidget {
  const _FiltrosSheet({required this.controller});

  final MapaController controller;

  @override
  State<_FiltrosSheet> createState() => _FiltrosSheetState();
}

class _FiltrosSheetState extends State<_FiltrosSheet> {
  late FiltrosDoMapa _f = widget.controller.filtros;
  late final TextEditingController _min = TextEditingController(
    text: _f.quantidadeMinKg == null
        ? ''
        : _f.quantidadeMinKg!.round().toString(),
  );
  late final TextEditingController _max = TextEditingController(
    text: _f.quantidadeMaxKg == null
        ? ''
        : _f.quantidadeMaxKg!.round().toString(),
  );

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _quantidade() {
    final min = double.tryParse(
      _min.text.replaceAll('.', '').replaceAll(',', '.'),
    );
    final max = double.tryParse(
      _max.text.replaceAll('.', '').replaceAll(',', '.'),
    );
    setState(() {
      _f = (min == null && max == null)
          ? _f.copyWith(limparQuantidade: true)
          : FiltrosDoMapa(
              regiao: _f.regiao,
              materiais: _f.materiais,
              modalidades: _f.modalidades,
              quantidadeMinKg: min,
              quantidadeMaxKg: max,
            );
    });
  }

  Future<void> _escolherRegiao() async {
    final escolhida = await _folha<String>(context, (ctx) {
      final p = ctx.j;
      final regioes = widget.controller.regioes;
      return JSheetSurface(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(ctx).bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const JSheetHeading('Região ou bairro', first: true),
              JCells(
                children: [
                  JRow(
                    title: 'Todas as regiões',
                    trailing: _f.regiao == null
                        ? Icon(Icons.check_rounded, color: p.tint)
                        : null,
                    onTap: () => Navigator.of(ctx).pop(''),
                  ),
                  for (final r in regioes)
                    JRow(
                      title: r,
                      trailing: _f.regiao == r
                          ? Icon(Icons.check_rounded, color: p.tint)
                          : null,
                      onTap: () => Navigator.of(ctx).pop(r),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    });
    if (escolhida == null) return;
    setState(() {
      _f = escolhida.isEmpty
          ? _f.copyWith(limparRegiao: true)
          : _f.copyWith(regiao: escolhida);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final n = widget.controller.quantasCom(_f);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: JSheetSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filtros',
                    style: AppTypography.displayMedium.copyWith(color: p.fg),
                  ),
                ),
                JPressable(
                  onTap: _f.vazio
                      ? null
                      : () {
                          _min.clear();
                          _max.clear();
                          setState(() => _f = const FiltrosDoMapa());
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Limpar',
                      style: AppTypography.callout.copyWith(
                        color: _f.vazio ? p.fg3 : p.tint,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const JSheetHeading('Região ou bairro'),
                    JCells(
                      children: [
                        JRow(
                          title: _f.regiao ?? 'Todas as regiões',
                          trailing: Icon(
                            Icons.unfold_more_rounded,
                            size: 20,
                            color: p.fg3,
                          ),
                          onTap: () => unawaited(_escolherRegiao()),
                        ),
                      ],
                    ),
                    const JSheetHeading('Tipos de materiais'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in MaterialCat.values)
                          JChip(
                            c.label,
                            selected: _f.materiais.contains(c),
                            icon: _f.materiais.contains(c)
                                ? Icons.check_rounded
                                : null,
                            onTap: () => setState(() {
                              final novo = {..._f.materiais};
                              novo.contains(c) ? novo.remove(c) : novo.add(c);
                              _f = _f.copyWith(materiais: novo);
                            }),
                          ),
                      ],
                    ),
                    const JSheetHeading('Quantidade aproximada (kg)'),
                    JFieldGroup(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: JTextField(
                                label: 'Mínimo',
                                controller: _min,
                                hint: '0',
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => _quantidade(),
                              ),
                            ),
                            Container(width: 1, height: 36, color: p.sep),
                            Expanded(
                              child: JTextField(
                                label: 'Máximo',
                                controller: _max,
                                hint: 'sem limite',
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => _quantidade(),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // O que quem compra procura: buscar com transporte
                    // próprio, receber do vendedor ou ter transportadora.
                    const JSheetHeading('Transporte'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in Modalidade.values)
                          JChip(
                            rotuloDoFiltro(m),
                            selected: _f.modalidades.contains(m),
                            icon: _f.modalidades.contains(m)
                                ? Icons.check_rounded
                                : null,
                            onTap: () => setState(() {
                              final novo = {..._f.modalidades};
                              novo.contains(m) ? novo.remove(m) : novo.add(m);
                              _f = _f.copyWith(modalidades: novo);
                            }),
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
                bottom: MediaQuery.paddingOf(context).bottom + 8,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 10,
                    child: JButton(
                      'Limpar',
                      kind: JButtonKind.alt,
                      size: JButtonSize.capsule,
                      onPressed: () =>
                          Navigator.of(context).pop(const FiltrosDoMapa()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 15,
                    child: JButton(
                      n == 1 ? 'Ver 1 oferta' : 'Ver $n ofertas',
                      size: JButtonSize.capsule,
                      onPressed: () => Navigator.of(context).pop(_f),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O que a busca devolve para quem a abriu.
sealed class AcaoDaBusca {
  const AcaoDaBusca();
}

class FiltrarPorMaterial extends AcaoDaBusca {
  const FiltrarPorMaterial(this.categoria);
  final MaterialCat categoria;
}

class AbrirOferta extends AcaoDaBusca {
  const AbrirOferta(this.oferta);
  final Oferta oferta;
}

class AbrirEmpresa extends AcaoDaBusca {
  const AbrirEmpresa(this.ofertas);
  final List<Oferta> ofertas;
}

/// Busca (tela 3.3): procura em materiais, empresas e ofertas ao mesmo tempo
/// e guarda as buscas recentes neste aparelho.
Future<AcaoDaBusca?> mostrarBusca(
  BuildContext context,
  MapaController controller,
) => _folha<AcaoDaBusca>(context, (_) => _BuscaSheet(controller: controller));

class _BuscaSheet extends StatefulWidget {
  const _BuscaSheet({required this.controller});

  final MapaController controller;

  @override
  State<_BuscaSheet> createState() => _BuscaSheetState();
}

class _BuscaSheetState extends State<_BuscaSheet> {
  static const _chaveRecentes = 'mapa.buscas_recentes';
  final _campo = TextEditingController();
  List<String> _recentes = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_carregarRecentes());
  }

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  Future<void> _carregarRecentes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(
          () => _recentes = prefs.getStringList(_chaveRecentes) ?? const [],
        );
      }
    } on Exception {
      // Histórico é conforto: sem ele a busca funciona do mesmo jeito.
    }
  }

  Future<void> _guardar(String texto) async {
    final t = texto.trim();
    if (t.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final lista = [t, ..._recentes.where((r) => r != t)].take(5).toList();
      await prefs.setStringList(_chaveRecentes, lista);
    } on Exception {
      // Idem.
    }
  }

  void _fechar(AcaoDaBusca acao) {
    unawaited(_guardar(_campo.text));
    Navigator.of(context).pop(acao);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final texto = _campo.text;
    final r = widget.controller.resultadoDaBusca(texto);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      child: JSheetSurface(
        grabber: false,
        child: Padding(
          padding: EdgeInsets.only(
            top: 14,
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: p.fill,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded, size: 20, color: p.fg2),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: _campo,
                              autofocus: true,
                              onChanged: (_) => setState(() {}),
                              textInputAction: TextInputAction.search,
                              cursorColor: p.tint,
                              style: AppTypography.bodyLarge.copyWith(
                                color: p.fg,
                              ),
                              decoration: InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                                hintText: 'Buscar material ou empresa',
                                hintStyle: AppTypography.bodyLarge.copyWith(
                                  color: p.fg2,
                                ),
                              ),
                            ),
                          ),
                          if (texto.isNotEmpty)
                            JPressable(
                              onTap: () => setState(_campo.clear),
                              semanticLabel: 'Limpar busca',
                              child: Icon(
                                Icons.cancel_rounded,
                                size: 20,
                                color: p.fg2,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  JPressable(
                    onTap: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancelar',
                      style: AppTypography.bodyLarge.copyWith(color: p.tint),
                    ),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 16,
                  ),
                  child: texto.trim().isEmpty
                      ? _recentesLista(p)
                      : r.vazio
                      ? const JEmpty(
                          icon: Icons.search_off_rounded,
                          title: 'Nada encontrado',
                          text:
                              'Tente outro nome de material, de empresa ou de '
                              'oferta.',
                        )
                      : _resultados(p, r),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentesLista(JPalette p) {
    if (_recentes.isEmpty) {
      return const JEmpty(
        icon: Icons.search_rounded,
        title: 'Busque no mapa',
        text: 'Digite um material, uma empresa ou o nome de uma oferta.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JSheetHeading('Recentes'),
        JCells(
          children: [
            for (final t in _recentes)
              JRow(
                leading: Icon(Icons.history_rounded, color: p.fg2),
                title: t,
                onTap: () => setState(() => _campo.text = t),
              ),
          ],
        ),
      ],
    );
  }

  Widget _resultados(JPalette p, ResultadoDaBusca r) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (r.materiais.isNotEmpty) ...[
        const JSheetHeading('Materiais'),
        JCells(
          dividerInset: 70,
          children: [
            for (final (cat, n) in r.materiais)
              JRow(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                leading: JTile(
                  icon: cat.icone,
                  background: coresDoMaterial(p, cat.tipo).fundo,
                  foreground: coresDoMaterial(p, cat.tipo).cor,
                ),
                title: cat.label,
                subtitle: n == 1 ? '1 oferta no mapa' : '$n ofertas no mapa',
                chevron: true,
                onTap: () => _fechar(FiltrarPorMaterial(cat)),
              ),
          ],
        ),
      ],
      if (r.empresas.isNotEmpty) ...[
        const JSheetHeading('Empresas'),
        JCells(
          dividerInset: 70,
          children: [
            for (final ofertas in r.empresas)
              JRow(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                leading: JAvatar(
                  iniciais(ofertas.first.geradorNome),
                  size: 40,
                  kind: JAvatarKind.verde,
                ),
                title: ofertas.first.geradorNome,
                subtitle:
                    '${ofertas.first.lugar.isEmpty ? '' : '${ofertas.first.lugar} · '}'
                    '${ofertas.length == 1 ? '1 oferta' : '${ofertas.length} ofertas'}',
                chevron: true,
                onTap: () => _fechar(AbrirEmpresa(ofertas)),
              ),
          ],
        ),
      ],
      if (r.ofertas.isNotEmpty) ...[
        const JSheetHeading('Ofertas'),
        JCells(
          dividerInset: 70,
          children: [
            for (final o in r.ofertas)
              OfertaRow(
                oferta: o,
                distanciaKm: widget.controller.distanciaDe(o),
                onTap: () => _fechar(AbrirOferta(o)),
              ),
          ],
        ),
      ],
    ],
  );
}

/// Bolha com vários anúncios no mesmo ponto (tela 3.4): abre como lista.
Future<Oferta?> mostrarGrupo(
  BuildContext context, {
  required List<Oferta> ofertas,
  required double? Function(Oferta) distancia,
}) => _folha<Oferta>(context, (ctx) {
  final p = ctx.j;
  final primeira = ofertas.first;
  return ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
    child: JSheetSurface(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(ctx).bottom + 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${ofertas.length} ofertas neste ponto',
                        style: AppTypography.displayMedium.copyWith(
                          color: p.fg,
                          fontSize: 22,
                          height: 27 / 22,
                        ),
                      ),
                      Text(
                        primeira.lugar.isEmpty
                            ? primeira.regiao
                            : '${primeira.regiao}, ${primeira.lugar}',
                        style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                      ),
                    ],
                  ),
                ),
                JCircleButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Fechar',
                  foreground: p.fg2,
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            JCells(
              dividerInset: 70,
              children: [
                for (final o in ofertas)
                  OfertaRow(
                    oferta: o,
                    distanciaKm: distancia(o),
                    onTap: () => Navigator.of(ctx).pop(o),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
});
