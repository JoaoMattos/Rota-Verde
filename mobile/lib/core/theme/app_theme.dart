import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'app_typography.dart';
import 'j_palette.dart';

/// O tema, em Material 3, nos dois modos, com o visual da direção J (Mapas).
///
/// ## ESTE ARQUIVO É O ÚNICO QUE DECIDE COR DE TEXTO
///
/// Os tokens de `app_typography.dart` trazem tamanho e peso, e nenhuma cor.
/// É aqui que cada um ganha a cor do tema ativo, e é por isso que uma tela
/// escrita com `Theme.of(context).textTheme` fica legível nos dois modos sem
/// nenhuma condição.
///
/// O caminho contrário — cor dentro do token, tela aplicando o token direto —
/// foi o que produziu texto invisível no escuro na primeira versão do
/// esqueleto, e o que custou uma rodada inteira de correção na web em
/// 20/09/2026.
///
/// A paleta completa (cinzas, vidro, estados) mora em [JPalette], anexada ao
/// tema como extensão: `context.j.card`, `context.j.tint`…
class AppTheme {
  AppTheme._();

  /// Pinta os tokens de tipografia com as cores de um tema.
  ///
  /// [corPrincipal] é o texto de leitura (títulos e corpo), [corSuave] é o
  /// texto de apoio (legendas, rótulos). Separar os dois é o que evita a
  /// legenda sumir quando só a cor do título é ajustada.
  static TextTheme _textTheme({
    required Color corPrincipal,
    required Color corSuave,
  }) {
    return TextTheme(
      displayLarge: AppTypography.displayLarge.copyWith(color: corPrincipal),
      displayMedium: AppTypography.displayMedium.copyWith(color: corPrincipal),
      titleLarge: AppTypography.titleLarge.copyWith(color: corPrincipal),
      titleMedium: AppTypography.titleMedium.copyWith(color: corPrincipal),
      bodyLarge: AppTypography.bodyLarge.copyWith(color: corPrincipal),
      bodyMedium: AppTypography.bodyMedium.copyWith(color: corPrincipal),
      bodySmall: AppTypography.bodySmall.copyWith(color: corSuave),
      labelSmall: AppTypography.labelSmall.copyWith(color: corSuave),
    );
  }

  static ThemeData _build(JPalette p, Brightness brightness) {
    final esquema =
        ColorScheme.fromSeed(
          seedColor: p.tint,
          brightness: brightness,
        ).copyWith(
          primary: p.tint,
          onPrimary: p.tintInk,
          primaryContainer: Color.alphaBlend(p.tintBg, p.card),
          onPrimaryContainer: p.tint,
          secondary: p.blue,
          onSecondary: p.card,
          secondaryContainer: Color.alphaBlend(p.blueBg, p.card),
          onSecondaryContainer: p.blue,
          surface: p.card,
          onSurface: p.fg,
          onSurfaceVariant: p.fg2,
          surfaceContainer: p.card,
          surfaceContainerHighest: p.fill,
          outline: p.fg3,
          outlineVariant: p.sep,
          error: p.bad,
          onError: p.card,
          errorContainer: Color.alphaBlend(p.badBg, p.card),
          onErrorContainer: p.bad,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppTypography.family,
      primaryColor: p.tint,
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      colorScheme: esquema,
      extensions: [p],
      textTheme: _textTheme(corPrincipal: p.fg, corSuave: p.fg2),
      // Sem ondulação do Material: o desenho é de iOS, o toque só muda a cor.
      splashFactory: NoSplash.splashFactory,
      highlightColor: p.fill,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      dividerTheme: DividerThemeData(color: p.sep, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.tint,
        linearTrackColor: p.fill,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.tint,
        selectionColor: p.tintBg,
        selectionHandleColor: p.tint,
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: p.tint,
      ),
    );
  }

  static ThemeData get lightTheme => _build(JPalette.light, Brightness.light);

  static ThemeData get darkTheme => _build(JPalette.dark, Brightness.dark);
}
