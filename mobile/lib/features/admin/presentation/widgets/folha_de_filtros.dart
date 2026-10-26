import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/fields.dart';
import '../../../../core/ui/nav.dart';

/// Um filtro de uma folha de filtros.
sealed class ItemDeFiltro {
  const ItemDeFiltro(this.chave, this.titulo);

  /// O nome do filtro no mapa que a folha devolve.
  final String chave;
  final String titulo;
}

/// Uma escolha entre opções (período, método, situação).
class GrupoDeFiltro extends ItemDeFiltro {
  const GrupoDeFiltro(super.chave, super.titulo, this.opcoes, {this.padrao});

  /// `(valor, rótulo)`; o valor vazio é "qualquer".
  final List<(String valor, String rotulo)> opcoes;

  /// O valor de "Limpar filtros" (o primeiro, se não houver).
  final String? padrao;

  String get valorPadrao => padrao ?? opcoes.first.$1;
}

/// Várias escolhas ao mesmo tempo (as ações da trilha). O valor devolvido é a
/// lista das escolhidas separada por vírgula, como a API a espera.
class EscolhasDeFiltro extends ItemDeFiltro {
  const EscolhasDeFiltro(super.chave, super.titulo, this.opcoes);

  final List<(String valor, String rotulo)> opcoes;
}

/// Um texto livre (trecho do caminho, número da conta).
class CampoDeFiltro extends ItemDeFiltro {
  const CampoDeFiltro(
    super.chave,
    super.titulo, {
    this.dica,
    this.numerico = false,
  });

  final String? dica;
  final bool numerico;
}

/// Uma opção de ligar e desligar (só falhas, só ações de administrador).
class InterruptorDeFiltro extends ItemDeFiltro {
  const InterruptorDeFiltro(super.chave, super.titulo);
}

/// A folha de filtros de uma lista: devolve o que a pessoa escolheu (texto
/// vazio = sem filtro; interruptor ligado = `'sim'`), ou `null` se fechou sem
/// aplicar. Quem chama traduz para os parâmetros da API.
Future<Map<String, String>?> mostrarFiltrosAdmin(
  BuildContext context, {
  required String titulo,
  required List<ItemDeFiltro> itens,
  required Map<String, String> atuais,
}) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    barrierColor: context.j.dim,
    builder: (ctx) =>
        _FolhaDeFiltros(titulo: titulo, itens: itens, atuais: atuais),
  );
}

class _FolhaDeFiltros extends StatefulWidget {
  const _FolhaDeFiltros({
    required this.titulo,
    required this.itens,
    required this.atuais,
  });

  final String titulo;
  final List<ItemDeFiltro> itens;
  final Map<String, String> atuais;

  @override
  State<_FolhaDeFiltros> createState() => _FolhaDeFiltrosState();
}

class _FolhaDeFiltrosState extends State<_FolhaDeFiltros> {
  late final Map<String, String> _valores = Map.of(widget.atuais);
  final Map<String, TextEditingController> _campos = {};

  @override
  void initState() {
    super.initState();
    for (final item in widget.itens) {
      if (item is CampoDeFiltro) {
        _campos[item.chave] = TextEditingController(
          text: widget.atuais[item.chave] ?? '',
        );
      }
    }
  }

  @override
  void dispose() {
    for (final c in _campos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _resultado() => {
    for (final item in widget.itens)
      item.chave: item is CampoDeFiltro
          ? _campos[item.chave]!.text.trim()
          : (_valores[item.chave] ?? ''),
  };

  void _limpar() {
    setState(() {
      for (final item in widget.itens) {
        _valores[item.chave] = item is GrupoDeFiltro ? item.valorPadrao : '';
        _campos[item.chave]?.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: JSheetSurface(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JSheetHeader(
                  title: widget.titulo,
                  subtitle: 'Escolha o que mostrar na lista.',
                  onClose: () => Navigator.of(context).pop(),
                ),
                for (final item in widget.itens) ...[
                  const SizedBox(height: 16),
                  switch (item) {
                    GrupoDeFiltro() => _grupo(item, p),
                    EscolhasDeFiltro() => _escolhas(item, p),
                    CampoDeFiltro() => _campo(item),
                    InterruptorDeFiltro() => _interruptor(item, p),
                  },
                ],
                const SizedBox(height: 20),
                JButton(
                  'Aplicar',
                  size: JButtonSize.capsule,
                  onPressed: () => Navigator.of(context).pop(_resultado()),
                ),
                const SizedBox(height: 8),
                JButton(
                  'Limpar filtros',
                  kind: JButtonKind.alt,
                  size: JButtonSize.capsule,
                  onPressed: _limpar,
                ),
                SizedBox(height: MediaQuery.paddingOf(context).bottom + 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _grupo(GrupoDeFiltro g, JPalette p) {
    final atual = _valores[g.chave] ?? g.opcoes.first.$1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          g.titulo.toUpperCase(),
          style: AppTypography.labelSmall.copyWith(color: p.fg2),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in g.opcoes)
              JChip(
                o.$2,
                selected: atual == o.$1,
                onTap: () => setState(() => _valores[g.chave] = o.$1),
              ),
          ],
        ),
      ],
    );
  }

  Widget _escolhas(EscolhasDeFiltro e, JPalette p) {
    final marcadas = (_valores[e.chave] ?? '')
        .split(',')
        .where((v) => v.isNotEmpty)
        .toSet();
    void alternar(String valor) => setState(() {
      if (!marcadas.remove(valor)) marcadas.add(valor);
      // Na ordem das opções, para o valor ser sempre o mesmo.
      _valores[e.chave] = [
        for (final o in e.opcoes)
          if (marcadas.contains(o.$1)) o.$1,
      ].join(',');
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${e.titulo.toUpperCase()} (NENHUMA = TODAS)',
          style: AppTypography.labelSmall.copyWith(color: p.fg2),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in e.opcoes)
              JChip(
                o.$2,
                selected: marcadas.contains(o.$1),
                onTap: () => alternar(o.$1),
              ),
          ],
        ),
      ],
    );
  }

  Widget _campo(CampoDeFiltro c) => JFieldGroup(
    children: [
      JTextField(
        label: c.titulo,
        hint: c.dica,
        controller: _campos[c.chave],
        keyboardType: c.numerico ? TextInputType.number : TextInputType.text,
      ),
    ],
  );

  Widget _interruptor(InterruptorDeFiltro i, JPalette p) {
    final ligado = (_valores[i.chave] ?? '') == 'sim';
    return Row(
      children: [
        Expanded(
          child: Text(
            i.titulo,
            style: AppTypography.bodyLarge.copyWith(color: p.fg),
          ),
        ),
        JSwitch(
          value: ligado,
          onChanged: (v) => setState(() => _valores[i.chave] = v ? 'sim' : ''),
        ),
      ],
    );
  }
}
