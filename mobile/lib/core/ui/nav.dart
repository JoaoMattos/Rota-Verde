import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';
import 'glass.dart';
import 'tiles.dart';

/// Barra de navegação de 44 pt: "voltar" à esquerda (com o nome da tela de
/// onde veio), título no centro, ações à direita.
class JNavBar extends StatelessWidget {
  const JNavBar({
    super.key,
    this.title,
    this.back,
    this.onBack,
    this.actions = const [],
    this.leading,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final String? title;

  /// Texto ao lado da seta de voltar; `null` esconde a seta.
  final String? back;
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// Substitui a seta de voltar (por exemplo o seletor de papel).
  final Widget? leading;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return SizedBox(
      height: 44,
      child: Padding(
        padding: padding,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 90),
                child: Text(
                  title!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleMedium.copyWith(color: p.fg),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child:
                  leading ??
                  (back == null
                      ? const SizedBox.shrink()
                      : JPressable(
                          onTap: onBack ?? () => Navigator.maybePop(context),
                          semanticLabel: 'Voltar',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.chevron_left_rounded,
                                size: 32,
                                color: p.tint,
                              ),
                              Text(
                                back!,
                                style: AppTypography.bodyLarge.copyWith(
                                  color: p.tint,
                                ),
                              ),
                            ],
                          ),
                        )),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
          ],
        ),
      ),
    );
  }
}

/// Texto de ação da barra de navegação ("Salvar", "Fechar").
class JNavAction extends StatelessWidget {
  const JNavAction(this.label, {super.key, this.onTap, this.bold = false});

  final String label;
  final VoidCallback? onTap;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JPressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Text(
          label,
          style: AppTypography.bodyLarge.copyWith(
            color: onTap == null ? p.fg3 : p.tint,
            fontVariations: [FontVariation('wght', bold ? 600 : 400)],
          ),
        ),
      ),
    );
  }
}

/// Título grande de tela, com subtítulo opcional.
class JLargeTitle extends StatelessWidget {
  const JLargeTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.padding = const EdgeInsets.fromLTRB(16, 2, 16, 8),
    this.size,
  });

  final String title;
  final String? subtitle;
  final EdgeInsetsGeometry padding;

  /// Tamanho do título, quando a tela pede menos de 34 pt.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.displayLarge.copyWith(
              color: p.fg,
              fontSize: size,
              height: size == null ? null : (size! + 6) / size!,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            ),
        ],
      ),
    );
  }
}

/// Item da barra de abas.
class JTabItem {
  const JTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badge = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Número de itens novos; zero não mostra selo.
  final int badge;
}

/// Barra de abas flutuante, em vidro (estilo do iOS 26). Cinco abas no máximo,
/// rótulo de uma palavra.
class JTabBar extends StatelessWidget {
  const JTabBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  final List<JTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final baixo = math.max(MediaQuery.viewPaddingOf(context).bottom - 10, 14.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, baixo),
      child: SizedBox(
        height: 62,
        child: GlassPanel(
          radius: BorderRadius.circular(31),
          blur: 26,
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _Aba(
                    item: items[i],
                    selected: i == index,
                    onTap: () => onChanged(i),
                    palette: p,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Aba extends StatelessWidget {
  const _Aba({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.palette,
  });

  final JTabItem item;
  final bool selected;
  final VoidCallback onTap;
  final JPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final cor = selected ? p.tint : p.fg2;
    return Semantics(
      button: true,
      selected: selected,
      label: item.badge > 0 ? '${item.label}, ${item.badge} novas' : item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: selected ? p.tintBg : Colors.transparent,
            borderRadius: BorderRadius.circular(27),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? item.selectedIcon : item.icon,
                    size: 24,
                    color: cor,
                  ),
                  Text(
                    item.label,
                    maxLines: 1,
                    style: AppTypography.tab.copyWith(
                      color: cor,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                ],
              ),
              if (item.badge > 0)
                Positioned(
                  top: 3,
                  right: 0,
                  left: 28,
                  child: Align(
                    alignment: Alignment.topCenter,
                    // `Container(alignment:)` abriria o selo até a largura toda
                    // da aba; o Center com `widthFactor` o mantém do tamanho
                    // do número.
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 17),
                      height: 17,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: p.bad,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          item.badge > 99 ? '99+' : '${item.badge}',
                          style: AppTypography.pill.copyWith(
                            color: Colors.white,
                            fontSize: 11,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Alça no topo da folha (36 × 5).
class JGrabber extends StatelessWidget {
  const JGrabber({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 36,
      height: 5,
      margin: const EdgeInsets.only(top: 6, bottom: 12),
      decoration: BoxDecoration(
        color: context.j.fg3,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

/// A folha de vidro (canto de 34 pt em cima) que sobe sobre o mapa e sobre as
/// telas modais. Quem usa põe o conteúdo em [child]; a alça já vem.
class JSheetSurface extends StatelessWidget {
  const JSheetSurface({
    super.key,
    required this.child,
    this.grabber = true,
    this.fillHeight = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final Widget child;
  final bool grabber;

  /// `true` ocupa a altura que recebe (folha arrastável sobre o mapa); `false`
  /// tem a altura do conteúdo (folha modal).
  final bool fillHeight;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return GlassPanel(
      radius: const BorderRadius.vertical(top: Radius.circular(34)),
      color: p.glass2,
      blur: 34,
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (grabber) const JGrabber(),
            if (fillHeight) Expanded(child: child) else Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

/// Cabeçalho de uma folha: título grande, subtítulo de uma linha e o botão de
/// fechar. [tag] vai ao lado do título (a tarja SIMULADO do pagamento).
class JSheetHeader extends StatelessWidget {
  const JSheetHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onClose,
    this.tag,
  });

  final String title;
  final String subtitle;
  final VoidCallback onClose;
  final Widget? tag;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: AppTypography.displayMedium.copyWith(color: p.fg),
                    ),
                  ),
                  if (tag != null) tag!,
                ],
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
            ],
          ),
        ),
        JCircleButton(
          icon: Icons.close_rounded,
          tooltip: 'Fechar',
          foreground: p.fg2,
          onTap: onClose,
        ),
      ],
    );
  }
}

/// Título de seção dentro de folha (20 pt).
class JSheetHeading extends StatelessWidget {
  const JSheetHeading(this.text, {super.key, this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(2, first ? 4 : 16, 2, 8),
    child: Text(
      text,
      style: AppTypography.titleLarge.copyWith(color: context.j.fg),
    ),
  );
}
