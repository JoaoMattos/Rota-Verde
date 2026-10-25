import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';

/// Quadrinho com ícone centralizado (44 pt no desenho). Serve de marcador de
/// linha, de cabeça de card e de categoria.
///
/// O ícone é sempre centralizado por [Center] dentro de uma caixa de tamanho
/// fixo. Na página de protótipo, duas regras genéricas de `span` tiravam o
/// `grid` dos quadrinhos e colavam o ícone no canto; aqui isso não tem como
/// acontecer, porque o alinhamento não depende de CSS herdado.
class JTile extends StatelessWidget {
  const JTile({
    super.key,
    required this.icon,
    this.size = 44,
    this.radius = 10,
    this.background,
    this.foreground,
    this.iconSize,
  });

  final IconData icon;
  final double size;
  final double radius;
  final Color? background;
  final Color? foreground;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? p.tintBg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        icon,
        size: iconSize ?? size * 0.55,
        color: foreground ?? p.tint,
      ),
    );
  }
}

/// Tipo de material, para escolher a cor da miniatura.
enum JMaterialKind { plastico, papel, metal, organico, vidro }

/// Fundo e cor do ícone de um tipo de material, na paleta do tema.
({Color fundo, Color cor}) coresDoMaterial(JPalette p, JMaterialKind tipo) =>
    switch (tipo) {
      JMaterialKind.plastico => (fundo: p.blueBg, cor: p.blue),
      JMaterialKind.papel => (fundo: p.warnBg, cor: p.warn),
      JMaterialKind.metal => (fundo: p.fill, cor: p.fg2),
      JMaterialKind.organico => (fundo: p.tintBg, cor: p.tint),
      JMaterialKind.vidro => (
        fundo: const Color.fromRGBO(11, 124, 138, 0.14),
        cor: const Color(0xFF0B7C8A),
      ),
    };

/// Miniatura de uma oferta: quadrado colorido por tipo de material, com o
/// ícone dele. 72 pt (grande) ou 56 pt (pequena).
class JThumb extends StatelessWidget {
  const JThumb({
    super.key,
    required this.icon,
    this.kind = JMaterialKind.plastico,
    this.small = false,
  });

  final IconData icon;
  final JMaterialKind kind;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final cores = coresDoMaterial(context.j, kind);
    return JTile(
      icon: icon,
      size: small ? 56 : 72,
      radius: small ? 12 : 14,
      iconSize: small ? 26 : 30,
      background: cores.fundo,
      foreground: cores.cor,
    );
  }
}

/// Botão redondo de 34 pt (fechar, notificações, filtros), com selo opcional.
class JCircleButton extends StatelessWidget {
  const JCircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.badge = false,
    this.size = 34,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool badge;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final corpo = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background ?? p.fill,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: foreground ?? p.tint),
          ),
          if (badge)
            Positioned(
              top: 3,
              right: 3,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: p.bad,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.bg, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
    final alvo = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        // Área de toque de 44 pt, como as diretrizes da Apple pedem.
        padding: EdgeInsets.all((44 - size).clamp(0, 44) / 2),
        child: corpo,
      ),
    );
    return Semantics(
      button: true,
      label: tooltip,
      child: tooltip == null ? alvo : Tooltip(message: tooltip, child: alvo),
    );
  }
}

/// Avatar com iniciais (34 pt por padrão).
class JAvatar extends StatelessWidget {
  const JAvatar(this.initials, {super.key, this.size = 34, this.kind});

  final String initials;
  final double size;

  /// `null` usa o verde cheio da marca; os outros usam fundo suave.
  final JAvatarKind? kind;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final (fundo, cor) = switch (kind) {
      null => (p.tint, p.tintInk),
      JAvatarKind.verde => (p.tintBg, p.tint),
      JAvatarKind.azul => (p.blueBg, p.blue),
      JAvatarKind.ambar => (p.warnBg, p.warn),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fundo, shape: BoxShape.circle),
      child: Text(
        initials,
        style: AppTypography.pill.copyWith(
          color: cor,
          fontSize: size * 0.36,
          height: 1,
        ),
      ),
    );
  }
}

enum JAvatarKind { verde, azul, ambar }

/// Iniciais de um nome: primeira letra de até duas palavras.
String iniciais(String nome) {
  final partes = nome
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (partes.isEmpty) return '?';
  if (partes.length == 1) return partes.first.characters.first.toUpperCase();
  return (partes.first.characters.first + partes.last.characters.first)
      .toUpperCase();
}
