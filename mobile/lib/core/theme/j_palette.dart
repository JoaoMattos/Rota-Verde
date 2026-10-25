import 'package:flutter/material.dart';

/// As cores do desenho da direção J (Mapas), nos dois temas.
///
/// Os valores saem da página `telas-app-mobile-direcao-J.html` do cofre
/// (variáveis `--bg`, `--card`, `--fg`, `--tint`…), que o João aprovou em
/// 25/10/2026. Uma única cor de destaque, o verde da marca; os estados (aviso,
/// erro, informação) nunca aparecem só em cor, sempre com texto ou ícone.
///
/// Texto cinza (`fg2`) é **opaco** e calculado para passar de 4,5 de contraste
/// sobre o fundo e sobre o card: o desenho usa o cinza translúcido do iOS, que
/// o teste de contraste do projeto não consegue medir. `fg3` e `sep` ficam
/// translúcidos de propósito, porque só desenham traço, marcador e texto de
/// exemplo, nunca texto de leitura.
@immutable
class JPalette extends ThemeExtension<JPalette> {
  const JPalette({
    required this.bg,
    required this.card,
    required this.fg,
    required this.fg2,
    required this.fg3,
    required this.sep,
    required this.fill,
    required this.segOn,
    required this.tint,
    required this.tintInk,
    required this.tintBg,
    required this.warn,
    required this.warnBg,
    required this.bad,
    required this.badBg,
    required this.blue,
    required this.blueBg,
    required this.glass,
    required this.glass2,
    required this.glassLine,
    required this.glassHi,
    required this.cell,
    required this.bar,
    required this.dim,
    required this.bubbleReceived,
  });

  final Color bg;
  final Color card;
  final Color fg;
  final Color fg2;
  final Color fg3;
  final Color sep;
  final Color fill;
  final Color segOn;
  final Color tint;
  final Color tintInk;
  final Color tintBg;
  final Color warn;
  final Color warnBg;
  final Color bad;
  final Color badBg;
  final Color blue;
  final Color blueBg;
  final Color glass;
  final Color glass2;
  final Color glassLine;
  final Color glassHi;
  final Color cell;
  final Color bar;
  final Color dim;
  final Color bubbleReceived;

  static const JPalette light = JPalette(
    bg: Color(0xFFF2F2F7),
    card: Color(0xFFFFFFFF),
    fg: Color(0xFF000000),
    fg2: Color(0xFF66666B),
    fg3: Color.fromRGBO(60, 60, 67, 0.30),
    sep: Color.fromRGBO(60, 60, 67, 0.16),
    fill: Color.fromRGBO(118, 118, 128, 0.14),
    segOn: Color(0xFFFFFFFF),
    tint: Color(0xFF0E7A44),
    tintInk: Color(0xFFFFFFFF),
    tintBg: Color.fromRGBO(14, 122, 68, 0.12),
    warn: Color(0xFF9A5800),
    warnBg: Color.fromRGBO(200, 120, 0, 0.14),
    bad: Color(0xFFD70015),
    badBg: Color.fromRGBO(215, 0, 21, 0.09),
    blue: Color(0xFF0A5BD0),
    blueBg: Color.fromRGBO(10, 91, 208, 0.10),
    glass: Color.fromRGBO(255, 255, 255, 0.70),
    glass2: Color.fromRGBO(248, 248, 250, 0.80),
    glassLine: Color.fromRGBO(255, 255, 255, 0.85),
    glassHi: Color.fromRGBO(255, 255, 255, 0.95),
    cell: Color.fromRGBO(255, 255, 255, 0.72),
    bar: Color.fromRGBO(255, 255, 255, 0.70),
    dim: Color.fromRGBO(0, 0, 0, 0.50),
    bubbleReceived: Color(0xFFE9E9EB),
  );

