import 'dart:math' as math;

/// Distância **em linha reta**, em km, entre dois pontos (fórmula de
/// Haversine). Não é o caminho de carro: serve para dar uma ideia do tamanho do
/// trajeto, e quem a mostra deve dizer que é em linha reta.
double kmEntre(double lat1, double lng1, double lat2, double lng2) {
  const raio = 6371.0;
  double rad(double g) => g * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * raio * math.asin(math.sqrt(a.toDouble()));
}
