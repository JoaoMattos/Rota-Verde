import 'package:flutter/cupertino.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// Toque com resposta de iOS: o conteúdo escurece enquanto o dedo está em cima,
/// sem ondulação. Base dos botões e das linhas tocáveis.
class JPressable extends StatefulWidget {
  const JPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;

  @override
  State<JPressable> createState() => _JPressableState();
}

class _JPressableState extends State<JPressable> {
  bool _apertado = false;

  void _set(bool v) {
    if (_apertado != v && mounted) setState(() => _apertado = v);
  }

  @override
  Widget build(BuildContext context) {
    final ativo = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: true,
      enabled: ativo,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: ativo ? (_) => _set(true) : null,
        onTapUp: ativo ? (_) => _set(false) : null,
        onTapCancel: ativo ? () => _set(false) : null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 90),
          opacity: _apertado ? 0.6 : 1,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Aparência do botão.
enum JButtonKind {
  /// Verde cheio: a ação principal da tela.
  primary,

  /// Verde suave: ação secundária que continua na família da marca.
  tonal,

  /// Cinza: voltar, cancelar, ação neutra.
  alt,

  /// Vermelho suave: recusar, desistir, sair.
  danger,
}

/// Tamanho do botão.
enum JButtonSize {
  /// 50 pt, canto de 14: formulário e rodapé.
  large(50, 14, 21),

  /// 50 pt, em cápsula: rodapé de folha.
  capsule(50, 25, 21),

  /// 42 pt, em cápsula: ação dentro de card.
  medium(42, 21, 19),

  /// 36 pt, em cápsula: ação dentro de linha.
  small(36, 18, 18);

  const JButtonSize(this.altura, this.raio, this.icone);
  final double altura;
  final double raio;
  final double icone;
}

/// O botão do visual J. Desabilitado (sem [onPressed]) fica a 40% de opacidade;
/// com [loading] troca o ícone por um indicador e ignora o toque.
class JButton extends StatelessWidget {
  const JButton(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.kind = JButtonKind.primary,
    this.size = JButtonSize.large,
    this.block = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final JButtonKind kind;
  final JButtonSize size;

  /// `true` ocupa a largura toda; `false` fica do tamanho do conteúdo.
  final bool block;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final (fundo, cor) = switch (kind) {
      JButtonKind.primary => (p.tint, p.tintInk),
      JButtonKind.tonal => (p.tintBg, p.tint),
      JButtonKind.alt => (p.fill, p.fg),
      JButtonKind.danger => (p.badBg, p.bad),
    };
    final pequeno = size == JButtonSize.small || size == JButtonSize.medium;
    final estilo =
        (pequeno ? AppTypography.buttonSmall : AppTypography.button).copyWith(
          color: cor,
        );
    final habilitado = onPressed != null && !loading;

    final conteudo = Row(
      mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CupertinoActivityIndicator(color: cor),
            ),
          )
        else if (icon != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Icon(icon, size: size.icone, color: cor),
          ),
        Flexible(
          child: Text(
            label,
            style: estilo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    return Opacity(
      opacity: onPressed == null && !loading ? 0.4 : 1,
      child: JPressable(
        onTap: habilitado ? onPressed : null,
        semanticLabel: label,
        child: Container(
          height: size.altura,
          padding: EdgeInsets.symmetric(horizontal: pequeno ? 14 : 20),
          decoration: BoxDecoration(
            color: fundo,
            borderRadius: BorderRadius.circular(size.raio),
          ),
          child: conteudo,
        ),
      ),
    );
  }
}
