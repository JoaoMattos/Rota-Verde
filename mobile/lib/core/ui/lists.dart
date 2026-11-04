import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';

/// Cabeçalho de seção de lista agrupada: caixa alta, cinza, 13 pt.
class JSectionHeader extends StatelessWidget {
  const JSectionHeader(this.text, {super.key, this.padding});

  final String text;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding ?? const EdgeInsets.fromLTRB(32, 0, 32, 6),
    child: Text(
      text.toUpperCase(),
      style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
    ),
  );
}

/// Nota abaixo de um grupo.
class JSectionFooter extends StatelessWidget {
  const JSectionFooter(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 7, 32, 0),
    child: Text(
      text,
      style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
    ),
  );
}

/// Lista agrupada do iOS: cartão branco de canto 12 com linhas separadas por
/// fio. [dividerInset] é o recuo do fio (alinha com o texto, depois do ícone).
class JGroup extends StatelessWidget {
  const JGroup({
    super.key,
    required this.children,
    this.dividerInset = 16,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 22),
    this.color,
    this.radius = 12,
  });

  final List<Widget> children;
  final double dividerInset;
  final EdgeInsetsGeometry margin;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final linhas = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        linhas.add(
          Padding(
            padding: EdgeInsets.only(left: dividerInset),
            child: Container(height: 1, color: p.sep),
          ),
        );
      }
      linhas.add(children[i]);
    }
    return Padding(
      padding: margin,
      child: Container(
        decoration: BoxDecoration(
          color: color ?? p.card,
          borderRadius: BorderRadius.circular(radius),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: linhas),
      ),
    );
  }
}

/// Grupo translúcido de dentro de uma folha (`cells` no desenho): canto 16 e
/// fundo `cell`.
class JCells extends StatelessWidget {
  const JCells({
    super.key,
    required this.children,
    this.solid = false,
    this.dividerInset = 14,
    this.margin = EdgeInsets.zero,
  });

  final List<Widget> children;

  /// `true` usa o branco do card em vez do vidro (formulários).
  final bool solid;
  final double dividerInset;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JGroup(
      margin: margin,
      color: solid ? p.card : p.cell,
      radius: 16,
      dividerInset: dividerInset,
      children: children,
    );
  }
}

/// Linha de lista: ícone ou quadrinho à esquerda, título, subtítulo, valor e
/// seta à direita. Mínimo de 44 pt de altura.
class JRow extends StatelessWidget {
  const JRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.value,
    this.valueSub,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.destructive = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final String? value;
  final String? valueSub;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final bool destructive;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final linha = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: padding,
        // O valor da direita nunca passa de metade da linha: com a letra do
        // aparelho maior (ou um e-mail comprido), ele quebra em vez de empurrar
        // o título para fora da tela.
        child: LayoutBuilder(
          builder: (context, caixa) => Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.bodyLarge.copyWith(
                        color: destructive ? p.bad : p.fg,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                      ),
                  ],
                ),
              ),
              if (value != null || valueSub != null) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: caixa.maxWidth / 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (value != null)
                        Text(
                          value!,
                          textAlign: TextAlign.end,
                          style: AppTypography.bodyLarge.copyWith(color: p.fg2),
                        ),
                      if (valueSub != null)
                        Text(
                          valueSub!,
                          textAlign: TextAlign.end,
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                    ],
                  ),
                ),
              ],
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (chevron)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  // Encosta a seta na borda do cartão, como no iOS.
                  child: Transform.translate(
                    offset: const Offset(6, 0),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: p.fg3,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return linha;
    return JPressable(onTap: onTap, semanticLabel: title, child: linha);
  }
}

/// Pares "rótulo → valor" de uma ficha (`kvr` no desenho): rótulo cinza à
/// esquerda, valor médio à direita.
class JKeyValues extends StatelessWidget {
  const JKeyValues({super.key, required this.items, this.padding});

  final List<JKeyValue> items;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    items[i].label,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child:
                          items[i].widget ??
                          Text(
                            items[i].value ?? '',
                            textAlign: TextAlign.right,
                            style: items[i].strong
                                ? AppTypography.titleMedium.copyWith(
                                    color: items[i].color ?? p.fg,
                                  )
                                : AppTypography.bodyMedium.copyWith(
                                    color: items[i].color ?? p.fg,
                                    fontVariations: const [
                                      FontVariation('wght', 500),
                                    ],
                                  ),
                          ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class JKeyValue {
  const JKeyValue(
    this.label, {
    this.value,
    this.widget,
    this.strong = false,
    this.color,
  });

  final String label;
  final String? value;
  final Widget? widget;
  final bool strong;
  final Color? color;
}

/// Faixa de três indicadores (nota, distância, ofertas).
class JKpiStrip extends StatelessWidget {
  const JKpiStrip({super.key, required this.items});

  final List<JKpi> items;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: p.cell,
        borderRadius: BorderRadius.circular(16),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(width: 1, color: p.sep),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        items[i].label.toUpperCase(),
                        style: AppTypography.labelSmall.copyWith(color: p.fg2),
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              items[i].value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.kpi.copyWith(color: p.fg),
                            ),
                          ),
                          if (items[i].icon != null) ...[
                            const SizedBox(width: 3),
                            Icon(
                              items[i].icon,
                              size: 18,
                              color: const Color(0xFFE58A00),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class JKpi {
  const JKpi(this.label, this.value, {this.icon});

  final String label;
  final String value;
  final IconData? icon;
}
