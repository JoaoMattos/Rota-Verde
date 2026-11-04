import 'dart:async';

import 'package:rota_verde/core/config/provedor_do_mapa.dart';

/// Roda antes de cada arquivo de teste.
///
/// O build de verdade usa o mapa do OpenStreetMap, que baixa blocos da rede; um
/// teste não abre a rede. Então, nos testes, o mapa é o desenhado (sem rede),
/// como era sem chave. Quem testa o OpenStreetMap ou o Google troca isso de
/// propósito, com um provedor de blocos falso.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  ProvedorDoMapa.forcado = ProvedorDoMapa.desenhado;
  await testMain();
}
