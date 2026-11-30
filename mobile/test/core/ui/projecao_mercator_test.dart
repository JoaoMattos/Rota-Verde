import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/projecao_mercator.dart';

void main() {
  const tela = Size(390, 844);

  group('ProjecaoMercator.paraTela', () {
    test('o centro da câmera cai no centro da tela', () {
      const camera = CameraDoMapa(
        latitude: -22.9056,
        longitude: -47.0608,
        zoom: 12,
      );
      final p = const ProjecaoMercator(
        camera,
        tela,
      ).paraTela(-22.9056, -47.0608);
      expect(p.dx, closeTo(195, 1e-9));
      expect(p.dy, closeTo(422, 1e-9));
    });

    test('no zoom 0 o mundo tem 256 pontos de largura', () {
      const camera = CameraDoMapa(latitude: 0, longitude: 0, zoom: 0);
      const projecao = ProjecaoMercator(camera, Size(256, 256));
      // 90° a leste é um quarto do mundo: 64 pontos à direita do centro.
      expect(projecao.paraTela(0, 90).dx, closeTo(128 + 64, 1e-9));
      expect(projecao.paraTela(0, -90).dx, closeTo(128 - 64, 1e-9));
      // No equador, a latitude 0 é o meio do mundo.
      expect(projecao.paraTela(0, 0).dy, closeTo(128, 1e-9));
    });

    test('norte fica em cima e leste à direita', () {
      const camera = CameraDoMapa(latitude: -22.9, longitude: -47.0, zoom: 10);
      const projecao = ProjecaoMercator(camera, tela);
      final centro = projecao.paraTela(-22.9, -47.0);
      expect(projecao.paraTela(-22.8, -47.0).dy, lessThan(centro.dy));
      expect(projecao.paraTela(-22.9, -46.9).dx, greaterThan(centro.dx));
    });

    test('um nível de zoom dobra a distância até o centro', () {
      const um = CameraDoMapa(latitude: -22.9, longitude: -47.0, zoom: 10);
      const dois = CameraDoMapa(latitude: -22.9, longitude: -47.0, zoom: 11);
      final a = const ProjecaoMercator(um, tela).paraTela(-22.7, -46.8);
      final b = const ProjecaoMercator(dois, tela).paraTela(-22.7, -46.8);
      final centro = Offset(tela.width / 2, tela.height / 2);
      expect((b - centro).distance, closeTo((a - centro).distance * 2, 1e-6));
    });

    test(
      'o Mercator estica a latitude: um grau vale mais longe do equador',
      () {
        const perto = CameraDoMapa(latitude: 0, longitude: 0, zoom: 8);
        const longe = CameraDoMapa(latitude: 60, longitude: 0, zoom: 8);
        final noEquador = const ProjecaoMercator(perto, tela).paraTela(1, 0).dy;
        final aSessenta = const ProjecaoMercator(
          longe,
          tela,
        ).paraTela(61, 0).dy;
        expect(
          (tela.height / 2 - aSessenta).abs(),
          greaterThan((tela.height / 2 - noEquador).abs() * 1.9),
        );
      },
    );

    test('latitude fora do limite do Mercator não vira infinito', () {
      const camera = CameraDoMapa(latitude: 0, longitude: 0, zoom: 3);
      final p = const ProjecaoMercator(camera, tela).paraTela(90, 0);
      expect(p.dy.isFinite, isTrue);
    });
  });

  group('ProjecaoMercator.enquadrar', () {
    // A mesma faixa livre que a tela do mapa usa acima da folha de ofertas.
    final area = Rect.fromLTRB(
      52,
      130 + 47,
      tela.width - 52,
      tela.height * 0.46,
    );

    const campinas = (-22.9056, -47.0608);
    const sumare = (-22.8219, -47.2669);
    const valinhos = (-22.95, -47.1);

    test('todos os pontos caem dentro da faixa livre', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [campinas, sumare, valinhos],
        tamanho: tela,
        area: area,
      );
      final projecao = ProjecaoMercator(camera, tela);
      for (final (la, lo) in [campinas, sumare, valinhos]) {
        final p = projecao.paraTela(la, lo);
        expect(p.dx, inInclusiveRange(area.left - 1e-6, area.right + 1e-6));
        expect(p.dy, inInclusiveRange(area.top - 1e-6, area.bottom + 1e-6));
      }
    });

    test('o conjunto fica centrado na faixa livre, e não na tela', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [campinas, sumare, valinhos],
        tamanho: tela,
        area: area,
      );
      final projecao = ProjecaoMercator(camera, tela);
      final ps = [
        for (final (la, lo) in [campinas, sumare, valinhos])
          projecao.paraTela(la, lo),
      ];
      final minX = ps.map((p) => p.dx).reduce(math.min);
      final maxX = ps.map((p) => p.dx).reduce(math.max);
      expect((minX + maxX) / 2, closeTo(area.center.dx, 1));
      // O Mercator não é linear na vertical, mas para 20 km a diferença é
      // de décimos de ponto.
      final minY = ps.map((p) => p.dy).reduce(math.min);
      final maxY = ps.map((p) => p.dy).reduce(math.max);
      expect((minY + maxY) / 2, closeTo(area.center.dy, 1));
    });

    test('o conjunto ocupa a faixa toda no eixo que aperta', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [campinas, sumare],
        tamanho: tela,
        area: area,
      );
      final projecao = ProjecaoMercator(camera, tela);
      final a = projecao.paraTela(campinas.$1, campinas.$2);
      final b = projecao.paraTela(sumare.$1, sumare.$2);
      final largura = (a.dx - b.dx).abs();
      final altura = (a.dy - b.dy).abs();
      // Um dos dois eixos encosta nas bordas da faixa (o outro sobra).
      expect(
        math.max(largura / area.width, altura / area.height),
        closeTo(1, 1e-6),
      );
    });

    test('um ponto só abre no zoom de bairro, no centro da faixa', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [campinas],
        tamanho: tela,
        area: area,
      );
      expect(camera.zoom, 14);
      final p = ProjecaoMercator(
        camera,
        tela,
      ).paraTela(campinas.$1, campinas.$2);
      expect(p.dx, closeTo(area.center.dx, 1e-6));
      expect(p.dy, closeTo(area.center.dy, 1e-6));
    });

    test('pontos quase juntos não viram um zoom absurdo', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [campinas, (-22.90561, -47.06081)],
        tamanho: tela,
        area: area,
      );
      expect(camera.zoom, 16);
    });

    test('pontos muito distantes não afastam o mapa além do zoom mínimo', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [(-33.7, -53.4), (5.2, -60.0), (-9.0, -73.9), (-7.1, -34.8)],
        tamanho: tela,
        area: area,
      );
      expect(camera.zoom, inInclusiveRange(3, 5));
    });

    test('uma faixa de tamanho zero não quebra a conta', () {
      final camera = ProjecaoMercator.enquadrar(
        pontos: [campinas, sumare],
        tamanho: tela,
        area: Rect.zero,
      );
      expect(camera.zoom.isFinite, isTrue);
      expect(camera.latitude.isFinite, isTrue);
    });
  });

  test('CameraDoMapa compara por valor', () {
    const a = CameraDoMapa(latitude: 1, longitude: 2, zoom: 3);
    const b = CameraDoMapa(latitude: 1, longitude: 2, zoom: 3);
    const c = CameraDoMapa(latitude: 1, longitude: 2, zoom: 4);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
  });
}
