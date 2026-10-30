import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/config/chave_do_mapa.dart';

void main() {
  tearDown(() {
    ChaveDoMapa.forcarDisponibilidade = null;
    debugDefaultTargetPlatformOverride = null;
  });

  test('sem --dart-define, o build não tem chave em nenhuma plataforma', () {
    for (final plataforma in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = plataforma;
      expect(ChaveDoMapa.disponivel, isFalse, reason: 'plataforma $plataforma');
    }
  });

  test('o teste pode ligar e desligar a chave', () {
    ChaveDoMapa.forcarDisponibilidade = true;
    expect(ChaveDoMapa.disponivel, isTrue);
    ChaveDoMapa.forcarDisponibilidade = false;
    expect(ChaveDoMapa.disponivel, isFalse);
  });
}
