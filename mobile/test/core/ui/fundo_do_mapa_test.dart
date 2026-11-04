import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:rota_verde/core/ui/fundo_do_mapa.dart';
import 'package:rota_verde/core/ui/projecao_mercator.dart';

/// Um Maps SDK de mentira: não abre mapa, só guarda com o que o aplicativo o
/// pediu. É o que dá para verificar sem chave e sem aparelho.
class _PlataformaDeMentira extends GoogleMapsFlutterPlatform {
  MapConfiguration? configuracao;
  MapWidgetConfiguration? widget;

  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) {
    configuracao = mapConfiguration;
    widget = widgetConfiguration;
    return const SizedBox.expand(key: Key('maps-sdk-de-mentira'));
  }
}

void main() {
  late _PlataformaDeMentira plataforma;
  late GoogleMapsFlutterPlatform original;

  setUp(() {
    original = GoogleMapsFlutterPlatform.instance;
    plataforma = _PlataformaDeMentira();
    GoogleMapsFlutterPlatform.instance = plataforma;
  });

  tearDown(() => GoogleMapsFlutterPlatform.instance = original);

  const alvo = CameraDoMapa(latitude: -22.9056, longitude: -47.0608, zoom: 12);

  Future<void> abrir(WidgetTester tester, {required Brightness tema}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: tema),
          home: const SizedBox(
            width: 390,
            height: 800,
            child: FundoDoMapaGoogle(alvo: alvo),
          ),
        ),
      );

  testWidgets('abre o mapa na câmera pedida', (tester) async {
    await abrir(tester, tema: Brightness.light);
    expect(find.byKey(const Key('maps-sdk-de-mentira')), findsOneWidget);
    final inicial = plataforma.widget!.initialCameraPosition;
    expect(inicial.target.latitude, -22.9056);
    expect(inicial.target.longitude, -47.0608);
    expect(inicial.zoom, 12);
  });

  testWidgets('desliga o que o aplicativo desenha ou não quer', (tester) async {
    await abrir(tester, tema: Brightness.light);
    final c = plataforma.configuracao!;
    // Os pinos acompanham o mapa só com a conta de Mercator, que não tem
    // giro nem inclinação.
    expect(c.rotateGesturesEnabled, isFalse);
    expect(c.tiltGesturesEnabled, isFalse);
    // O aplicativo desenha a bolinha da pessoa; sem a do sistema, o mapa não
    // pede permissão de localização por conta própria.
    expect(c.myLocationEnabled, isFalse);
    expect(c.myLocationButtonEnabled, isFalse);
    expect(c.zoomControlsEnabled, isFalse);
    expect(c.compassEnabled, isFalse);
    expect(c.mapToolbarEnabled, isFalse);
    expect(c.trafficEnabled, isFalse);
    expect(c.buildingsEnabled, isFalse);
    expect(c.minMaxZoomPreference, const MinMaxZoomPreference(3, 19));
  });

  testWidgets('o estilo segue o tema do aplicativo', (tester) async {
    await abrir(tester, tema: Brightness.light);
    expect(plataforma.configuracao!.style, estiloClaroDoMapa);

    // Um mapa novo, como quando o aplicativo abre já no tema escuro: o de
    // mentira só vê a configuração na criação.
    await tester.pumpWidget(const SizedBox());
    await abrir(tester, tema: Brightness.dark);
    expect(plataforma.configuracao!.style, estiloEscuroDoMapa);
  });

  test('os dois estilos são JSON de lista e escondem o comércio', () {
    for (final estilo in [estiloClaroDoMapa, estiloEscuroDoMapa]) {
      final texto = estilo.trim();
      expect(texto.startsWith('['), isTrue);
      expect(texto.endsWith(']'), isTrue);
      expect(texto, contains('"featureType":"poi"'));
      expect(texto, contains('"visibility":"off"'));
    }
  });
}
