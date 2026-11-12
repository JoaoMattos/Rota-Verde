import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/theme/app_typography.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:rota_verde/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contraste entre duas cores, pela fórmula do WCAG 2.1.
///
/// Devolve de 1 (cores idênticas — texto invisível) a 21 (preto no branco).
/// O mínimo para texto normal é 4,5.
double _contraste(Color a, Color b) {
  double canal(double v) {
    final c = v; // já normalizado de 0 a 1 pelo Flutter
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4) as double;
  }

  double luminancia(Color c) =>
      0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);

  final la = luminancia(a);
  final lb = luminancia(b);
  final claro = math.max(la, lb);
  final escuro = math.min(la, lb);
  return (claro + 0.05) / (escuro + 0.05);
}

/// O DEFEITO QUE ESTE ARQUIVO EXISTE PARA IMPEDIR
///
/// A primeira versão dos tokens gravava `color: AppColors.textPrimary`
/// (0xFF111827) dentro de cada `TextStyle`, e o tema escuro usava
/// `AppColors.backgroundDark`, que é **0xFF111827 — o mesmo valor**. Contraste
/// 1,0: texto preto sobre fundo preto.
///
/// O defeito passava em `flutter analyze` e no teste de fumaça existente,
/// porque `find.text` acha o widget independentemente da cor. Só apareceria
/// para uma pessoa abrindo o aplicativo no escuro — que foi exatamente como o
/// mesmo defeito foi descoberto na web, em 20/09/2026.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('tokens de tipografia nao decidem cor', () {
    // A regra que sustenta tudo o resto: um TextStyle constante não sabe em
    // que tema está, então não pode escolher cor.
    final tokens = <String, TextStyle>{
      'displayLarge': AppTypography.displayLarge,
      'displayMedium': AppTypography.displayMedium,
      'titleLarge': AppTypography.titleLarge,
      'titleMedium': AppTypography.titleMedium,
      'bodyLarge': AppTypography.bodyLarge,
      'bodyMedium': AppTypography.bodyMedium,
      'bodySmall': AppTypography.bodySmall,
      'labelSmall': AppTypography.labelSmall,
    };

    tokens.forEach((nome, estilo) {
      test('$nome nao tem cor embutida', () {
        expect(
          estilo.color,
          isNull,
          reason:
              'A cor de $nome tem de vir do ThemeData, senao o texto some '
              'no tema oposto.',
        );
      });
    });
  });

  group('contraste do texto contra o fundo, nos dois temas', () {
    void conferir(String tema, ThemeData dados) {
      final fundo = dados.scaffoldBackgroundColor;
      final superficie = dados.colorScheme.surface;
      final textos = <String, TextStyle?>{
        'displayMedium': dados.textTheme.displayMedium,
        'titleLarge': dados.textTheme.titleLarge,
        'bodyMedium': dados.textTheme.bodyMedium,
        'bodySmall': dados.textTheme.bodySmall,
        'labelSmall': dados.textTheme.labelSmall,
      };

      textos.forEach((nome, estilo) {
        test('$tema: $nome legivel sobre o fundo e sobre o card', () {
          expect(estilo, isNotNull, reason: '$nome nao foi definido no tema');
          final cor = estilo!.color;
          expect(cor, isNotNull, reason: '$nome ficou sem cor no tema');

          for (final par in {'fundo': fundo, 'superficie': superficie}.entries) {
            final razao = _contraste(cor!, par.value);
            expect(
              razao,
              greaterThanOrEqualTo(4.5),
              reason:
                  '$tema/$nome sobre ${par.key}: contraste ${razao.toStringAsFixed(2)}, '
                  'abaixo do minimo 4.5 do WCAG. '
                  'Contraste 1.0 significa cores identicas.',
            );
          }
        });
      });
    }

    conferir('claro', AppTheme.lightTheme);
    conferir('escuro', AppTheme.darkTheme);
  });

  testWidgets('a tela de andaime e legivel no tema escuro', (tester) async {
    // Pinta a árvore inteira em escuro e lê a cor COM QUE O TEXTO FOI
    // RENDERIZADO — não a do token. É a diferença entre testar a intenção e
    // testar o resultado.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(RotaVerdeApp(themeController: ThemeController()));
    await tester.pumpAndSettle();

    final contexto = tester.element(find.byType(TelaDeAndaime));
    final tema = Theme.of(contexto);
    expect(tema.brightness, Brightness.dark);

    final titulo = tester.widget<Text>(find.text('Rota Verde Mobile'));
    final corDoTitulo = titulo.style?.color;
    expect(corDoTitulo, isNotNull);

    final razao = _contraste(corDoTitulo!, tema.scaffoldBackgroundColor);
    expect(
      razao,
      greaterThanOrEqualTo(4.5),
      reason: 'O titulo saiu com contraste ${razao.toStringAsFixed(2)} '
          'contra o fundo escuro.',
    );
  });

  testWidgets('a tela de andaime e legivel no tema claro', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(RotaVerdeApp(themeController: ThemeController()));
    await tester.pumpAndSettle();

    final contexto = tester.element(find.byType(TelaDeAndaime));
    final tema = Theme.of(contexto);
    expect(tema.brightness, Brightness.light);

    final titulo = tester.widget<Text>(find.text('Rota Verde Mobile'));
    final razao = _contraste(
      titulo.style!.color!,
      tema.scaffoldBackgroundColor,
    );
    expect(razao, greaterThanOrEqualTo(4.5));
  });

  testWidgets(
    'tocar no botao de tema troca o tema na hora, sem reiniciar',
    (tester) async {
      final controller = ThemeController();
      await tester.pumpWidget(RotaVerdeApp(themeController: controller));
      await tester.pumpAndSettle();

      final contexto = tester.element(find.byType(TelaDeAndaime));
      expect(Theme.of(contexto).brightness, Brightness.light);

      await tester.tap(find.byTooltip('Tema escuro'));
      await tester.pumpAndSettle();

      expect(controller.themeMode, ThemeMode.dark);
      final contextoDepois = tester.element(find.byType(TelaDeAndaime));
      expect(Theme.of(contextoDepois).brightness, Brightness.dark);
    },
  );
}
