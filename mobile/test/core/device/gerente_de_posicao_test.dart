import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/endpoints/posicao_api.dart';
import 'package:rota_verde/core/device/gerente_de_posicao.dart';

import '../../support/dispositivos.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late LocalizacaoDeMentira gps;
  late DateTime agora;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('PUT posicao/11', {'gravada': true})
      ..json('PUT posicao/12', {'gravada': true})
      ..json('DELETE posicao/11', {'ok': true})
      ..json('DELETE posicao/12', {'ok': true});
    gps = LocalizacaoDeMentira();
    agora = DateTime.utc(2026, 10, 26, 13);
  });

  GerenteDePosicao criar({Duration tique = const Duration(days: 1)}) {
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    final g = GerenteDePosicao(
      localizacao: gps,
      api: PosicaoApi(cliente),
      tique: tique,
      agora: () => agora,
    );
    addTearDown(g.dispose);
    return g;
  }

  Iterable<Chamada> envios(int coletaId) =>
      servidor.de('PUT posicao/$coletaId');

  group('ligar', () {
    test('sem leitura do GPS, fica "ligando" e não manda nada', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');

      expect(g.compartilha(11), isTrue);
      expect(g.situacaoDe(11), SituacaoDoEnvio.ligando);
      expect(gps.escutando, isTrue);
      expect(servidor.chamadas, isEmpty);
    });

    test(
      'a primeira leitura é enviada com o consentimento e a hora do GPS',
      () async {
        final g = criar();
        await g.iniciar(11, consentimento: '2026-10-26');
        final lida = agora.subtract(const Duration(seconds: 2));
        gps.emitir(-22.9056, -47.0608, lida, precisaoM: 12.5);
        await pumpEventQueue();

        final corpo = envios(11).single.corpo! as Map<String, dynamic>;
        expect(corpo, {
          'latitude': -22.9056,
          'longitude': -47.0608,
          'precisaoM': 12.5,
          'consentimento': '2026-10-26',
          'registradaEm': lida.toIso8601String(),
        });
        // Só depois da resposta do servidor é que está "enviando".
        expect(g.situacaoDe(11), SituacaoDoEnvio.enviando);
        expect(g.de(11)!.confirmado, isTrue);
      },
    );

    test('"enviando" só depois que o servidor responde', () async {
      final espera = Completer<http.Response>();
      servidor.rota('PUT posicao/11', (_) => espera.future);
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();

      expect(envios(11), hasLength(1));
      expect(g.situacaoDe(11), SituacaoDoEnvio.ligando);

      espera.complete(jsonResposta({'gravada': true}));
      await pumpEventQueue();
      expect(g.situacaoDe(11), SituacaoDoEnvio.enviando);
    });

    test('leitura com mais de 5 minutos não é enviada', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(
        -22.9,
        -47.0,
        agora.subtract(const Duration(minutes: 5, seconds: 1)),
      );
      await pumpEventQueue();

      expect(envios(11), isEmpty);
      expect(g.situacaoDe(11), SituacaoDoEnvio.ligando);
    });

    test(
      'duas leituras seguidas viram um envio só a cada 15 segundos',
      () async {
        final g = criar();
        await g.iniciar(11, consentimento: '2026-10-26');
        gps.emitir(-22.9, -47.0, agora);
        await pumpEventQueue();
        agora = agora.add(const Duration(seconds: 10));
        gps.emitir(-22.91, -47.0, agora);
        await pumpEventQueue();
        expect(envios(11), hasLength(1));

        agora = agora.add(const Duration(seconds: 5));
        gps.emitir(-22.92, -47.0, agora);
        await pumpEventQueue();
        expect(envios(11), hasLength(2));
        expect((envios(11).last.corpo! as Map)['latitude'], -22.92);
      },
    );

    test('religar uma viagem já ligada não faz nada', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      await g.iniciar(11, consentimento: '2026-10-26');
      expect(gps.escutas, 1);
      expect(g.quantas, 1);
    });
  });

  group('várias viagens', () {
    test('compartilham uma leitura só do GPS', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      await g.iniciar(12, consentimento: '2026-10-26');
      expect(gps.escutas, 1);

      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();
      expect(envios(11), hasLength(1));
      expect(envios(12), hasLength(1));

      // Parar uma não desliga o GPS da outra.
      await g.parar(11);
      expect(gps.cancelamentos, 0);
      expect(g.compartilha(12), isTrue);

      await g.parar(12);
      expect(gps.cancelamentos, 1);
      expect(gps.escutando, isFalse);
    });

    test('a segunda viagem já sai com a última leitura recente', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();
      expect(envios(12), isEmpty);

      await g.iniciar(12, consentimento: '2026-10-26');
      expect(envios(12), hasLength(1));
      expect(g.situacaoDe(12), SituacaoDoEnvio.enviando);
    });
  });

  group('falhas', () {
    test(
      'três seguidas avisam; um envio que dá certo desfaz o aviso',
      () async {
        servidor.rota(
          'PUT posicao/11',
          (_) => throw http.ClientException('sem rede'),
        );
        final g = criar();
        await g.iniciar(11, consentimento: '2026-10-26');
        for (var i = 0; i < 3; i++) {
          gps.emitir(-22.9, -47.0, agora);
          await pumpEventQueue();
          if (i < 2) expect(g.situacaoDe(11), SituacaoDoEnvio.ligando);
          agora = agora.add(const Duration(seconds: 15));
        }
        expect(g.situacaoDe(11), SituacaoDoEnvio.comFalha);
        // A viagem continua ligada: o envio tenta de novo sozinho.
        expect(g.compartilha(11), isTrue);

        servidor.json('PUT posicao/11', {'gravada': true});
        gps.emitir(-22.9, -47.0, agora);
        await pumpEventQueue();
        expect(g.situacaoDe(11), SituacaoDoEnvio.enviando);
        expect(g.de(11)!.falhas, 0);
      },
    );

    test('erro do servidor (500) conta como falha, sem parar', () async {
      servidor.erro('PUT posicao/11', 'caiu', status: 500);
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();

      expect(g.compartilha(11), isTrue);
      expect(g.de(11)!.falhas, 1);
    });

    test('sem envio há 90 segundos, a situação é "atrasado"', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();
      expect(g.situacaoDe(11), SituacaoDoEnvio.enviando);

      agora = agora.add(const Duration(seconds: 91));
      expect(g.situacaoDe(11), SituacaoDoEnvio.atrasado);
    });
  });

  group('o servidor manda parar', () {
    for (final (status, trecho) in [
      (409, 'não está mais em trânsito'),
      (403, 'não aceita mais o envio'),
      (404, 'não reconhece este compartilhamento'),
    ]) {
      test('$status para a viagem e diz por quê', () async {
        servidor.erro('PUT posicao/11', 'não', status: status);
        final g = criar();
        await g.iniciar(11, consentimento: '2026-10-26');
        gps.emitir(-22.9, -47.0, agora);
        await pumpEventQueue();

        expect(g.compartilha(11), isFalse);
        expect(g.situacaoDe(11), isNull);
        expect(g.avisoDe(11), contains(trecho));
        // Sem viagem ligada, o GPS é solto.
        expect(gps.cancelamentos, 1);
        // Não adianta repetir o envio.
        gps.emitir(-22.9, -47.0, agora.add(const Duration(minutes: 1)));
        await pumpEventQueue();
        expect(envios(11), hasLength(1));
      });
    }

    test('o aviso some quando a pessoa liga de novo', () async {
      servidor.erro('PUT posicao/11', 'não', status: 409);
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();
      expect(g.avisoDe(11), isNotNull);

      await g.iniciar(11, consentimento: '2026-10-26');
      expect(g.avisoDe(11), isNull);
      expect(g.compartilha(11), isTrue);
    });

    test('sessão acabada (401) desliga todas as viagens', () async {
      servidor.erro('PUT posicao/11', 'expirou', status: 401);
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      await g.iniciar(12, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();

      expect(g.quantas, 0);
      expect(g.avisoDe(11), contains('sessão terminou'));
      expect(g.avisoDe(12), contains('sessão terminou'));
      expect(gps.escutando, isFalse);
    });

    test(
      'o GPS que falha (permissão retirada) para e apaga a posição',
      () async {
        final g = criar();
        await g.iniciar(11, consentimento: '2026-10-26');
        gps.emitir(-22.9, -47.0, agora);
        await pumpEventQueue();

        gps.falhar(StateError('permissão retirada'));
        await pumpEventQueue();

        expect(g.compartilha(11), isFalse);
        expect(g.avisoDe(11), contains('GPS deixou de responder'));
        expect(servidor.de('DELETE posicao/11'), hasLength(1));
      },
    );
  });

  group('parar', () {
    test('apaga a posição no servidor e solta o GPS', () async {
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();

      expect(await g.parar(11), isTrue);
      expect(servidor.de('DELETE posicao/11'), hasLength(1));
      expect(g.compartilha(11), isFalse);
      expect(gps.escutando, isFalse);
      // Parar a pedido não é "parou sozinho": não há aviso.
      expect(g.avisoDe(11), isNull);
    });

    test(
      'se o servidor não apaga, para do mesmo jeito e diz que falhou',
      () async {
        servidor.erro('DELETE posicao/11', 'caiu', status: 500);
        final g = criar();
        await g.iniciar(11, consentimento: '2026-10-26');

        expect(await g.parar(11), isFalse);
        expect(g.compartilha(11), isFalse);
        expect(gps.escutando, isFalse);
      },
    );

    test('espera o envio que está a caminho antes de apagar', () async {
      final espera = Completer<http.Response>();
      servidor.rota('PUT posicao/11', (_) => espera.future);
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      gps.emitir(-22.9, -47.0, agora);
      await pumpEventQueue();
      expect(envios(11), hasLength(1));

      final parou = g.parar(11);
      await pumpEventQueue();
      // O apagamento não passa na frente do envio: senão o envio recriaria a
      // posição depois.
      expect(servidor.de('DELETE posicao/11'), isEmpty);

      espera.complete(jsonResposta({'gravada': true}));
      await parou;
      expect(
        servidor.chamadas.map((c) => '${c.metodo} ${c.caminho}').toList(),
        containsAllInOrder(['PUT posicao/11', 'DELETE posicao/11']),
      );
    });

    test('pararTudo desliga cada viagem e nunca lança', () async {
      servidor.erro('DELETE posicao/12', 'caiu', status: 500);
      final g = criar();
      await g.iniciar(11, consentimento: '2026-10-26');
      await g.iniciar(12, consentimento: '2026-10-26');

      await g.pararTudo();

      expect(g.quantas, 0);
      expect(servidor.de('DELETE posicao/11'), hasLength(1));
      expect(servidor.de('DELETE posicao/12'), hasLength(1));
      expect(gps.escutando, isFalse);
    });

    test('pararTudo sem nada ligado não chama o servidor', () async {
      final g = criar();
      await g.pararTudo();
      expect(servidor.chamadas, isEmpty);
    });
  });

  testWidgets('a última leitura recente é reenviada a cada intervalo', (
    tester,
  ) async {
    final g = criar(tique: const Duration(seconds: 5));
    final lida = DateTime.now();
    await g.iniciar(11, consentimento: '2026-10-26');
    // O relógio do gerente é o do teste; a leitura é "de agora".
    agora = lida;
    gps.emitir(-22.9, -47.0, lida);
    await tester.pump();
    expect(envios(11), hasLength(1));

    // Um aparelho parado não gera leitura nova: a carga continua onde estava.
    agora = lida.add(const Duration(seconds: 14));
    await tester.pump(const Duration(seconds: 10));
    expect(envios(11), hasLength(1));

    agora = lida.add(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 5));
    expect(envios(11), hasLength(2));
    expect(
      (envios(11).last.corpo! as Map)['registradaEm'],
      lida.toUtc().toIso8601String(),
    );

    await g.pararTudo();
  });
}
