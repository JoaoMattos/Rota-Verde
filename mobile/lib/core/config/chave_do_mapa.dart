import 'package:flutter/foundation.dart';

/// A chave do Google Maps, e o que o aplicativo faz sem ela.
///
/// **Como a chave chega.** No aparelho, pela linha de comando do build e nunca
/// pelo repositório:
///
/// ```
/// flutter run --dart-define-from-file=chaves.json
/// ```
///
/// `chaves.json` fica na pasta `mobile/`, **fora do git** (o modelo é
/// `chaves.exemplo.json`) e traz `GOOGLE_MAPS_KEY_ANDROID` e
/// `GOOGLE_MAPS_KEY_IOS`. Uma chave por sistema, de propósito: cada uma é
/// restringida ao pacote do aplicativo (no Android, nome do pacote mais a
/// impressão digital SHA-1 da chave de assinatura; no iOS, o *bundle id*) e ao
/// *Maps SDK* da própria plataforma. É essa restrição, e não o sigilo, que
/// protege a chave: ela vai embutida no pacote do aplicativo, onde qualquer
/// pessoa com a ferramenta certa a lê.
///
/// **Por que não é variável da Render.** A Render guarda segredos do
/// *servidor*, que ninguém baixa. O Maps SDK roda dentro do aplicativo, no
/// aparelho; um segredo que o aparelho precisa ler deixou de ser segredo. O
/// servidor não usa o Google Maps (decisão de 24/09/2026: sem Geocoding nem
/// Places, que são pagos), então não há chave do Google na Render.
///
/// **Sem chave** o aplicativo continua inteiro: o mapa de ofertas usa o
/// OpenStreetMap (o mesmo mapa da web, [ProvedorDoMapa.osm]) e nada tenta abrir
/// o Maps SDK, que numa instalação sem chave derrubaria a tela ou ficaria em
/// branco. A chave só vale quando o build também pede o Google
/// (`MAPA_PROVEDOR=google`).
class ChaveDoMapa {
  ChaveDoMapa._();

  static const String _android = String.fromEnvironment(
    'GOOGLE_MAPS_KEY_ANDROID',
  );
  static const String _ios = String.fromEnvironment('GOOGLE_MAPS_KEY_IOS');

  /// Troca a resposta em teste. Fora de teste, fica nula.
  @visibleForTesting
  static bool? forcarDisponibilidade;

  /// `true` quando este build recebeu a chave da plataforma em que roda.
  static bool get disponivel {
    final forcada = forcarDisponibilidade;
    if (forcada != null) return forcada;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => _android.isNotEmpty,
      TargetPlatform.iOS => _ios.isNotEmpty,
      _ => false,
    };
  }
}
