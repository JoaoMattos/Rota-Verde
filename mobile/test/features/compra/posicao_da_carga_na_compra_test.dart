import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/geo/distancia.dart';
import 'package:rota_verde/core/ui/buttons.dart';

import '../../support/compras_de_mentira.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  // O endereço do cadastro do comprador: Campinas.
  const campinas = User(
    id: 1,
    nomeCompleto: 'Ana Souza',
    email: 'ana@example.test',
    roles: [UserRole.comprador],
    latitude: -22.9056,
    longitude: -47.0608,
  );

  Map<String, dynamic> posicao({
    double latitude = -22.7,
    double longitude = -47.3,
    double? precisaoM = 15,
    int haSegundos = 100,
    bool desatualizada = false,
  }) => {
    'compartilhando': true,
    'latitude': latitude,
    'longitude': longitude,
    'precisaoM': precisaoM,
    'registradaEm': DateTime.now()
        .subtract(Duration(seconds: haSegundos))
        .toUtc()
        .toIso8601String(),
    'atualizadoEm': DateTime.now()
        .subtract(Duration(seconds: haSegundos))
        .toUtc()
        .toIso8601String(),
    'desatualizada': desatualizada,
  };

  Future<void> abrirCompra(
    WidgetTester tester, {
    String status = 'em_transito',
    String logistica = 'terceirizada',
    User usuario = usuarioComprador,
  }) async {
    await abrirMinhasCompras(tester, servidor, [
      coleta(1, status: status, titulo: 'Lote um', logistica: logistica),
    ], usuario: usuario);
    await tester.tap(find.text('Lote um'));
    await tester.pumpAndSettle();
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
  }

  group('onde está a carga', () {
    testWidgets('mostra a posição ao vivo, a distância e as coordenadas', (
      tester,
    ) async {
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester, usuario: campinas);

      expect(find.text('Onde está a carga'), findsOneWidget);
      expect(find.text('Posição ao vivo'), findsOneWidget);
      expect(find.text('Atualizada há 1 min.'), findsOneWidget);

      final km = kmEntre(-22.7, -47.3, -22.9056, -47.0608).round();
      expect(find.text('Do endereço do seu cadastro'), findsOneWidget);
      expect(find.text('≈ $km km em linha reta'), findsOneWidget);
      expect(find.text('-22.70000, -47.30000'), findsOneWidget);
      expect(find.text('± 15 m'), findsOneWidget);

      await fechar(tester);
    });

    testWidgets('sem coordenadas no cadastro, não inventa a distância', (
      tester,
    ) async {
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester);

      expect(find.text('Posição ao vivo'), findsOneWidget);
      expect(find.text('Do endereço do seu cadastro'), findsNothing);

      await fechar(tester);
    });

    testWidgets('tocar nas coordenadas as copia', (tester) async {
      String? copiado;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiado = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester);

      await tester.ensureVisible(find.text('Coordenadas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coordenadas'));
      await tester.pumpAndSettle();

      expect(copiado, '-22.70000, -47.30000');
      expect(find.text('Coordenadas copiadas'), findsOneWidget);

      await fechar(tester);
    });

    testWidgets('posição velha vem avisada, não como se fosse de agora', (
      tester,
    ) async {
      servidor.json('GET posicao/1', posicao(desatualizada: true));
      await abrirCompra(tester);

      expect(find.text('Posição desatualizada'), findsOneWidget);
      expect(find.text('Posição ao vivo'), findsNothing);
      expect(find.textContaining('mais de 10 minutos'), findsOneWidget);

      await fechar(tester);
    });

    testWidgets('a transportadora ainda não compartilhou', (tester) async {
      servidor.json('GET posicao/1', {'compartilhando': false});
      await abrirCompra(tester);

      expect(find.text('Posição não compartilhada'), findsOneWidget);
      expect(find.text('Coordenadas'), findsNothing);

      await fechar(tester);
    });

    testWidgets('servidor sem o recurso: diz que está indisponível', (
      tester,
    ) async {
      // Rota não registrada: o servidor de mentira responde 404.
      await abrirCompra(tester);

      expect(find.text('Posição indisponível'), findsOneWidget);
      expect(
        find.text('A posição da carga não está disponível no servidor.'),
        findsOneWidget,
      );

      servidor.json('GET posicao/1', posicao());
      await tester.tap(find.widgetWithText(JButton, 'Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Posição ao vivo'), findsOneWidget);

      await fechar(tester);
    });

    testWidgets('consulta de tempos em tempos e para ao fechar a folha', (
      tester,
    ) async {
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester);
      expect(servidor.de('GET posicao/1'), hasLength(1));

      await tester.pump(const Duration(seconds: 15));
      expect(servidor.de('GET posicao/1'), hasLength(2));

      await fechar(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(servidor.de('GET posicao/1'), hasLength(2));
    });

    testWidgets('se a atualização falha, fica a última posição, avisada', (
      tester,
    ) async {
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester);
      expect(find.text('Posição ao vivo'), findsOneWidget);

      servidor.erro('GET posicao/1', 'caiu', status: 500);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();

      expect(find.text('Posição ao vivo'), findsOneWidget);
      expect(
        find.textContaining('Não foi possível atualizar agora'),
        findsOneWidget,
      );

      await fechar(tester);
    });

    testWidgets('quando o vendedor entrega, não há posição para ver', (
      tester,
    ) async {
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester, logistica: 'entrega_gerador');

      expect(find.text('Onde está a carga'), findsNothing);
      expect(servidor.de('GET posicao/1'), isEmpty);

      await fechar(tester);
    });

    testWidgets('antes de a carga sair, também não', (tester) async {
      servidor.json('GET posicao/1', posicao());
      await abrirCompra(tester, status: 'agendada');

      expect(find.text('Onde está a carga'), findsNothing);
      expect(servidor.de('GET posicao/1'), isEmpty);

      await fechar(tester);
    });
  });
}
