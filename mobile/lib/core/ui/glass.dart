import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/j_palette.dart';

/// Superfície de vidro do visual J: fundo translúcido com desfoque do que está
/// atrás, fio claro na borda e sombra suave. É a base da folha do mapa, da
/// barra de abas flutuante, dos botões sobre o mapa e do aviso que cai no alto.
///
/// O desenho usa desfoque e saturação do que está atrás; o Flutter só oferece o
/// desfoque, então a cor do vidro é um pouco mais opaca que no desenho.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(20)),
    this.color,
    this.blur = 24,
    this.padding,
    this.shadow = true,
    this.border = true,
  });

  final Widget child;
  final BorderRadius radius;

  /// Cor do vidro; por padrão `glass` da paleta.
  final Color? color;

  /// Desvio-padrão do desfoque, em pontos.
  final double blur;
  final EdgeInsetsGeometry? padding;
  final bool shadow;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow
            ? const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                  spreadRadius: -12,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color ?? p.glass,
              borderRadius: radius,
              border: border ? Border.all(color: p.glassLine) : null,
            ),
            child: padding == null
                ? child
                : Padding(padding: padding!, child: child),
          ),
        ),
      ),
    );
  }
}
