import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';

/// O DEFEITO QUE ESTE ARQUIVO GUARDA
///
/// O despertar da API acontecia UMA vez por processo. No celular o processo
/// vive horas em segundo plano, e a Render suspende a instância gratuita 15
/// minutos depois da última requisição. Quem saía do app por 20 minutos e
/// voltava encontrava o servidor dormindo, sem o aviso de "acordando" e com o
/// limite curto de 30 s — o problema da #84, deslocado da primeira abertura
/// do dia para toda volta ao app.
///
/// O relógio é injetado: nenhum destes testes espera tempo real.
void main() {
  late DateTime agora;
  late int despertares;
  late ApiClient client;

  setUp(() {
    agora = DateTime(2026, 9, 24, 10);
    despertares = 0;
    client = ApiClient(
      baseUrl: 'https://example.test/api',
      now: () => agora,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/documentos/provedor')) {
          despertares++;
        }
        return http.Response('{}', 200);
      }),
    );
  });

  tearDown(() => client.close());

  test('acorda na primeira chamada', () async {
    await client.get('coletas');
    expect(despertares, 1);
  });

  test('não acorda de novo enquanto o servidor viu tráfego recente', () async {
    await client.get('coletas');
    agora = agora.add(const Duration(minutes: 10));
    await client.get('coletas');
    expect(despertares, 1);
  });

  test('acorda de novo depois de ficar ocioso além do limite', () async {
    await client.get('coletas');
    // A pessoa saiu do app e voltou 20 minutos depois: a Render dormiu.
    agora = agora.add(const Duration(minutes: 20));
    await client.get('coletas');
    expect(despertares, 2);
  });

  test('o relógio conta da ÚLTIMA resposta, não do despertar', () async {
    await client.get('coletas');
    // Uso contínuo, uma chamada a cada 10 minutos, por 40 minutos: o
    // servidor nunca fica 15 minutos parado, então nunca dorme.
    for (var i = 0; i < 4; i++) {
      agora = agora.add(const Duration(minutes: 10));
      await client.get('coletas');
    }
    expect(despertares, 1);
  });

  test(
    'resposta de erro de regra também conta como servidor acordado',
    () async {
      final comErro = ApiClient(
        baseUrl: 'https://example.test/api',
        now: () => agora,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/documentos/provedor')) {
            despertares++;
            return http.Response('{}', 200);
          }
          return http.Response('{"message":"recusado"}', 400);
        }),
      );
      addTearDown(comErro.close);

      await expectLater(comErro.get('coletas'), throwsA(anything));
      agora = agora.add(const Duration(minutes: 10));
      await expectLater(comErro.get('coletas'), throwsA(anything));
      expect(despertares, 1);
    },
  );
}
