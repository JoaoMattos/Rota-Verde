import 'package:flutter/material.dart';

/// Tamanho, peso e espaçamento do texto. **Sem cor.**
///
/// ## POR QUE NÃO TEM COR AQUI, E ISSO É O PONTO DO ARQUIVO
///
/// A primeira versão destes tokens carregava `color: AppColors.textPrimary`
/// (0xFF111827) dentro de cada `TextStyle`, e as telas os aplicavam direto,
/// como `style: AppTypography.displayMedium`. No tema escuro o fundo é
/// `AppColors.backgroundDark`, que é **0xFF111827 — exatamente a mesma cor**.
/// Texto preto sobre fundo preto: não é baixo contraste, é invisível.
///
/// O erro não é a cor escolhida; é a cor estar num lugar que não sabe em que
/// tema está. Um `TextStyle` constante não tem como saber, e por isso ele não
/// pode decidir.
///
/// Este projeto já pagou por isso. Em 20/09/2026 o tema escuro da web saiu
/// com letra e botão ilegíveis em praticamente toda tela, pelo mesmo motivo:
/// cor aplicada tela a tela, depois de a tela existir. A conclusão registrada
/// na issue #63 foi "o tema nasce antes das telas" — e é o que este arquivo
/// passa a obedecer.
///
/// ## COMO USAR
///
/// Nunca `style: AppTypography.bodyMedium` direto numa tela. Estes tokens
/// entram no `ThemeData.textTheme` (ver `app_theme.dart`), que pinta cada um
/// com a cor certa do tema ativo, e a tela lê de lá:
///
/// ```dart
/// Text('...', style: Theme.of(context).textTheme.bodyMedium)
/// ```
///
/// Assim a mesma tela fica legível nos dois temas sem uma linha de condição.
class AppTypography {
  AppTypography._();

  static const TextStyle displayLarge = TextStyle(
    fontSize: 32.0,
    fontWeight: FontWeight.bold,
    letterSpacing: -0.5,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: 24.0,
    fontWeight: FontWeight.bold,
  );

  static const TextStyle titleLarge = TextStyle(
    fontSize: 20.0,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle titleMedium = TextStyle(
    fontSize: 16.0,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16.0,
    fontWeight: FontWeight.normal,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14.0,
    fontWeight: FontWeight.normal,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 12.0,
    fontWeight: FontWeight.normal,
  );

  static const TextStyle labelSmall = TextStyle(
    fontSize: 11.0,
    fontWeight: FontWeight.bold,
    letterSpacing: 0.5,
  );
}
