import 'package:flutter/material.dart';

import '../format/datas.dart';
import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';

/// Calendário do mês (`cal` no desenho): os dias com janela livre ganham um
/// ponto, e os sem janela ficam apagados e não respondem ao toque.
class JCalendar extends StatelessWidget {
  const JCalendar({
    super.key,
    required this.mes,
    required this.disponiveis,
    required this.selecionado,
    required this.onSelecionar,
    required this.onMes,
    this.hoje,
  });

  /// Qualquer dia do mês mostrado.
  final DateTime mes;

  /// Dias (só a data) com pelo menos uma janela.
  final Set<DateTime> disponiveis;
  final DateTime? selecionado;
  final ValueChanged<DateTime> onSelecionar;

  /// Pede outro mês: -1 anterior, +1 seguinte.
  final ValueChanged<int> onMes;
  final DateTime? hoje;

  static const _semana = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final primeiro = DateTime(mes.year, mes.month);
    final diasNoMes = DateTime(mes.year, mes.month + 1, 0).day;
    // DateTime.weekday: segunda = 1 … domingo = 7. A grade começa no domingo.
    final vazios = primeiro.weekday % 7;
    final celulas = <Widget>[
      for (var i = 0; i < vazios; i++) const SizedBox.shrink(),
      for (var d = 1; d <= diasNoMes; d++)
        _Dia(
          dia: DateTime(mes.year, mes.month, d),
          disponivel: disponiveis.contains(DateTime(mes.year, mes.month, d)),
          selecionado:
              selecionado != null &&
              soData(selecionado!) == DateTime(mes.year, mes.month, d),
          ehHoje:
              hoje != null && soData(hoje!) == DateTime(mes.year, mes.month, d),
          onTap: onSelecionar,
        ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: BoxDecoration(
        color: p.cell,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    mesEAno(mes),
                    style: AppTypography.titleMedium.copyWith(
                      color: p.fg,
                      fontSize: 16,
                    ),
                  ),
                ),
                JPressable(
                  onTap: () => onMes(-1),
                  semanticLabel: 'Mês anterior',
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 24,
                      color: p.tint,
                    ),
                  ),
                ),
                JPressable(
                  onTap: () => onMes(1),
                  semanticLabel: 'Mês seguinte',
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: p.tint,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              for (final s in _semana)
                Expanded(
                  child: Center(
                    child: Text(
                      s,
                      style: AppTypography.labelSmall.copyWith(
                        color: p.fg2,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 2,
            childAspectRatio: 1.15,
            children: celulas,
          ),
        ],
      ),
    );
  }
}

class _Dia extends StatelessWidget {
  const _Dia({
    required this.dia,
    required this.disponivel,
    required this.selecionado,
    required this.ehHoje,
    required this.onTap,
  });

  final DateTime dia;
  final bool disponivel;
  final bool selecionado;
  final bool ehHoje;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cor = selecionado
        ? p.tintInk
        : disponivel
        ? p.fg
        : p.fg3;
    return Semantics(
      button: disponivel,
      selected: selecionado,
      label: '${diaExtenso(dia)}${disponivel ? ', com horários' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disponivel ? () => onTap(dia) : null,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selecionado ? p.tint : null,
              shape: BoxShape.circle,
              border: ehHoje && !selecionado
                  ? Border.all(color: p.tint, width: 1.5)
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '${dia.day}',
                  style: AppTypography.callout.copyWith(
                    color: cor,
                    fontVariations: [
                      FontVariation('wght', selecionado ? 600 : 500),
                    ],
                  ),
                ),
                if (disponivel)
                  Positioned(
                    bottom: 3,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: selecionado ? p.tintInk : p.tint,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
