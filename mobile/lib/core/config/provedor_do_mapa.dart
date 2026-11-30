import 'package:flutter/foundation.dart';

/// Quem desenha o fundo do mapa de ofertas neste build.
///
/// Escolhido na linha de comando, junto com as chaves (`chaves.json`):
///
/// ```
/// flutter run --dart-define=MAPA_PROVEDOR=google --dart-define-from-file=chaves.json
/// ```
///
/// - [osm] (padrão): OpenStreetMap, o **mesmo mapa da web** (Leaflet com os
///   blocos de `tile.openstreetmap.org`). Não precisa de chave nem de conta.
/// - [google]: o Google Maps. Precisa da chave da plataforma
///   ([ChaveDoMapa]); sem ela o build cai no [osm], e não num mapa em branco.
/// - [desenhado]: o mapa desenhado ([MapaSimulado]), sem rede. É o que os
///   testes usam.
enum ProvedorDoMapa {
  osm,
  google,
  desenhado;

  static const String _definido = String.fromEnvironment(
    'MAPA_PROVEDOR',
    defaultValue: 'osm',
  );

  /// Troca a resposta em teste. Fora de teste, fica nula.
  @visibleForTesting
  static ProvedorDoMapa? forcado;

  /// O provedor deste build.
  static ProvedorDoMapa get atual => forcado ?? doTexto(_definido);

  /// Lê o nome vindo da linha de comando; qualquer coisa desconhecida vira
  /// [osm], para um erro de digitação não deixar o app sem mapa.
  @visibleForTesting
  static ProvedorDoMapa doTexto(String texto) =>
      switch (texto.trim().toLowerCase()) {
        'google' => google,
        'desenhado' => desenhado,
        _ => osm,
      };
}
