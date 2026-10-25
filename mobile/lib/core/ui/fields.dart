import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';

/// Campo de texto do visual J: o rótulo pequeno em cima, o valor embaixo, e um
/// anel verde (foco) ou vermelho (erro) de 2 pt. Fica dentro de um [JFieldGroup]
/// (ou de `JCells(solid: true)`), que dá o fundo e o fio entre campos.
class JTextField extends StatefulWidget {
  const JTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.error,
    this.keyboardType,
    this.textInputAction,
    this.obscure = false,
    this.maxLines = 1,
    this.enabled = true,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.autofillHints,
    this.suffix,
    this.focusNode,
    this.textCapitalization = TextCapitalization.none,
    this.maxLength,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? error;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscure;
  final int maxLines;
  final bool enabled;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final Widget? suffix;
  final FocusNode? focusNode;
  final TextCapitalization textCapitalization;
  final int? maxLength;

  @override
  State<JTextField> createState() => _JTextFieldState();
}

class _JTextFieldState extends State<JTextField> {
  late final FocusNode _foco = widget.focusNode ?? FocusNode();
  bool _focado = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(_mudou);
  }

  void _mudou() {
    if (mounted && _focado != _foco.hasFocus) {
      setState(() => _focado = _foco.hasFocus);
    }
  }

  @override
  void dispose() {
    _foco.removeListener(_mudou);
    if (widget.focusNode == null) _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final comErro = widget.error != null;
    final anel = comErro ? p.bad : (_focado ? p.tint : Colors.transparent);
    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        // A borda existe sempre (transparente quando não há anel): se ela
        // aparecesse só com foco, a estrutura do widget mudaria no toque, o
        // campo de texto seria recriado e o teclado perderia a conexão.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: anel, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.error ?? widget.label,
              style: AppTypography.fieldLabel.copyWith(
                color: comErro ? p.bad : p.fg2,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _foco,
                    enabled: widget.enabled,
                    obscureText: widget.obscure,
                    maxLines: widget.obscure ? 1 : widget.maxLines,
                    maxLength: widget.maxLength,
                    keyboardType: widget.keyboardType,
                    textInputAction: widget.textInputAction,
                    textCapitalization: widget.textCapitalization,
                    inputFormatters: widget.inputFormatters,
                    autofillHints: widget.autofillHints,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                    cursorColor: p.tint,
                    style: AppTypography.bodyLarge.copyWith(color: p.fg),
                    decoration: InputDecoration(
                      isDense: true,
                      isCollapsed: true,
                      border: InputBorder.none,
                      counterText: '',
                      contentPadding: const EdgeInsets.only(top: 1, bottom: 1),
                      hintText: widget.hint,
                      hintStyle: AppTypography.bodyLarge.copyWith(
                        color: p.fg3,
                      ),
                    ),
                  ),
                ),
                if (widget.suffix != null) widget.suffix!,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Grupo de campos: cartão branco de canto 16 com fio entre os campos.
class JFieldGroup extends StatelessWidget {
  const JFieldGroup({
    super.key,
    required this.children,
    this.margin = EdgeInsets.zero,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final linhas = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        linhas.add(
          Padding(
            padding: const EdgeInsets.only(left: 14),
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
          color: p.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(children: linhas),
      ),
    );
  }
}

/// Controle segmentado (abas internas, Claro/Escuro/Sistema).
class JSegmented extends StatelessWidget {
  const JSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: Semantics(
                  button: true,
                  selected: i == index,
                  label: labels[i],
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == index ? p.segOn : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: i == index
                          ? const [
                              BoxShadow(
                                color: Color(0x1F000000),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.chip.copyWith(
                        fontSize: 13,
                        color: p.fg,
                        fontVariations: [
                          FontVariation('wght', i == index ? 600 : 500),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Chip de filtro (32 pt): cinza quando solto, verde quando ligado.
class JChip extends StatelessWidget {
  const JChip(
    this.label, {
    super.key,
    this.selected = false,
    this.icon,
    this.onTap,
    this.dot,
  });

  final String label;
  final bool selected;
  final IconData? icon;
  final VoidCallback? onTap;

  /// Bolinha colorida antes do texto (estado da oferta no filtro do mapa).
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final fundo = selected ? p.tint : p.fill;
    final cor = selected ? p.tintInk : p.fg;
    return JPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: fundo,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            if (icon != null) ...[
              Icon(icon, size: 17, color: cor),
              const SizedBox(width: 4),
            ],
            Text(label, style: AppTypography.chip.copyWith(color: cor)),
          ],
        ),
      ),
    );
  }
}

/// Cartão de opção com botão de rádio (`opt` no desenho): modalidade de preço,
/// como o material sai, horário.
class JOptionCard extends StatelessWidget {
  const JOptionCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.selected,
    this.onTap,
    this.trailing,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final String? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JPressable(
      onTap: onTap,
      semanticLabel: title,
      child: Semantics(
        selected: selected,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? p.tintBg : p.cell,
            borderRadius: BorderRadius.circular(14),
            border: selected ? Border.all(color: p.tint, width: 2) : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Radio(selected: selected),
              const SizedBox(width: 12),
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.callout.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: AppTypography.footnote.copyWith(color: p.fg2),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Text(
                  trailing!,
                  style: AppTypography.callout.copyWith(
                    color: p.fg,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      width: 22,
      height: 22,
      margin: const EdgeInsets.only(top: 1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? p.tint : p.fg3, width: 2),
      ),
      child: selected
          ? Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: p.tint, shape: BoxShape.circle),
            )
          : null,
    );
  }
}

/// Caixa de seleção quadrada (22 pt).
class JCheck extends StatelessWidget {
  const JCheck({super.key, required this.checked, this.onChanged});

  final bool checked;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JPressable(
      onTap: onChanged == null ? null : () => onChanged!(!checked),
      child: Semantics(
        checked: checked,
        child: Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: checked ? p.tint : null,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: checked ? p.tint : p.fg3, width: 2),
          ),
          child: checked
              ? Icon(Icons.check_rounded, size: 16, color: p.tintInk)
              : null,
        ),
      ),
    );
  }
}

/// Interruptor do iOS, no verde da marca.
class JSwitch extends StatelessWidget {
  const JSwitch({super.key, required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return CupertinoSwitch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: p.tint,
      inactiveTrackColor: p.fill,
    );
  }
}
