import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/endpoints/posicao_api.dart';
import 'package:rota_verde/features/transporte/data/posicao_da_carga.dart';

import '../../support/servidor_de_mentira.dart';

void main() {
  late ServidorDeMentira servidor;
  late PosicaoApi api;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('PUT posicao/7', {'gravada': true})
      ..json('GET posicao/7', {'compartilhando': false})
      ..json('DELETE posicao/7', {'ok': true});
    final cliente = servidor.cliente();
    addTearDown(cliente.close);
    api = PosicaoApi(cliente);
  });

  group('PosicaoApi', () {
    test('enviar manda só o necessário, com o consentimento', () async {
      await api.enviar(
        7,
        latitude: -22.9,
        longitude: -47.06,
        consentimento: '2026-10-26',
      );
      expect(servidor.de('PUT posicao/7').single.corpo, {
        'latitude': -22.9,
        'longitude': -47.06,
        'consentimento': '2026-10-26',
      });
    });

    test('enviar leva a precisão e a hora da leitura em UTC', () async {
      await api.enviar(
        7,
        latitude: -22.9,
        longitude: -47.06,
        consentimento: '2026-10-26',
        precisaoM: 9.5,
        registradaEm: DateTime.utc(2026, 10, 26, 13, 0, 5),
      );
      expect(servidor.de('PUT posicao/7').single.corpo, {
        'latitude': -22.9,
        'longitude': -47.06,
        'consentimento': '2026-10-26',
        'precisaoM': 9.5,
        'registradaEm': '2026-10-26T13:00:05.000Z',
      });
    });

    test('consultar e parar usam o caminho da coleta', () async {
      await api.consultar(7);
      await api.parar(7);
      expect(servidor.de('GET posicao/7'), hasLength(1));
      expect(servidor.de('DELETE posicao/7'), hasLength(1));
    });
  });

  group('PosicaoDaCarga.tentar', () {
    test('sem compartilhamento, não há ponto', () {
      final p = PosicaoDaCarga.tentar({'compartilhando': false})!;
      expect(p.compartilhando, isFalse);
      expect(p.temPonto, isFalse);
    });

    test('lê o ponto, a precisão, a hora e o aviso de desatualizada', () {
      final p = PosicaoDaCarga.tentar({
        'compartilhando': true,
        'latitude': -22.7,
        'longitude': -47.3,
        'precisaoM': 15,
        'atualizadoEm': '2026-10-26T13:00:00.000Z',
        'desatualizada': true,
      })!;
      expect(p.compartilhando, isTrue);
      expect(p.temPonto, isTrue);
      expect(p.latitude, -22.7);
      expect(p.precisaoM, 15);
      expect(p.atualizadoEm!.toUtc(), DateTime.utc(2026, 10, 26, 13));
      expect(p.desatualizada, isTrue);
    });

    test('resposta que não é um objeto não vira posição', () {
      expect(PosicaoDaCarga.tentar(null), isNull);
      expect(PosicaoDaCarga.tentar('oi'), isNull);
    });

    test('a distância só existe com os dois pontos', () {
      final p = PosicaoDaCarga.tentar({
        'compartilhando': true,
        'latitude': -22.7,
        'longitude': -47.3,
      })!;
      expect(p.distanciaKm(null, -47.0), isNull);
      expect(p.distanciaKm(-22.9056, -47.0608), closeTo(30, 5));
      expect(
        const PosicaoDaCarga(compartilhando: false).distanciaKm(-22, -47),
        isNull,
      );
    });
  });
}
