import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/config/chave_do_mapa.dart';
import 'package:rota_verde/core/config/provedor_do_mapa.dart';
import 'package:rota_verde/core/device/abridor_de_links.dart';
import 'package:rota_verde/core/ui/fundo_do_mapa.dart';
import 'package:rota_verde/core/ui/fundo_do_mapa_osm.dart';
import 'package:rota_verde/core/ui/projecao_mercator.dart';

/// Um PNG de 1x1 transparente: o "bloco" que o provedor de mentira entrega.
final _blocoTransparente = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Um provedor de blocos que não usa a rede: guarda o que o mapa pediu.
class _BlocosDeMentira extends TileProvider {
  final pedidos = <TileCoordinates>[];

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    pedidos.add(coordinates);
    return MemoryImage(_blocoTransparente);
  }
}

class _AbridorDeMentira implements AbridorDeLinks {
  final abertos = <Uri>[];

  @override
  Future<bool> abrir(Uri endereco) async {
    abertos.add(endereco);
    return true;
  }
}

void main() {
  const campinas = CameraDoMapa(
    latitude: -22.9056,
    longitude: -47.0608,
    zoom: 12,
  );
  const saoPaulo = CameraDoMapa(
    latitude: -23.5505,
    longitude: -46.6333,
    zoom: 10,
  );

  late _BlocosDeMentira blocos;
  late _AbridorDeMentira abridor;
  late List<CameraDoMapa> cameras;

  setUp(() {
    blocos = _BlocosDeMentira();
    abridor = _AbridorDeMentira();
    cameras = [];
  });

  tearDown(() {
    ProvedorDoMapa.forcado = ProvedorDoMapa.desenhado;
    ChaveDoMapa.forcarDisponibilidade = null;
  });

  Future<void> abrir(
    WidgetTester tester, {
    CameraDoMapa alvo = campinas,
    Brightness tema = Brightness.light,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: tema),
      home: SizedBox(
        width: 390,
        height: 800,
        child: FundoDoMapaOsm(
          alvo: alvo,
          aoMover: cameras.add,
          provedorDeBlocos: blocos,
          abridorDeLinks: abridor,
        ),
      ),
    ),
  );

  testWidgets('abre o mapa na câmera pedida e pede blocos do OpenStreetMap', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(blocos.pedidos, isNotEmpty);
    // Zoom 12 em Campinas: coluna 1512 de 4096 (o mesmo cálculo do Mercator).
    expect(blocos.pedidos.every((b) => b.z == 12), isTrue);
    expect(blocos.pedidos.any((b) => b.x == 1512), isTrue);

    final camera = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    expect(camera.initialCenter.latitude, closeTo(-22.9056, 1e-9));
    expect(camera.initialCenter.longitude, closeTo(-47.0608, 1e-9));
    expect(camera.initialZoom, 12);
  });

  testWidgets('os blocos vêm do mesmo servidor da web e se identificam', (
    tester,
  ) async {
    await abrir(tester);
    final camada = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(
      camada.urlTemplate,
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    );
    // A política do OpenStreetMap manda identificar o aplicativo em cada pedido.
    expect(
      camada.tileProvider.headers['User-Agent'],
      'flutter_map (br.com.rotaverde.rota_verde)',
    );
    expect(camada.maxNativeZoom, 19);
  });

  testWidgets('sem giro, porque os pinos só sabem a conta sem rotação', (
    tester,
  ) async {
    await abrir(tester);
    final opcoes = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    final flags = opcoes.interactionOptions.flags;
    expect(flags & InteractiveFlag.rotate, 0);
    expect(flags & InteractiveFlag.drag, isNot(0));
    expect(flags & InteractiveFlag.pinchZoom, isNot(0));
    expect(flags & InteractiveFlag.doubleTapZoom, isNot(0));
    expect(opcoes.minZoom, 3);
    expect(opcoes.maxZoom, 19);
  });

  testWidgets('no tema escuro os blocos são invertidos; no claro, não', (
    tester,
  ) async {
    await abrir(tester);
    expect(
      tester.widget<TileLayer>(find.byType(TileLayer)).tileBuilder,
      isNull,
    );

    await tester.pumpWidget(const SizedBox());
    await abrir(tester, tema: Brightness.dark);
    expect(
      tester.widget<TileLayer>(find.byType(TileLayer)).tileBuilder,
      darkModeTileBuilder,
    );
  });

  testWidgets('trocar o tema com o mapa aberto não fecha o provedor de blocos', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump();
    final antes = tester.state(find.byType(FlutterMap));

    await abrir(tester, tema: Brightness.dark);
    // O MaterialApp leva um instante para trocar de tema.
    await tester.pump(const Duration(milliseconds: 300));
    // O mesmo mapa (e a mesma camada de blocos) continua de pé, só com o filtro.
    expect(tester.state(find.byType(FlutterMap)), same(antes));
    expect(
      tester.widget<TileLayer>(find.byType(TileLayer)).tileBuilder,
      darkModeTileBuilder,
    );
  });

  testWidgets('arrastar o mapa avisa a nova câmera (os pinos acompanham)', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump();
    cameras.clear();

    // Arrastar para a direita leva o mapa para a direita: o centro anda para o
    // oeste (a longitude diminui) e a latitude quase não muda.
    await tester.drag(find.byType(FlutterMap), const Offset(120, 0));
    await tester.pump();

    expect(cameras, isNotEmpty);
    final ultima = cameras.last;
    expect(ultima.longitude, lessThan(campinas.longitude));
    expect(ultima.latitude, closeTo(campinas.latitude, 0.01));
    expect(ultima.zoom, closeTo(campinas.zoom, 1e-9));

    // E a projeção dos pinos bate com o que o mapa mostra: o centro antigo
    // caiu 120 pontos à direita do centro da tela.
    final projecao = ProjecaoMercator(ultima, const Size(390, 800));
    final ondeFicouOAntigo = projecao.paraTela(
      campinas.latitude,
      campinas.longitude,
    );
    expect(ondeFicouOAntigo.dx, closeTo(195 + 120, 1.5));
    expect(ondeFicouOAntigo.dy, closeTo(400, 1.5));
  });

  testWidgets('quando o alvo muda, o mapa desliza até lá avisando a câmera', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump();
    cameras.clear();

    await abrir(tester, alvo: saoPaulo);
    await tester.pump(const Duration(milliseconds: 200));
    expect(cameras, isNotEmpty);
    final meio = cameras.last;
    expect(meio.latitude, isNot(closeTo(saoPaulo.latitude, 1e-6)));

    await tester.pump(const Duration(milliseconds: 400));
    final fim = cameras.last;
    expect(fim.latitude, closeTo(saoPaulo.latitude, 1e-6));
    expect(fim.longitude, closeTo(saoPaulo.longitude, 1e-6));
    expect(fim.zoom, closeTo(saoPaulo.zoom, 1e-6));
  });

  testWidgets('o crédito do OpenStreetMap fica à vista e abre os direitos', (
    tester,
  ) async {
    await abrir(tester);
    expect(find.text('© colaboradores do OpenStreetMap'), findsOneWidget);

    await tester.tap(find.text('© colaboradores do OpenStreetMap'));
    await tester.pump();
    expect(abridor.abertos, [
      Uri.parse('https://www.openstreetmap.org/copyright'),
    ]);
  });

  group('qual fundo o build usa', () {
    Future<Widget?> fundoDoBuild(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      final construtor = fundoDoMapaDoBuild();
      if (construtor == null) return null;
      return construtor(
        tester.element(find.byType(SizedBox)),
        campinas,
        (_) {},
      );
    }

    testWidgets('padrão do build: OpenStreetMap, sem precisar de chave', (
      tester,
    ) async {
      ProvedorDoMapa.forcado = ProvedorDoMapa.osm;
      ChaveDoMapa.forcarDisponibilidade = false;
      expect(await fundoDoBuild(tester), isA<FundoDoMapaOsm>());
    });

    testWidgets('OpenStreetMap mesmo com a chave do Google no build', (
      tester,
    ) async {
      ProvedorDoMapa.forcado = ProvedorDoMapa.osm;
      ChaveDoMapa.forcarDisponibilidade = true;
      expect(await fundoDoBuild(tester), isA<FundoDoMapaOsm>());
    });

    testWidgets('Google, quando pedido e com a chave', (tester) async {
      ProvedorDoMapa.forcado = ProvedorDoMapa.google;
      ChaveDoMapa.forcarDisponibilidade = true;
      expect(await fundoDoBuild(tester), isA<FundoDoMapaGoogle>());
    });

    testWidgets('Google pedido sem a chave cai no OpenStreetMap', (
      tester,
    ) async {
      ProvedorDoMapa.forcado = ProvedorDoMapa.google;
      ChaveDoMapa.forcarDisponibilidade = false;
      expect(await fundoDoBuild(tester), isA<FundoDoMapaOsm>());
    });

    testWidgets('desenhado: nenhum fundo, quem pergunta usa o desenho', (
      tester,
    ) async {
      ProvedorDoMapa.forcado = ProvedorDoMapa.desenhado;
      expect(await fundoDoBuild(tester), isNull);
    });
  });

  test(
    'o nome do provedor vem da linha de comando e erro vira OpenStreetMap',
    () {
      expect(ProvedorDoMapa.doTexto('osm'), ProvedorDoMapa.osm);
      expect(ProvedorDoMapa.doTexto('google'), ProvedorDoMapa.google);
      expect(ProvedorDoMapa.doTexto(' Google '), ProvedorDoMapa.google);
      expect(ProvedorDoMapa.doTexto('desenhado'), ProvedorDoMapa.desenhado);
      expect(ProvedorDoMapa.doTexto(''), ProvedorDoMapa.osm);
      expect(ProvedorDoMapa.doTexto('gogle'), ProvedorDoMapa.osm);
    },
  );
}
