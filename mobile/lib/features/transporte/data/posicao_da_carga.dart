import '../../../core/geo/distancia.dart';

/// A posição da carga em trânsito como o comprador a vê (`GET /posicao/:id`).
class PosicaoDaCarga {
  const PosicaoDaCarga({
    required this.compartilhando,
    this.latitude,
    this.longitude,
    this.precisaoM,
    this.atualizadoEm,
    this.desatualizada = false,
  });

  /// A transportadora está compartilhando a posição desta carga.
  final bool compartilhando;
  final double? latitude;
  final double? longitude;
  final double? precisaoM;

  /// Quando o servidor recebeu a última posição.
  final DateTime? atualizadoEm;

  /// Passaram mais de 10 minutos sem posição nova: a que se vê pode já não
  /// valer.
  final bool desatualizada;

  bool get temPonto => latitude != null && longitude != null;

  /// A distância em linha reta, em km, até um ponto. `null` sem posição ou
  /// sem ponto.
  double? distanciaKm(double? lat, double? lng) {
    if (!temPonto || lat == null || lng == null) return null;
    return kmEntre(lat, lng, latitude!, longitude!);
  }

  /// Lê a resposta do servidor; `null` se ela não tem a forma esperada.
  static PosicaoDaCarga? tentar(Object? json) {
    if (json is! Map) return null;
    final compartilhando = json['compartilhando'] == true;
    if (!compartilhando) return const PosicaoDaCarga(compartilhando: false);
    double? numero(Object? v) => v is num ? v.toDouble() : null;
    final em = json['atualizadoEm'];
    return PosicaoDaCarga(
      compartilhando: true,
      latitude: numero(json['latitude']),
      longitude: numero(json['longitude']),
      precisaoM: numero(json['precisaoM']),
      atualizadoEm: em is String ? DateTime.tryParse(em)?.toLocal() : null,
      desatualizada: json['desatualizada'] == true,
    );
  }
}
