import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'buttons.dart';
import 'glass.dart';

/// Tom de um selo, aviso ou toast. Nunca só cor: sempre vem com texto, e o
/// aviso e o toast também com ícone.
enum JTone { ok, warn, bad, info, neutral }

({Color fundo, Color texto}) _cores(JPalette p, JTone tom) => switch (tom) {
  JTone.ok => (fundo: p.tintBg, texto: p.tint),
  JTone.warn => (fundo: p.warnBg, texto: p.warn),
  JTone.bad => (fundo: p.badBg, texto: p.bad),
  JTone.info => (fundo: p.blueBg, texto: p.blue),
  JTone.neutral => (fundo: p.fill, texto: p.fg2),
};

/// Fundo suave e cor do texto/ícone de um [JTone], na paleta do tema. Para
/// quadrinhos e faixas que acompanham um selo.
({Color fundo, Color texto}) coresDoTom(JPalette p, JTone tom) =>
    _cores(p, tom);

/// Selo de estado (22 pt de altura): "Disponível", "Negociando", "Agendada".
class JPill extends StatelessWidget {
  const JPill(this.text, {super.key, this.tone = JTone.ok, this.icon});

  final String text;
  final JTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = _cores(context.j, tone);
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: c.fundo,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: c.texto),
            const SizedBox(width: 5),
          ],
          Text(text, style: AppTypography.pill.copyWith(color: c.texto)),
        ],
      ),
    );
  }
}

/// A tarja SIMULADO. Pagamento e documentos fiscais são simulados enquanto não
/// houver provedor real, e **a tarja nunca some** (regra da tarefa #71).
class SimuladoTag extends StatelessWidget {
  const SimuladoTag({super.key});

  @override
  Widget build(BuildContext context) {
    final cor = context.j.warn;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        border: Border.all(color: cor),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        'SIMULADO',
        style: AppTypography.pill.copyWith(
          color: cor,
          fontSize: 10,
          height: 14 / 10,
          letterSpacing: 0.6,
          fontVariations: const [FontVariation('wght', 700)],
        ),
      ),
    );
  }
}

/// Aviso em linha: ícone, título opcional e texto.
class JBanner extends StatelessWidget {
  const JBanner({
    super.key,
    required this.text,
    this.title,
    this.tone = JTone.warn,
    this.icon,
    this.action,
    this.onAction,
  });

  final String? title;
  final String text;
  final JTone tone;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;

  IconData get _icone =>
      icon ??
      switch (tone) {
        JTone.ok => Icons.check_circle_rounded,
        JTone.warn => Icons.warning_amber_rounded,
        JTone.bad => Icons.error_rounded,
        JTone.info => Icons.info_rounded,
        JTone.neutral => Icons.info_outline_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _cores(p, tone);
    final fundo = tone == JTone.neutral ? p.cell : c.fundo;
    return Container(
      padding: const EdgeInsets.all(12).copyWith(left: 14, right: 14),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_icone, size: 22, color: c.texto),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: AppTypography.footnote.copyWith(
                      color: p.fg,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                Text(text, style: AppTypography.footnote.copyWith(color: p.fg)),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: JPressable(
                      onTap: onAction,
                      child: Text(
                        action!,
                        style: AppTypography.footnote.copyWith(
                          color: p.tint,
                          fontVariations: const [FontVariation('wght', 600)],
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

/// Estado vazio: ícone grande, título e uma frase que diz o que fazer.
class JEmpty extends StatelessWidget {
  const JEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 46, 32, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: p.fg3),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.titleLarge.copyWith(color: p.fg),
          ),
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(color: p.fg2),
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            JButton(
              action!,
              onPressed: onAction,
              kind: JButtonKind.tonal,
              size: JButtonSize.medium,
              block: false,
            ),
          ],
        ],
      ),
    );
  }
}

/// Aviso que desce do alto da tela por 4 segundos, em vidro. Com [onTap] ele
/// vira um botão (o banner de notificação nova): tocar o leva embora e chama
/// a função. Sem [onTap] o toque atravessa o aviso, como sempre.
void showJToast(
  BuildContext context, {
  required String title,
  String? text,
  JTone tone = JTone.ok,
  IconData? icon,
  VoidCallback? onTap,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entrada;
  entrada = OverlayEntry(
    builder: (ctx) => _Toast(
      title: title,
      text: text,
      tone: tone,
      icon: icon,
      aoTocar: onTap,
      onDone: () {
        if (entrada.mounted) entrada.remove();
      },
    ),
  );
  overlay.insert(entrada);
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.title,
    required this.text,
    required this.tone,
    required this.icon,
    required this.onDone,
    this.aoTocar,
  });

  final String title;
  final String? text;
  final JTone tone;
  final IconData? icon;
  final VoidCallback onDone;
  final VoidCallback? aoTocar;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> {
  Timer? _timer;
  bool _visivel = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visivel = true);
    });
    _timer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _visivel = false);
      Timer(const Duration(milliseconds: 220), widget.onDone);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Tocar leva o aviso embora na hora e só então faz o que ele pede.
  void _tocar() {
    _timer?.cancel();
    setState(() => _visivel = false);
    Timer(const Duration(milliseconds: 220), widget.onDone);
    widget.aoTocar?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _cores(p, widget.tone);
    final icone =
        widget.icon ??
        switch (widget.tone) {
          JTone.ok => Icons.check_circle_rounded,
          JTone.warn => Icons.warning_amber_rounded,
          JTone.bad => Icons.error_rounded,
          JTone.info => Icons.info_rounded,
          JTone.neutral => Icons.info_outline_rounded,
        };
    return Positioned(
      left: 16,
      right: 16,
      top: MediaQuery.paddingOf(context).top + 8,
      // Sem [aoTocar] o aviso não segura toque nenhum (o IgnorePointer o
      // repassa ao que está embaixo); com ele, a área do aviso é um botão.
      child: GestureDetector(
        behavior: widget.aoTocar == null
            ? HitTestBehavior.deferToChild
            : HitTestBehavior.opaque,
        onTap: widget.aoTocar == null ? null : _tocar,
        child: IgnorePointer(
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            offset: _visivel ? Offset.zero : const Offset(0, -1.5),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: _visivel ? 1 : 0,
              child: Material(
                type: MaterialType.transparency,
                child: GlassPanel(
                  radius: BorderRadius.circular(18),
                  padding: const EdgeInsets.all(12).copyWith(left: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icone, size: 24, color: c.texto),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: AppTypography.bodyMedium.copyWith(
                                color: p.fg,
                                fontVariations: const [
                                  FontVariation('wght', 600),
                                ],
                              ),
                            ),
                            if (widget.text != null)
                              Text(
                                widget.text!,
                                style: AppTypography.footnote.copyWith(
                                  color: p.fg2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador de carregamento do visual J.
class JLoading extends StatelessWidget {
  const JLoading({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CupertinoActivityIndicator(radius: 12),
          if (label != null) ...[
            const SizedBox(height: 10),
            Text(label!, style: AppTypography.bodySmall.copyWith(color: p.fg2)),
          ],
        ],
      ),
    );
  }
}
