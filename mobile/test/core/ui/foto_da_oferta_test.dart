import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/core/ui/foto.dart';

import '../../support/dispositivos.dart';
import '../../support/fontes.dart';

/// A foto do anúncio: o servidor a guarda como texto (data URL ou endereço), e
/// qualquer coisa que não dê para desenhar cai no placeholder, nunca num erro.
void main() {
  setUpAll(cargarFontes);

  Future<void> mostrar(WidgetTester tester, FotoDaOferta foto) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: Center(child: foto)),
      ),
    );
    await tester.pump();
  }

  /// A foto desenhada de verdade (e não o placeholder em degradê).
  Finder imagem() => find.byType(Image);

  testWidgets('sem fonte, mostra o placeholder', (tester) async {
    await mostrar(tester, const FotoDaOferta());
    expect(imagem(), findsNothing);
    expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
  });

  testWidgets('data URL de imagem vira a foto', (tester) async {
    await mostrar(
      tester,
      FotoDaOferta(fonte: 'data:image/png;base64,${base64Encode(pngMinimo)}'),
    );
    expect(imagem(), findsOneWidget);
  });

  testWidgets('data URL com base64 quebrado cai no placeholder', (
    tester,
  ) async {
    await mostrar(
      tester,
      const FotoDaOferta(fonte: 'data:image/png;base64,@@@isso-nao-e-base64'),
    );
    expect(imagem(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('data URL sem vírgula e texto qualquer caem no placeholder', (
    tester,
  ) async {
    await mostrar(tester, const FotoDaOferta(fonte: 'data:image/png'));
    expect(imagem(), findsNothing);
    await mostrar(tester, const FotoDaOferta(fonte: 'foto-que-nao-existe.jpg'));
    expect(imagem(), findsNothing);
  });

  testWidgets('endereço https vira imagem de rede, com placeholder se falhar', (
    tester,
  ) async {
    await mostrar(
      tester,
      const FotoDaOferta(fonte: 'https://exemplo.invalid/foto.jpg'),
    );
    expect(imagem(), findsOneWidget);
    // O teste não tem rede: a imagem falha e o `errorBuilder` entra.
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
  });

  testWidgets('"2 / 3" aparece só com posição e total', (tester) async {
    await mostrar(tester, const FotoDaOferta(indice: 2, total: 3));
    expect(find.text('2 / 3'), findsOneWidget);

    await mostrar(tester, const FotoDaOferta(indice: 2));
    expect(find.text('2 / 3'), findsNothing);
  });

  group('a foto inteira pela rede, com a miniatura por baixo', () {
    final miniatura = 'data:image/png;base64,${base64Encode(pngMinimo)}';

    Finder daMemoria() =>
        find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage);
    Finder daRede() =>
        find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage);

    testWidgets('enquanto a foto não chega, a miniatura segura o lugar', (
      tester,
    ) async {
      await mostrar(
        tester,
        FotoDaOferta(
          fonte: 'https://exemplo.invalid/coletas/1/fotos/0',
          miniatura: miniatura,
        ),
      );
      expect(daRede(), findsOneWidget);
      expect(daMemoria(), findsOneWidget);
    });

    testWidgets('se a foto não vier, fica a miniatura, sem erro', (
      tester,
    ) async {
      await mostrar(
        tester,
        FotoDaOferta(
          fonte: 'https://exemplo.invalid/coletas/1/fotos/0',
          miniatura: miniatura,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(daMemoria(), findsOneWidget);
    });

    testWidgets('a galeria mostra uma foto por vez e desliza para a próxima', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: GaleriaDaOferta(
                fotos: [
                  (
                    inteira: 'https://exemplo.invalid/f/0',
                    miniatura: miniatura,
                  ),
                  (inteira: 'https://exemplo.invalid/f/1', miniatura: null),
                  (inteira: 'https://exemplo.invalid/f/2', miniatura: null),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('1 / 3'), findsOneWidget);
      // Só a foto que aparece vai à rede.
      expect(daRede(), findsOneWidget);
      expect(find.bySemanticsLabel('Foto 1 de 3 do resíduo'), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantica.dispose();
    });

    testWidgets('com uma foto só, não há o que deslizar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: GaleriaDaOferta(
              fotos: [
                (inteira: 'https://exemplo.invalid/f/0', miniatura: null),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(PageView), findsNothing);
      expect(find.text('1 / 1'), findsOneWidget);
    });
  });
}
