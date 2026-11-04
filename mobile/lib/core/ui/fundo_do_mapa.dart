import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/chave_do_mapa.dart';
import '../config/provedor_do_mapa.dart';
import 'fundo_do_mapa_osm.dart';
import 'projecao_mercator.dart';

/// Quem desenha o fundo do mapa de ofertas.
///
/// [alvo] é para onde a câmera deve estar (muda quando as ofertas mudam, e o
/// fundo anima até lá); [aoMover] recebe a câmera a cada quadro do arrasto e do
/// zoom, para os pinos acompanharem. O padrão é o [FundoDoMapaOsm] (o mapa da
/// web); o [FundoDoMapaGoogle] só entra com `MAPA_PROVEDOR=google` e a chave
/// (`ChaveDoMapa.disponivel`). Os testes passam um desenho próprio, porque nem
/// o Maps SDK nem a rede abrem num teste.
typedef ConstrutorDoFundoDoMapa =
    Widget Function(
      BuildContext context,
      CameraDoMapa alvo,
      ValueChanged<CameraDoMapa> aoMover,
    );

/// Troca o fundo do mapa nos testes (o Maps SDK não abre num teste).
@visibleForTesting
ConstrutorDoFundoDoMapa? fundoDoMapaParaTeste;

/// O fundo do mapa que este build tem, conforme o [ProvedorDoMapa]:
///
/// - `osm` (padrão): o OpenStreetMap, o mesmo mapa da web; não precisa de chave;
/// - `google`: o Google Maps, se o build recebeu a chave
///   (`ChaveDoMapa.disponivel`); sem a chave, cai no OpenStreetMap (um mapa de
///   verdade é melhor que um fundo em branco);
/// - `desenhado`: `null`, e quem pergunta usa o mapa desenhado ou esconde o que
///   só faz sentido com mapa de verdade.
ConstrutorDoFundoDoMapa? fundoDoMapaDoBuild() {
  final trocado = fundoDoMapaParaTeste;
  if (trocado != null) return trocado;
  final provedor = ProvedorDoMapa.atual;
  if (provedor == ProvedorDoMapa.desenhado) return null;
  if (provedor == ProvedorDoMapa.google && ChaveDoMapa.disponivel) {
    return (context, alvo, aoMover) =>
        FundoDoMapaGoogle(alvo: alvo, aoMover: aoMover);
  }
  return (context, alvo, aoMover) =>
      FundoDoMapaOsm(alvo: alvo, aoMover: aoMover);
}

/// O Google Maps como fundo, sem marcadores nativos: os pinos são widgets do
/// aplicativo por cima (ver [ProjecaoMercator]).
///
/// Sem giro nem inclinação, sem botões do próprio mapa e sem a bolinha de
/// localização do sistema: o aplicativo desenha a sua, e assim o mapa não pede
/// permissão de localização por conta própria. As cores seguem a paleta do
/// mapa desenhado, nos dois temas.
class FundoDoMapaGoogle extends StatefulWidget {
  const FundoDoMapaGoogle({super.key, required this.alvo, this.aoMover});

  final CameraDoMapa alvo;
  final ValueChanged<CameraDoMapa>? aoMover;

  @override
  State<FundoDoMapaGoogle> createState() => _FundoDoMapaGoogleState();
}

class _FundoDoMapaGoogleState extends State<FundoDoMapaGoogle> {
  GoogleMapController? _controller;

  static CameraPosition _posicao(CameraDoMapa c) =>
      CameraPosition(target: LatLng(c.latitude, c.longitude), zoom: c.zoom);

  @override
  void didUpdateWidget(FundoDoMapaGoogle antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.alvo != widget.alvo) {
      unawaited(
        _controller?.animateCamera(
          CameraUpdate.newCameraPosition(_posicao(widget.alvo)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    return GoogleMap(
      initialCameraPosition: _posicao(widget.alvo),
      style: escuro ? estiloEscuroDoMapa : estiloClaroDoMapa,
      onMapCreated: (c) => _controller = c,
      onCameraMove: (p) => widget.aoMover?.call(
        CameraDoMapa(
          latitude: p.target.latitude,
          longitude: p.target.longitude,
          zoom: p.zoom,
        ),
      ),
      minMaxZoomPreference: const MinMaxZoomPreference(3, 19),
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      zoomControlsEnabled: false,
      compassEnabled: false,
      mapToolbarEnabled: false,
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      indoorViewEnabled: false,
      trafficEnabled: false,
      buildingsEnabled: false,
    );
  }
}

/// Estilo do mapa no tema claro: as cores do mapa desenhado (terra, parque,
/// água, rua branca e via expressa amarela), sem ícones de comércio.
@visibleForTesting
const String estiloClaroDoMapa = '''
[
  {"elementType":"geometry","stylers":[{"color":"#f0ede6"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6b6b70"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#f0ede6"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#cfe6c5"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#d9d4c9"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#f8d77c"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#e0b54a"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#afd3ee"}]}
]
''';

/// Estilo do mapa no tema escuro.
@visibleForTesting
const String estiloEscuroDoMapa = '''
[
  {"elementType":"geometry","stylers":[{"color":"#26262a"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#9a9aa3"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#26262a"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#23392a"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#3e3e44"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#141416"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#7c6531"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#53431b"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#1d3850"}]}
]
''';
