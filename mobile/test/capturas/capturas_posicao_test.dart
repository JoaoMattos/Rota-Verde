import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/localizacao.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/transporte/presentation/rota_screen.dart';

import '../support/capturas.dart';
import '../support/compras_de_mentira.dart';
import '../support/dispositivos.dart';
import '../support/fontes.dart';
import '../support/servidor_de_mentira.dart';
import '../support/transporte_de_mentira.dart';

/// Capturas da posição da carga em trânsito: o consentimento, a seção da viagem
/// (desligada, ligando, compartilhando, sem permissão) e o cartão do comprador
/// (telas 7.9 e 5.8). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> desligar(WidgetTester tester) async {
    await AppScope.of(
      tester.element(find.byType(RotaScreen)),
    ).gerenteDePosicao.pararTudo();
    await tester.pumpAndSettle();
  }

  group('a transportadora', () {
    late ServidorDeMentira servidor;
    late LocalizacaoDeMentira gps;

    setUp(() {
      servidor = ServidorDeMentira()
        ..json('GET coletas/13', coletaDaViagem(13, status: 'em_transito'))
        ..json('PUT posicao/13', {'gravada': true})
        ..json('DELETE posicao/13', {'ok': true});
      gps = LocalizacaoDeMentira();
    });

    Future<void> abrirViagem(WidgetTester tester) async {
      await abrirRota(
        tester,
        servidor,
        propostas: [
          propostaDeFrete(
            3,
            coletaId: 13,
            minha: true,
            status: 'aceita',
            transportadoraId: 30,
            coletaStatus: 'em_transito',
            titulo: 'Big bag de PP',
            respondidaEm: '2026-10-25T11:00:00.000Z',
          ),
        ],
        localizacao: gps,
      );
      await tocar(tester, find.text('Big bag de PP'));
      await tester.ensureVisible(find.text('Posição para o comprador'));
      await tester.pumpAndSettle();
    }

    for (final modo in [false, true]) {
      final sufixo = modo ? 'escuro' : 'claro';

      testWidgets('7.9 posição desligada ($sufixo)', (tester) async {
        escuro(tester, modo);
        await abrirViagem(tester);
        await foto(tester, 'posicao_7_9_desligada_$sufixo');
      }, skip: pular != null);

      testWidgets('7.9 consentimento ($sufixo)', (tester) async {
        escuro(tester, modo);
        await abrirViagem(tester);
        await tocar(tester, botao('Compartilhar posição'));
        await foto(tester, 'posicao_7_9_consentimento_$sufixo');
      }, skip: pular != null);

      testWidgets('7.9 compartilhando ($sufixo)', (tester) async {
        escuro(tester, modo);
        await abrirViagem(tester);
        await tocar(tester, botao('Compartilhar posição'));
        await tocar(tester, botao('Aceitar e compartilhar'));
        await foto(tester, 'posicao_7_9_ligando_$sufixo');
        gps.emitir(-22.9056, -47.0608, DateTime.now());
        await tester.pumpAndSettle();
        await foto(tester, 'posicao_7_9_compartilhando_$sufixo');
        await desligar(tester);
      }, skip: pular != null);
    }

    testWidgets('7.9 permissão recusada para sempre', (tester) async {
      gps.permissao = EstadoDaPermissao.negadaParaSempre;
      await abrirViagem(tester);
      await tocar(tester, botao('Compartilhar posição'));
      await tocar(tester, botao('Aceitar e compartilhar'));
      await foto(tester, 'posicao_7_9_sem_permissao_claro');
    }, skip: pular != null);

    testWidgets('7.9 o servidor parou o compartilhamento', (tester) async {
      servidor.erro('PUT posicao/13', 'fora', status: 409);
      await abrirViagem(tester);
      await tocar(tester, botao('Compartilhar posição'));
      await tocar(tester, botao('Aceitar e compartilhar'));
      gps.emitir(-22.9, -47.0, DateTime.now());
      await tester.pumpAndSettle();
      await foto(tester, 'posicao_7_9_parou_claro');
    }, skip: pular != null);
  });

  group('o comprador', () {
    late ServidorDeMentira servidor;

    setUp(() {
      servidor = ServidorDeMentira();
    });

    const campinas = User(
      id: 1,
      nomeCompleto: 'Ana Souza',
      email: 'ana@example.test',
      roles: [UserRole.comprador],
      latitude: -22.9056,
      longitude: -47.0608,
    );

    Future<void> abrirCompra(WidgetTester tester) async {
      await abrirMinhasCompras(tester, servidor, [
        coleta(
          1,
          status: 'em_transito',
          titulo: 'Big bag de PP',
          logistica: 'terceirizada',
        ),
      ], usuario: campinas);
      await tester.tap(find.text('Big bag de PP'));
      await tester.pumpAndSettle();
    }

    Map<String, dynamic> posicao({bool desatualizada = false}) => {
      'compartilhando': true,
      'latitude': -22.7312,
      'longitude': -47.3305,
      'precisaoM': 12,
      'atualizadoEm': DateTime.now()
          .subtract(Duration(minutes: desatualizada ? 14 : 0, seconds: 40))
          .toUtc()
          .toIso8601String(),
      'desatualizada': desatualizada,
    };

    for (final modo in [false, true]) {
      final sufixo = modo ? 'escuro' : 'claro';

      testWidgets('5.8 posição ao vivo ($sufixo)', (tester) async {
        escuro(tester, modo);
        servidor.json('GET posicao/1', posicao());
        await abrirCompra(tester);
        await foto(tester, 'posicao_5_8_ao_vivo_$sufixo');
      }, skip: pular != null);
    }

    testWidgets('5.8 posição desatualizada', (tester) async {
      servidor.json('GET posicao/1', posicao(desatualizada: true));
      await abrirCompra(tester);
      await foto(tester, 'posicao_5_8_desatualizada_claro');
    }, skip: pular != null);

    testWidgets('5.8 ainda não compartilhou', (tester) async {
      servidor.json('GET posicao/1', {'compartilhando': false});
      await abrirCompra(tester);
      await foto(tester, 'posicao_5_8_nao_compartilhou_claro');
    }, skip: pular != null);
  });
}
