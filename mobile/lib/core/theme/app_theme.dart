import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_radius.dart';
import 'app_typography.dart';

/// O tema, em Material 3, nos dois modos.
///
/// ## ESTE ARQUIVO É O ÚNICO QUE DECIDE COR DE TEXTO
///
/// Os tokens de `app_typography.dart` trazem tamanho e peso, e nenhuma cor.
/// É aqui que cada um ganha a cor do tema ativo, e é por isso que uma tela
/// escrita com `Theme.of(context).textTheme` fica legível nos dois modos sem
/// nenhuma condição.
///
/// O caminho contrário — cor dentro do token, tela aplicando o token direto —
/// foi o que produziu texto invisível no escuro na primeira versão deste
/// esqueleto, e o que custou uma rodada inteira de correção na web em
/// 20/09/2026.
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

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        primaryContainer: AppColors.primaryBackground,
        onPrimaryContainer: AppColors.primaryDark,
        secondary: AppColors.secondary,
        onSecondary: Colors.white,
        secondaryContainer: AppColors.secondaryLight,
        onSecondaryContainer: AppColors.secondaryDark,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.error,
        onError: Colors.white,
      ),
      textTheme: _textTheme(
        corPrincipal: AppColors.textPrimary,
        corSuave: AppColors.textMuted,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 1,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.md),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.backgroundDark,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        // Os contêineres também faltavam no escuro: sem eles, um
        // `primaryContainer` cai no padrão do Material e destoa do resto.
        primaryContainer: AppColors.primaryDarkContainer,
        onPrimaryContainer: AppColors.primaryLight,
        secondary: AppColors.secondary,
        onSecondary: Colors.white,
        secondaryContainer: AppColors.secondaryDarkContainer,
        onSecondaryContainer: AppColors.secondaryLight,
        surface: AppColors.surfaceDark,
        onSurface: AppColors.textLight,
        error: AppColors.error,
        onError: Colors.white,
      ),
      textTheme: _textTheme(
        corPrincipal: AppColors.textLight,
        corSuave: AppColors.textMutedDark,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surfaceDark,
        foregroundColor: AppColors.textLight,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 1,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surfaceDark,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.md),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borderDarkMode,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
