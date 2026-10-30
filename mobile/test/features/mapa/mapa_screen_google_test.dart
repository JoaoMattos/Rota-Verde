import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/ui/mapa_simulado.dart';
import 'package:rota_verde/core/ui/pin.dart';
import 'package:rota_verde/core/ui/projecao_mercator.dart';
import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/presentation/mapa_screen.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';
import '../../support/ofertas.dart';

/// O mapa de ofertas com o Google Maps no fundo. O Maps SDK não abre num teste,
/// então o fundo é um quadro liso que registra a câmera pedida e guarda o
/// `aoMover`: com ele o teste faz o papel do mapa que se mexe.
void main() {
  setUpAll(cargarFontes);

  const usuario = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador],
    latitude: -22.9056,
    longitude: -47.0608,
  );

  final pead = oferta(id: 1);
  final pebd = oferta(
    id: 2,
    titulo: 'Filme stretch PEBD',
    lat: -22.8219,
    lng: -47.2669,
  );

  late List<CameraDoMapa> alvos;
  late ValueChanged<CameraDoMapa> mover;
  const chaveDoFundo = Key('fundo-do-mapa');

  Widget fundo(
    BuildContext context,
    CameraDoMapa alvo,
    ValueChanged<CameraDoMapa> aoMover,
  ) {
    if (alvos.isEmpty || alvos.last != alvo) alvos.add(alvo);
    mover = aoMover;
    return const ColoredBox(key: chaveDoFundo, color: Color(0xFF334455));
  }

  Future<RepositorioDeMentira> abrir(
    WidgetTester tester,
    List<Oferta> ofertas, {
    Object? erro,
    bool comFundo = true,
  }) async {
    alvos = [];
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    final repo = RepositorioDeMentira(ofertas, erro: erro);
    await tester.pumpWidget(
      h.appCom(
        MapaScreen(
          usuario: usuario,
          repositorio: repo,
          construtorDoFundo: comFundo ? fundo : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  /// Onde cada pino está, no sistema de coordenadas do próprio mapa.
  List<Offset> centrosDosPinos(WidgetTester tester) {
    final origem = tester.getTopLeft(find.byKey(chaveDoFundo));
    final centros = [
      for (final pino in find.byType(JPin).evaluate())
        tester.getCenter(find.byWidget(pino.widget)) - origem,
    ];
    centros.sort((a, b) => a.dx.compareTo(b.dx));
    return centros;
  }

  List<Offset> esperados(
    WidgetTester tester,
    CameraDoMapa camera,
    List<Oferta> ofertas,
  ) {
    final projecao = ProjecaoMercator(
      camera,
      tester.getSize(find.byKey(chaveDoFundo)),
    );
    final centros = [
      for (final o in ofertas) projecao.paraTela(o.latitude, o.longitude),
    ];
    centros.sort((a, b) => a.dx.compareTo(b.dx));
    return centros;
  }

  void confere(List<Offset> real, List<Offset> esperado) {
    expect(real, hasLength(esperado.length));
    for (var i = 0; i < real.length; i++) {
      expect(real[i].dx, closeTo(esperado[i].dx, 0.01), reason: 'pino $i, x');
      expect(real[i].dy, closeTo(esperado[i].dy, 0.01), reason: 'pino $i, y');
    }
  }

  testWidgets('com o mapa real não desenha o mapa de reserva', (tester) async {
    await abrir(tester, [pead, pebd]);
    expect(find.byKey(chaveDoFundo), findsOneWidget);
    expect(find.byType(MapaSimulado), findsNothing);
  });

  testWidgets('sem o mapa real (sem chave), o mapa desenhado continua', (
    tester,
  ) async {
    await abrir(tester, [pead, pebd], comFundo: false);
    expect(find.byType(MapaSimulado), findsOneWidget);
    expect(find.byKey(chaveDoFundo), findsNothing);
    expect(find.byType(JPin), findsNWidgets(2));
  });

  testWidgets('os pinos ficam onde a projeção do Google os põe', (
    tester,
  ) async {
    await abrir(tester, [pead, pebd]);
    confere(
      centrosDosPinos(tester),
      esperados(tester, alvos.last, [pead, pebd]),
    );
  });

  testWidgets('o enquadramento inicial deixa todos os pinos acima da folha', (
    tester,
  ) async {
    await abrir(tester, [pead, pebd]);
    final tela = tester.getSize(find.byKey(chaveDoFundo));
    for (final c in centrosDosPinos(tester)) {
      expect(c.dx, inInclusiveRange(52 - 0.01, tela.width - 52 + 0.01));
      expect(c.dy, inInclusiveRange(130 - 0.01, tela.height * 0.46 + 0.01));
    }
  });

  testWidgets('quando o mapa se mexe, os pinos acompanham', (tester) async {
    await abrir(tester, [pead, pebd]);
    final antes = centrosDosPinos(tester);

    final alvo = alvos.last;
    final depois = CameraDoMapa(
      latitude: alvo.latitude + 0.01,
      longitude: alvo.longitude - 0.02,
      zoom: alvo.zoom + 1,
    );
    mover(depois);
    await tester.pump();

    final real = centrosDosPinos(tester);
    expect(real[0], isNot(antes[0]));
    confere(real, esperados(tester, depois, [pead, pebd]));
    // Um zoom a mais afasta os pinos um do outro, na razão de dois.
    final antesEntre = (antes[1] - antes[0]).distance;
    final depoisEntre = (real[1] - real[0]).distance;
    expect(depoisEntre, closeTo(antesEntre * 2, 0.05));
  });

  testWidgets('a pessoa que arrastou o mapa não o vê voltar sozinho', (
    tester,
  ) async {
    await abrir(tester, [pead, pebd]);
    // Dois alvos até aqui: o endereço da pessoa enquanto as ofertas carregam, e
    // o enquadramento de todas depois que chegam.
    expect(alvos, hasLength(2));
    final alvo = alvos.last;
    mover(
      CameraDoMapa(
        latitude: alvo.latitude + 0.05,
        longitude: alvo.longitude,
        zoom: alvo.zoom - 1,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // O mapa só recebe um alvo novo quando os pontos mudam, não quando a
    // pessoa o arrasta.
    expect(alvos, hasLength(2));
  });

  testWidgets('ofertas novas levam o mapa a um novo enquadramento', (
    tester,
  ) async {
    final repo = await abrir(
      tester,
      const [],
      erro: const ApiException('Servidor fora do ar'),
    );
    // Sem ofertas, só o endereço da pessoa: zoom de bairro.
    expect(alvos, hasLength(1));
    expect(alvos.single.zoom, 14);

    repo.erro = null;
    repo.ofertas = [pead, pebd];
    await tester.fling(
      find.text('Buscar material ou empresa').first,
      const Offset(0, -700),
      3000,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();

    expect(alvos, hasLength(2));
    // As duas ofertas e a pessoa ficam a uns 20 km: a câmera se afasta.
    expect(alvos.last.zoom, lessThan(14));
    expect(alvos.last.zoom, greaterThan(8));
  });

  testWidgets('sem ofertas e sem endereço, o mapa abre no Brasil', (
    tester,
  ) async {
    alvos = [];
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      h.appCom(
        MapaScreen(
          usuario: const User(
            id: 9,
            nomeCompleto: 'Sem Endereço',
            email: 'sem@example.test',
            roles: [UserRole.comprador],
          ),
          repositorio: RepositorioDeMentira(const []),
          construtorDoFundo: fundo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(alvos.single.zoom, 4);
    expect(alvos.single.latitude, closeTo(-14.235, 1e-9));
    expect(find.byType(JPin), findsNothing);
  });
}
