import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Onde o mapa está olhando: o centro e o zoom, no mesmo sentido do Google
/// Maps (zoom 0 mostra o mundo todo numa faixa de 256 pontos de largura).
///
/// O mapa do aplicativo não gira nem inclina (os gestos ficam desligados), por
/// isso estes três números bastam para saber onde cada coordenada cai na tela.
@immutable
class CameraDoMapa {
  const CameraDoMapa({
    required this.latitude,
    required this.longitude,
    required this.zoom,
  });

  final double latitude;
  final double longitude;
  final double zoom;

  @override
  bool operator ==(Object other) =>
      other is CameraDoMapa &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.zoom == zoom;

  @override
  int get hashCode => Object.hash(latitude, longitude, zoom);

  @override
  String toString() => 'CameraDoMapa($latitude, $longitude, zoom $zoom)';
}

/// A conta que leva latitude e longitude para um ponto da tela, sem perguntar
/// ao mapa.
///
/// Os pinos do aplicativo são *widgets* comuns por cima do mapa (o mesmo
/// [JPin] do mapa desenhado), não marcadores nativos. Para eles acompanharem o
/// mapa a cada quadro do arrasto, a posição sai desta projeção de Mercator, que
/// é a do Google Maps: uma conta de poucas linhas, síncrona e testável sem
/// aparelho, em vez de uma chamada à plataforma por pino por quadro.
class ProjecaoMercator {
  const ProjecaoMercator(this.camera, this.tamanho);

  final CameraDoMapa camera;

  /// O tamanho da área do mapa, em pontos lógicos.
  final Size tamanho;

  /// A largura de uma tela de mapa no zoom 0.
  static const double ladoDoMundoNoZoom0 = 256;

  /// O Mercator só vai até aqui; além disso, o seno chega a ±1 e o logaritmo
  /// explode.
  static const double _limiteDeLatitude = 85.0511287798;

  static double _x(double longitude, double mundo) =>
      (longitude + 180) / 360 * mundo;

  static double _y(double latitude, double mundo) {
    final s = math.sin(
      latitude.clamp(-_limiteDeLatitude, _limiteDeLatitude) * math.pi / 180,
    );
    return (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * mundo;
  }

  static double _latitudeDe(double y, double mundo) {
    final n = math.pi * (1 - 2 * y / mundo);
    return math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
  }

  static double _longitudeDe(double x, double mundo) => x / mundo * 360 - 180;

  /// O ponto da tela onde a coordenada cai (pode ficar fora da área visível).
  Offset paraTela(double latitude, double longitude) {
    final mundo = ladoDoMundoNoZoom0 * math.pow(2, camera.zoom);
    return Offset(
      tamanho.width / 2 + _x(longitude, mundo) - _x(camera.longitude, mundo),
      tamanho.height / 2 + _y(latitude, mundo) - _y(camera.latitude, mundo),
    );
  }

  /// A câmera que mostra [pontos] (latitude, longitude) dentro de [area], um
  /// retângulo da própria tela.
  ///
  /// [area] é a faixa livre acima da folha de ofertas: os pinos têm de caber
  /// ali e não atrás da folha. Um ponto só (ou pontos quase juntos) não pode
  /// virar um zoom absurdo, então o zoom nunca passa de [zoomMaximo], e um
  /// ponto sozinho abre em [zoomDeUmPonto].
  static CameraDoMapa enquadrar({
    required Iterable<(double, double)> pontos,
    required Size tamanho,
    required Rect area,
    double zoomMinimo = 3,
    double zoomMaximo = 16,
    double zoomDeUmPonto = 14,
  }) {
    assert(pontos.isNotEmpty, 'enquadrar precisa de ao menos um ponto');
    var minU = double.infinity, maxU = -double.infinity;
    var minV = double.infinity, maxV = -double.infinity;
    for (final (latitude, longitude) in pontos) {
      final u = _x(longitude, 1);
      final v = _y(latitude, 1);
      minU = math.min(minU, u);
      maxU = math.max(maxU, u);
      minV = math.min(minV, v);
      maxV = math.max(maxV, v);
    }
    final largura = math.max(1.0, area.width);
    final altura = math.max(1.0, area.height);
    final du = maxU - minU;
    final dv = maxV - minV;
    double zoom;
    if (du < 1e-9 && dv < 1e-9) {
      zoom = zoomDeUmPonto;
    } else {
      // Quanto zoom cabe em cada eixo: lado da área = 256 * 2^zoom * extensão.
      final porX = du < 1e-9
          ? double.infinity
          : math.log(largura / (ladoDoMundoNoZoom0 * du)) / math.ln2;
      final porY = dv < 1e-9
          ? double.infinity
          : math.log(altura / (ladoDoMundoNoZoom0 * dv)) / math.ln2;
      zoom = math.min(porX, porY);
    }
    zoom = zoom.clamp(zoomMinimo, zoomMaximo);

    // O centro do conjunto tem de cair no centro da área, e não no da tela.
    final mundo = ladoDoMundoNoZoom0 * math.pow(2, zoom);
    final x = (minU + maxU) / 2 * mundo + (tamanho.width / 2 - area.center.dx);
    final y = (minV + maxV) / 2 * mundo + (tamanho.height / 2 - area.center.dy);
    return CameraDoMapa(
      latitude: _latitudeDe(y, mundo),
      longitude: _longitudeDe(x, mundo),
      zoom: zoom,
    );
  }
}
