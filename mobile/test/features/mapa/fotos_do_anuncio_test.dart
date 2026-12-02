import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/app_theme.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/presentation/oferta_sheet.dart';

import '../../support/app_harness.dart';
import '../../support/dispositivos.dart';
import '../../support/ofertas.dart';

/// As fotos no card da oferta: a lista do mapa traz só a miniatura da capa, e
/// a foto inteira vem pela rota da foto, junto do endereço da API.
void main() {
  final miniatura = 'data:image/png;base64,${base64Encode(pngMinimo)}';

  Oferta daLista({int total = 2}) {
    final json = ofertaJson()..['totalDeFotos'] = total;
    (json['materiais'] as List)[0]['fotos'] = [miniatura];
    return Oferta.fromJson(json);
  }

  Iterable<Image> daRede(WidgetTester tester) => tester.widgetList<Image>(
    find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage),
  );

  testWidgets(
    'no app, a foto inteira vem da rota da foto, com a miniatura por baixo',
    (tester) async {
      final h = await AppHarness.criar(entrar: false);
      addTearDown(h.dispose);

      await tester.pumpWidget(
        h.appCom(Scaffold(body: FotosDoAnuncio(oferta: daLista()))),
      );
      await tester.pump();

      final rede = daRede(tester).single.image as NetworkImage;
      expect(rede.url, 'https://example.test/api/coletas/1/fotos/0');
      expect(find.text('1 / 2'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
        findsOneWidget,
      );
    },
  );

  testWidgets('fora do app, sem o endereço da API, fica a capa que veio', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: FotosDoAnuncio(oferta: daLista(total: 3))),
      ),
    );
    await tester.pump();

    expect(daRede(tester), isEmpty);
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('anúncio sem foto mostra o desenho, sem ir à rede', (
    tester,
  ) async {
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);

    await tester.pumpWidget(
      h.appCom(
        Scaffold(body: FotosDoAnuncio(oferta: Oferta.fromJson(ofertaJson()))),
      ),
    );
    await tester.pump();

    expect(daRede(tester), isEmpty);
    expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
  });
}
