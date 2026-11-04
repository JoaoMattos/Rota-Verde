import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/ui/projecao_mercator.dart';
import 'package:rota_verde/features/vender/presentation/seletor_de_local.dart';

import '../../support/app_harness.dart';
import '../../support/fontes.dart';

/// O seletor de local com um fundo de mentira: o Maps SDK não abre num teste.
/// O teste faz o papel do mapa que se mexe, chamando o `aoMover` que recebeu.
void main() {
  setUpAll(cargarFontes);

  late List<CameraDoMapa> alvos;
  late ValueChanged<CameraDoMapa> mover;
  LocalConfirmado? resultado;
  var terminou = false;

  Widget fundo(
    BuildContext context,
    CameraDoMapa alvo,
    ValueChanged<CameraDoMapa> aoMover,
  ) {
    alvos.add(alvo);
    mover = aoMover;
    return const ColoredBox(
      key: Key('fundo-do-seletor'),
      color: Color(0xFF334455),
    );
  }

  Future<void> abrir(WidgetTester tester) async {
    alvos = [];
    resultado = null;
    terminou = false;
    usarTelaDeCelular(tester);
    final h = await AppHarness.criar(entrar: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      h.appCom(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                resultado = await mostrarSeletorDeLocal(
                  context,
                  latitude: -22.9056,
                  longitude: -47.0608,
                  fundo: fundo,
                );
                terminou = true;
              },
              child: const Text('abrir o seletor'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir o seletor'));
    await tester.pumpAndSettle();
  }

  testWidgets('abre centrado no ponto do CEP, no zoom de rua', (tester) async {
    await abrir(tester);

    expect(find.byKey(const Key('fundo-do-seletor')), findsOneWidget);
    expect(find.text('Onde está o material?'), findsOneWidget);
    expect(find.text('Confirmar este local'), findsOneWidget);
    expect(alvos.first.latitude, -22.9056);
    expect(alvos.first.longitude, -47.0608);
    expect(alvos.first.zoom, zoomDoSeletorDeLocal);
  });

  testWidgets('o pino fica parado no centro da tela', (tester) async {
    await abrir(tester);

    final pino = find.byIcon(Icons.location_on_rounded);
    expect(pino, findsOneWidget);
    final tela = tester.getSize(find.byKey(const Key('fundo-do-seletor')));
    // A ponta do pino (a base do ícone de 48) é o centro da área do mapa.
    final centroDoIcone = tester.getCenter(pino);
    expect(centroDoIcone.dx, closeTo(tela.width / 2, 0.01));
    expect(centroDoIcone.dy + 24, closeTo(tela.height / 2, 0.01));
  });

  testWidgets('sem mexer no mapa, confirma o ponto de partida', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Confirmar este local'));
    await tester.pumpAndSettle();

    expect(terminou, isTrue);
    expect(resultado!.latitude, -22.9056);
    expect(resultado!.longitude, -47.0608);
    // O seletor fechou.
    expect(find.text('Confirmar este local'), findsNothing);
  });

  testWidgets('depois de mover o mapa, confirma o novo centro', (tester) async {
    await abrir(tester);
    mover(
      const CameraDoMapa(latitude: -22.9100, longitude: -47.0700, zoom: 18),
    );
    await tester.pump();
    mover(
      const CameraDoMapa(latitude: -22.9123, longitude: -47.0711, zoom: 18),
    );
    await tester.pump();

    await tester.tap(find.text('Confirmar este local'));
    await tester.pumpAndSettle();

    // Vale o último centro que o mapa informou.
    expect(resultado!.latitude, -22.9123);
    expect(resultado!.longitude, -47.0711);
  });

  testWidgets('fechar sem confirmar não devolve nada', (tester) async {
    await abrir(tester);
    mover(
      const CameraDoMapa(latitude: -22.9100, longitude: -47.0700, zoom: 18),
    );
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();

    expect(terminou, isTrue);
    expect(resultado, isNull);
  });
}
