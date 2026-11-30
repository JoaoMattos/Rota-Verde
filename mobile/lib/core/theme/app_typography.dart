import 'package:flutter/material.dart';

/// Tamanho, peso e espaçamento do texto. **Sem cor.**
///
/// ## POR QUE NÃO TEM COR AQUI, E ISSO É O PONTO DO ARQUIVO
///
/// A primeira versão destes tokens carregava `color: AppColors.textPrimary`
/// (0xFF111827) dentro de cada `TextStyle`, e as telas os aplicavam direto,
/// como `style: AppTypography.displayMedium`. No tema escuro o fundo era
/// 0xFF111827 — exatamente a mesma cor. Texto preto sobre fundo preto: não é
/// baixo contraste, é invisível.
///
/// O erro não é a cor escolhida; é a cor estar num lugar que não sabe em que
/// tema está. Um `TextStyle` constante não tem como saber, e por isso ele não
/// pode decidir.
///
/// Este projeto já pagou por isso. Em 20/09/2026 o tema escuro da web saiu
/// com letra e botão ilegíveis em praticamente toda tela, pelo mesmo motivo.
///
/// ## COMO USAR
///
/// Estes tokens entram no `ThemeData.textTheme` (ver `app_theme.dart`), que
/// pinta cada um com a cor certa do tema ativo, e a tela lê de lá:
///
/// ```dart
/// Text('...', style: Theme.of(context).textTheme.bodyMedium)
/// ```
///
/// Os componentes de `core/ui` também aplicam estes tokens, mas sempre
/// pintando com a paleta (`context.j`), nunca com cor fixa.
///
/// ## A FONTE
///
/// Inter, embutida em `assets/fonts` (licença OFL), no lugar da SF Pro do
/// iOS, que não pode ser redistribuída. É uma fonte variável: o peso sai do
/// eixo `wght`, por isso cada estilo declara `fontVariations`.
class AppTypography {
  AppTypography._();

  static const String family = 'Inter';

  /// Estilo base: [size] e [lineHeight] em pontos, [em] é o espaçamento entre
  /// letras como no desenho (em unidades de "em").
  static TextStyle _t(
    double size,
    double lineHeight,
    int weight, {
    double em = 0,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      height: lineHeight / size,
      letterSpacing: em * size,
      fontWeight: FontWeight.values[(weight ~/ 100) - 1],
      fontVariations: [FontVariation('wght', weight.toDouble())],
    );
  }

  /// Título grande de tela (34 pt).
  static final TextStyle displayLarge = _t(34, 41, 700, em: -0.024);

  /// Título de folha e de ficha (24 pt).
  static final TextStyle displayMedium = _t(24, 29, 700, em: -0.024);

  /// Título de seção (20 pt).
  static final TextStyle titleLarge = _t(20, 25, 700, em: -0.02);

  /// Linha de lista e botão (17 pt, semi-negrito).
  static final TextStyle titleMedium = _t(17, 22, 600, em: -0.011);

  static final TextStyle bodyLarge = _t(17, 22, 400, em: -0.011);

  static final TextStyle bodyMedium = _t(15, 20, 400, em: -0.011);

  /// Legenda e nota de rodapé (13 pt).
  static final TextStyle bodySmall = _t(13, 18, 400);

  /// Rótulo em caixa alta (11 pt). Quem usa escreve o texto já em maiúsculas.
  static final TextStyle labelSmall = _t(11, 14, 600, em: 0.06);

  // --- Estilos que só os componentes de core/ui usam ----------------------

  /// Preço do lote em destaque (44 pt).
  static final TextStyle money = _t(44, 50, 700, em: -0.03);

  /// Preço médio, em ficha (36 pt).
  static final TextStyle moneyMedium = _t(36, 42, 700, em: -0.03);

  /// Total de resumo (22 pt).
  static final TextStyle total = _t(22, 27, 700, em: -0.02);

  /// Número de indicador (20 pt).
  static final TextStyle kpi = _t(20, 26, 600, em: -0.016);

  /// Rótulo da barra de abas (10 pt).
  static final TextStyle tab = _t(10, 12, 500, em: 0.005);

  /// Texto de botão (17 pt).
  static final TextStyle button = _t(17, 22, 600);

  /// Texto de botão pequeno (15 pt).
  static final TextStyle buttonSmall = _t(15, 20, 600);

  /// Texto de ficha e de chip (14 pt, médio).
  static final TextStyle chip = _t(14, 18, 500, em: -0.006);

  /// Selo de estado (12 pt, semi-negrito).
  static final TextStyle pill = _t(12, 16, 600);

  /// Legenda pequena de campo (12 pt, médio).
  static final TextStyle fieldLabel = _t(12, 16, 500);

  /// Texto de 16 pt (corpo de card).
  static final TextStyle callout = _t(16, 21, 400);

  /// Texto de 14 pt (apoio de linha de card).
  static final TextStyle footnote = _t(14, 19, 400);

  /// Dado técnico (código Pix, identificadores).
  static const TextStyle mono = TextStyle(
    fontFamily: 'monospace',
    fontSize: 12,
    height: 1.5,
  );
}
