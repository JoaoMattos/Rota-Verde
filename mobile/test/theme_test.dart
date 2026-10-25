import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/theme/app_typography.dart';
import 'package:rota_verde/core/theme/j_palette.dart';

import 'support/app_harness.dart';
import 'support/fontes.dart';

/// Contraste entre duas cores, pela fórmula do WCAG 2.1.
///
/// Devolve de 1 (cores idênticas — texto invisível) a 21 (preto no branco).
/// O mínimo para texto normal é 4,5. As duas cores devem ser opacas: cor
/// translúcida se compõe antes, com [_sobre].
double _contraste(Color a, Color b) {
  double canal(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4) as double;

  double luminancia(Color c) =>
      0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);

  final la = luminancia(a);
  final lb = luminancia(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Cor translúcida [frente] composta sobre [fundo] opaco.
Color _sobre(Color frente, Color fundo) => Color.alphaBlend(frente, fundo);

/// O DEFEITO QUE ESTE ARQUIVO EXISTE PARA IMPEDIR
///
/// A primeira versão dos tokens gravava a cor do texto dentro de cada
/// `TextStyle`, e o tema escuro usava como fundo **o mesmo valor**. Contraste
/// 1,0: texto preto sobre fundo preto.
///
/// O defeito passava em `flutter analyze` e no teste de fumaça, porque
/// `find.text` acha o widget independentemente da cor. Só apareceria para uma
/// pessoa abrindo o aplicativo no escuro — que foi exatamente como o mesmo
/// defeito foi descoberto na web, em 20/09/2026.
///
/// A paleta do visual J (direção Mapas) é conferida aqui par a par: cada
/// combinação de texto e fundo que o desenho usa precisa de 4,5 ou mais.
void main() {
  setUpAll(cargarFontes);

  group('tokens de tipografia não decidem cor', () {
    final tokens = <String, TextStyle>{
      'displayLarge': AppTypography.displayLarge,
      'displayMedium': AppTypography.displayMedium,
      'titleLarge': AppTypography.titleLarge,
      'titleMedium': AppTypography.titleMedium,
      'bodyLarge': AppTypography.bodyLarge,
      'bodyMedium': AppTypography.bodyMedium,
      'bodySmall': AppTypography.bodySmall,
      'labelSmall': AppTypography.labelSmall,
      'money': AppTypography.money,
      'moneyMedium': AppTypography.moneyMedium,
      'total': AppTypography.total,
      'kpi': AppTypography.kpi,
      'tab': AppTypography.tab,
      'button': AppTypography.button,
      'buttonSmall': AppTypography.buttonSmall,
      'chip': AppTypography.chip,
      'pill': AppTypography.pill,
      'fieldLabel': AppTypography.fieldLabel,
      'callout': AppTypography.callout,
      'footnote': AppTypography.footnote,
    };

    tokens.forEach((nome, estilo) {
      test('$nome não tem cor embutida', () {
        expect(
          estilo.color,
          isNull,
          reason:
              'A cor de $nome tem de vir do ThemeData ou da paleta, senão o '
              'texto some no tema oposto.',
        );
      });
    });

    test('todos usam a fonte Inter', () {
      for (final estilo in tokens.values) {
        expect(estilo.fontFamily, AppTypography.family);
      }
    });
  });

  group('contraste do texto do tema contra o fundo, nos dois temas', () {
    void conferir(String tema, ThemeData dados) {
      final fundo = dados.scaffoldBackgroundColor;
      final superficie = dados.colorScheme.surface;
      final textos = <String, TextStyle?>{
        'displayLarge': dados.textTheme.displayLarge,
        'displayMedium': dados.textTheme.displayMedium,
        'titleLarge': dados.textTheme.titleLarge,
        'titleMedium': dados.textTheme.titleMedium,
        'bodyLarge': dados.textTheme.bodyLarge,
        'bodyMedium': dados.textTheme.bodyMedium,
        'bodySmall': dados.textTheme.bodySmall,
        'labelSmall': dados.textTheme.labelSmall,
      };

      textos.forEach((nome, estilo) {
        test('$tema: $nome legível sobre o fundo e sobre o card', () {
          expect(estilo, isNotNull, reason: '$nome não foi definido no tema');
          final cor = estilo!.color;
          expect(cor, isNotNull, reason: '$nome ficou sem cor no tema');

          for (final par in {
            'fundo': fundo,
            'superfície': superficie,
          }.entries) {
            final razao = _contraste(cor!, par.value);
            expect(
              razao,
              greaterThanOrEqualTo(4.5),
              reason:
                  '$tema/$nome sobre ${par.key}: contraste '
                  '${razao.toStringAsFixed(2)}, abaixo do mínimo 4,5 do WCAG.',
            );
          }
        });
      });
    }

    conferir('claro', AppTheme.lightTheme);
    conferir('escuro', AppTheme.darkTheme);
  });

  group('paleta J: cada texto sobre o seu fundo passa de 4,5', () {
    void conferir(String tema, JPalette p) {
      final pares = <String, (Color, Color)>{
        'texto sobre o fundo': (p.fg, p.bg),
        'texto sobre o card': (p.fg, p.card),
        'texto de apoio sobre o fundo': (p.fg2, p.bg),
        'texto de apoio sobre o card': (p.fg2, p.card),
        'link verde sobre o fundo': (p.tint, p.bg),
        'link verde sobre o card': (p.tint, p.card),
        'texto do botão principal': (p.tintInk, p.tint),
        'texto do botão suave': (p.tint, _sobre(p.tintBg, p.card)),
        'selo verde': (p.tint, _sobre(p.tintBg, p.card)),
        'selo âmbar': (p.warn, _sobre(p.warnBg, p.card)),
        'selo vermelho': (p.bad, _sobre(p.badBg, p.card)),
        'selo azul': (p.blue, _sobre(p.blueBg, p.card)),
        'tarja SIMULADO sobre o card': (p.warn, p.card),
        'tarja SIMULADO sobre o fundo': (p.warn, p.bg),
        'erro sobre o card': (p.bad, p.card),
        'erro sobre o fundo': (p.bad, p.bg),
        'texto do botão perigo': (p.bad, _sobre(p.badBg, p.card)),
        'balão enviado': (p.tintInk, p.tint),
        'balão recebido': (p.fg, p.bubbleReceived),
        'texto do aviso âmbar': (p.fg, _sobre(p.warnBg, p.card)),
      };
      pares.forEach((nome, par) {
        test('$tema: $nome', () {
          final razao = _contraste(par.$1, par.$2);
          expect(
            razao,
            greaterThanOrEqualTo(4.5),
            reason: '$tema/$nome: contraste ${razao.toStringAsFixed(2)}.',
          );
        });
      });
    }

    conferir('claro', JPalette.light);
    conferir('escuro', JPalette.dark);
  });

  testWidgets('as boas-vindas são legíveis no tema escuro', (tester) async {
    usarTelaDeCelular(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);

    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();

    final contexto = tester.element(find.text('Resíduo vira negócio'));
    final tema = Theme.of(contexto);
    expect(tema.brightness, Brightness.dark);

    // Pinta a árvore inteira e lê a cor COM QUE O TEXTO FOI RENDERIZADO, não a
    // do token: é a diferença entre testar a intenção e testar o resultado.
    final titulo = tester.widget<Text>(find.text('Resíduo vira negócio'));
    final cor = titulo.style?.color;
    expect(cor, isNotNull);
    expect(
      _contraste(cor!, tema.extension<JPalette>()!.card),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('as boas-vindas são legíveis no tema claro', (tester) async {
    usarTelaDeCelular(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);

    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();

    final contexto = tester.element(find.text('Resíduo vira negócio'));
    expect(Theme.of(contexto).brightness, Brightness.light);
    final titulo = tester.widget<Text>(find.text('Resíduo vira negócio'));
    expect(
      _contraste(
        titulo.style!.color!,
        Theme.of(contexto).extension<JPalette>()!.card,
      ),
      greaterThanOrEqualTo(4.5),
    );
  });
}