  static const JPalette dark = JPalette(
    bg: Color(0xFF000000),
    card: Color(0xFF1C1C1E),
    fg: Color(0xFFFFFFFF),
    fg2: Color(0xFFA8A8B0),
    fg3: Color.fromRGBO(235, 235, 245, 0.30),
    sep: Color.fromRGBO(84, 84, 88, 0.55),
    fill: Color.fromRGBO(118, 118, 128, 0.28),
    segOn: Color(0xFF636366),
    tint: Color(0xFF34D27B),
    tintInk: Color(0xFF04210F),
    tintBg: Color.fromRGBO(52, 210, 123, 0.20),
    warn: Color(0xFFFFB340),
    warnBg: Color.fromRGBO(255, 179, 64, 0.18),
    bad: Color(0xFFFF6961),
    badBg: Color.fromRGBO(255, 105, 97, 0.14),
    blue: Color(0xFF6AAEFF),
    blueBg: Color.fromRGBO(106, 174, 255, 0.16),
    glass: Color.fromRGBO(44, 44, 48, 0.66),
    glass2: Color.fromRGBO(30, 30, 34, 0.80),
    glassLine: Color.fromRGBO(255, 255, 255, 0.12),
    glassHi: Color.fromRGBO(255, 255, 255, 0.14),
    cell: Color.fromRGBO(120, 120, 128, 0.22),
    bar: Color.fromRGBO(30, 30, 34, 0.70),
    dim: Color.fromRGBO(0, 0, 0, 0.62),
    bubbleReceived: Color(0xFF26262A),
  );

  @override
  JPalette copyWith({Color? bg, Color? card, Color? tint}) => JPalette(
    bg: bg ?? this.bg,
    card: card ?? this.card,
    fg: fg,
    fg2: fg2,
    fg3: fg3,
    sep: sep,
    fill: fill,
    segOn: segOn,
    tint: tint ?? this.tint,
    tintInk: tintInk,
    tintBg: tintBg,
    warn: warn,
    warnBg: warnBg,
    bad: bad,
    badBg: badBg,
    blue: blue,
    blueBg: blueBg,
    glass: glass,
    glass2: glass2,
    glassLine: glassLine,
    glassHi: glassHi,
    cell: cell,
    bar: bar,
    dim: dim,
    bubbleReceived: bubbleReceived,
  );

  @override
  JPalette lerp(ThemeExtension<JPalette>? other, double t) {
    if (other is! JPalette) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return JPalette(
      bg: c(bg, other.bg),
      card: c(card, other.card),
      fg: c(fg, other.fg),
      fg2: c(fg2, other.fg2),
      fg3: c(fg3, other.fg3),
      sep: c(sep, other.sep),
      fill: c(fill, other.fill),
      segOn: c(segOn, other.segOn),
      tint: c(tint, other.tint),
      tintInk: c(tintInk, other.tintInk),
      tintBg: c(tintBg, other.tintBg),
      warn: c(warn, other.warn),
      warnBg: c(warnBg, other.warnBg),
      bad: c(bad, other.bad),
      badBg: c(badBg, other.badBg),
      blue: c(blue, other.blue),
      blueBg: c(blueBg, other.blueBg),
      glass: c(glass, other.glass),
      glass2: c(glass2, other.glass2),
      glassLine: c(glassLine, other.glassLine),
      glassHi: c(glassHi, other.glassHi),
      cell: c(cell, other.cell),
      bar: c(bar, other.bar),
      dim: c(dim, other.dim),
      bubbleReceived: c(bubbleReceived, other.bubbleReceived),
    );
  }
}

/// Atalho: `context.j` devolve a paleta do tema ativo.
///
/// Se o tema não trouxer a paleta (um `MaterialApp` sem o `AppTheme`, como em
/// teste isolado), cai na paleta do mesmo brilho em vez de quebrar a tela.
extension JContext on BuildContext {
  JPalette get j {
    final tema = Theme.of(this);
    return tema.extension<JPalette>() ??
        (tema.brightness == Brightness.dark ? JPalette.dark : JPalette.light);
  }
}
