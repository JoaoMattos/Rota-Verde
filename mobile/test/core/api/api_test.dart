import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/api/endpoints/compras_api.dart';
import 'package:rota_verde/core/api/endpoints/documentos_api.dart';
import 'package:rota_verde/core/api/endpoints/pagamentos_api.dart';
import 'package:rota_verde/core/api/models/user.dart';
import 'package:rota_verde/core/api/money_codec.dart';

void main() {
  ApiClient clientWith(
    FutureOr<http.Response> Function(http.Request) handler, {
    String? token,
    FutureOr<void> Function()? onUnauthorized,
    Duration timeout = const Duration(seconds: 30),
  }) {
    final client = ApiClient(
      client: MockClient(
        (request) async => request.url.path.endsWith('/documentos/provedor')
            ? http.Response('{}', 200)
            : await handler(request),
      ),
      baseUrl: 'https://example.test/api/',
      token: token,
      onUnauthorized: onUnauthorized,
      timeout: timeout,
    );

    addTearDown(client.close);
    return client;
  }

  test('preserva /api, injeta token atualizado e codifica query', () async {
    final client = clientWith((request) {
      expect(request.url.toString(), 'https://example.test/api/coletas?q=a+b');
      expect(request.headers['Authorization'], 'Bearer novo');
      return http.Response('{}', 200);
    }, token: 'antigo');
    client.token = 'novo';
    await client.get('/coletas', query: {'q': 'a b', 'omitido': null});
    await expectLater(client.get('https://outro.test'), throwsArgumentError);
  });

  test('mensagens NestJS em lista e string', () async {
    for (final message in [
      'Erro',
      ['Erro', 'Outro erro'],
    ]) {
      final client = clientWith(
        (_) => http.Response(jsonEncode({'message': message}), 400),
      );
      await expectLater(
        client.get('coletas'),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                message is List ? 'Erro, Outro erro' : 'Erro',
              )
              .having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
    }
  });

  test('401 com HTML limpa token e aguarda logout', () async {
    var loggedOut = false;
    final client = clientWith(
      (_) => http.Response('<html>401</html>', 401),
      token: 'expirado',
      onUnauthorized: () async {
        loggedOut = true;
      },
    );
    await expectLater(
      client.get('users/me'),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(client.token, isNull);
    expect(loggedOut, isTrue);
  });

  test('falha no callback não oculta UnauthorizedException', () async {
    final client = clientWith(
      (_) => http.Response('', 401),
      onUnauthorized: () => throw StateError('navegação'),
    );
    await expectLater(
      client.get('users/me'),
      throwsA(isA<UnauthorizedException>()),
    );
  });

  test('timeout da operação informa conexão e não repete escrita', () async {
    var requests = 0;
    final client = clientWith((_) {
      requests++;
      return Completer<http.Response>().future;
    }, timeout: const Duration(milliseconds: 1));
    await expectLater(
      client.post('coletas'),
      throwsA(
        isA<NetworkException>().having(
          (e) => e.message,
          'message',
          contains('conexão'),
        ),
      ),
    );
    expect(requests, 1);
  });

  test('erro de conexão vira NetworkException', () async {
    final client = clientWith((_) => throw http.ClientException('offline'));
    await expectLater(client.get('coletas'), throwsA(isA<NetworkException>()));
  });

  test('204 vazio e JSON malformado', () async {
    expect(
      await clientWith((_) => http.Response('', 204)).delete('coletas/1'),
      isNull,
    );
    await expectLater(
      clientWith((_) => http.Response('html', 200)).get('coletas'),
      throwsA(isA<ApiException>()),
    );
  });

  test('centavos exatos sem recalcular total e sem modificar peso', () {
    final result =
        MoneyCodec.decode({
              'precoFinal': '0.29',
              'valorTotal': 12.34,
              'materiais': [
                {'precoPorKg': '2.50', 'quantidadeRealKg': 1.5},
              ],
            })
            as Map;
    expect(result['precoFinal'], 29);
    expect(result['valorTotal'], 1234);
    expect(result['materiais'][0]['precoPorKg'], 250);
    expect(result['materiais'][0]['quantidadeRealKg'], 1.5);
    expect(
      () => MoneyCodec.encode({'valorProposto': 1.5}),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => MoneyCodec.decode({'valorTotal': '1.005'}),
      throwsA(isA<ApiException>()),
    );
  });

  test('papéis válidos e desconhecidos, inclusive JSON serializado', () {
    final json = <String, dynamic>{
      'id': 1,
      'empresaId': 2,
      'nomeCompleto': 'Nome',
      'email': 'nome@example.test',
      'roles': '["gerador","comprador"]',
    };
    final user = User.fromJson(json);
    expect(user.roles, [UserRole.gerador, UserRole.comprador]);
    expect(user.toJson()['empresaId'], 2);
    for (final roles in [
      null,
      [],
      ['empresa'],
      ['desconhecido'],
      'inválido',
    ]) {
      expect(
        () => User.fromJson({...json, 'roles': roles}),
        throwsA(isA<UnknownRoleException>()),
      );
    }
  });

  test(
    'contraproposta usa negociação pai e converte somente unidade',
    () async {
      final client = clientWith((request) {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/compras/4/proposta');
        expect(jsonDecode(request.body), {
          'valorProposto': 12.34,
          'negociacaoPaiId': 5,
        });
        return http.Response('{"valorProposto":"12.34"}', 201);
      });
      final result = await ComprasApi(
        client,
      ).contrapropor(4, negociacaoPaiId: 5, valorProposto: 1234);
      expect(result['valorProposto'], 1234);
    },
  );

  test('Pix envia apenas o meio, sem calcular cobrança', () async {
    final client = clientWith((request) {
      expect(request.url.path, '/api/pagamentos/7');
      expect(jsonDecode(request.body), {'meio': 'pix'});
      return http.Response('{}', 201);
    });
    await PagamentosApi(client).gerarPix(7);
  });

  test('download preserva bytes e Authorization', () async {
    final client = clientWith((request) {
      expect(request.url.path, '/api/documentos/item/9/pdf');
      expect(request.headers['Authorization'], 'Bearer token');
      return http.Response.bytes([37, 80, 68, 70, 255], 200);
    }, token: 'token');
    expect(await DocumentosApi(client).downloadDocumento(9), [
      37,
      80,
      68,
      70,
      255,
    ]);
  });
}
