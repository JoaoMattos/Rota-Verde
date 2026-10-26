import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/j_palette.dart';

void main() {
  const claro = JPalette.light;
  const escuro = JPalette.dark;

  group('copyWith', () {
    test('troca só o que foi pedido', () {
      final p = claro.copyWith(bg: Colors.red, tint: Colors.blue);

      expect(p.bg, Colors.red);
      expect(p.tint, Colors.blue);
      expect(p.card, claro.card);
      expect(p.fg, claro.fg);
      expect(p.bad, claro.bad);
      expect(p.bubbleReceived, claro.bubbleReceived);
    });

    test('sem argumentos devolve uma paleta igual', () {
      final p = claro.copyWith();
      expect(p.bg, claro.bg);
      expect(p.tint, claro.tint);
      expect(p.glass2, claro.glass2);
    });
  });

  group('lerp', () {
    test('em 0 é a paleta de origem e em 1 é a de destino', () {
      expect(claro.lerp(escuro, 0).bg, claro.bg);
      expect(claro.lerp(escuro, 0).tint, claro.tint);
      expect(claro.lerp(escuro, 1).bg, escuro.bg);
      expect(claro.lerp(escuro, 1).tint, escuro.tint);
      expect(claro.lerp(escuro, 1).bubbleReceived, escuro.bubbleReceived);
    });

    test('no meio fica entre as duas', () {
      final meio = claro.lerp(escuro, 0.5);
      expect(meio.bg, Color.lerp(claro.bg, escuro.bg, 0.5));
      expect(meio.bg, isNot(claro.bg));
      expect(meio.bg, isNot(escuro.bg));
      expect(meio.fg, Color.lerp(claro.fg, escuro.fg, 0.5));
    });

    test('contra outra coisa que não é paleta, não muda nada', () {
      expect(claro.lerp(null, 0.5), same(claro));
    });
  });

  test('o verde da marca é o mesmo documentado (#0E7A44 no claro)', () {
    expect(claro.tint, const Color(0xFF0E7A44));
  });
}
