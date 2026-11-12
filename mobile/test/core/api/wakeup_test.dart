import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/widgets/server_wakeup_banner.dart';

void main() {
  test(
    'HTML do proxy não libera a operação antes de receber JSON da API',
    () async {
      var probes = 0;
      var writes = 0;
      final client = ApiClient(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/documentos/provedor')) {
            expect(request.headers['Accept'], 'application/json');
            probes++;
            return http.Response(
              probes == 1 ? '<html>Acordando</html>' : '{}',
              200,
            );
          }
          expect(probes, 2);
          writes++;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(client.close);
      await client.post('coletas');
      expect(writes, 1);
    },
  );

  testWidgets(
    'primeira conexão mostra progresso, é compartilhada e não envia token',
    (tester) async {
      final ready = Completer<http.Response>();
      var probes = 0;
      var operations = 0;
      final client = ApiClient(
        token: 'segredo',
        baseUrl: 'https://example.test/api',
        timeout: const Duration(seconds: 1),
        wakeupTimeout: const Duration(seconds: 5),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/documentos/provedor')) {
            probes++;
            expectSync(request.headers['Authorization'], isNull);
            expectSync(request.followRedirects, isFalse);
            return ready.future;
          }
          operations++;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ServerWakeupBanner(
            client: client,
            child: const Scaffold(body: Text('Conteúdo')),
          ),
        ),
      );
      final first = client.get('coletas');
      final second = client.post('auth/login', body: {'email': 'a@b.test'});
      await tester.pump(const Duration(seconds: 2));
      expect(probes, 1);
      expect(operations, 0);
      expect(find.textContaining('Acordando o servidor.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      ready.complete(http.Response('{}', 200));
      await tester.pump();
      await Future.wait([first, second]);
      await tester.pump();
      expect(client.wakingUp.value, isFalse);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await client.get('coletas');
      expect(probes, 1);
      expect(operations, 3);
    },
  );

  testWidgets('duas tentativas no limite abortam o GET sem enviar escrita', (
    tester,
  ) async {
    var calls = 0;
    var aborts = 0;
    final client = ApiClient(
      wakeupTimeout: const Duration(seconds: 2),
      client: MockClient.streaming((request, _) async {
        calls++;
        expectSync(request.method, 'GET');
        expectSync(request.url.path.endsWith('/documentos/provedor'), isTrue);
        final abortable = request as http.AbortableRequest;
        unawaited(
          abortable.abortTrigger!.then((_) {
            aborts++;
          }),
        );
        return Completer<http.StreamedResponse>().future;
      }),
    );
    addTearDown(client.close);
    final result = expectLater(
      client.post('coletas'),
      throwsA(
        isA<NetworkException>().having(
          (e) => e.message,
          'message',
          contains('duas tentativas de 2 segundos'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await result;
    expect(calls, 2);
    expect(aborts, 2);
    expect(client.wakingUp.value, isFalse);
  });

  testWidgets(
    'retry do GET desperta; POST seguinte usa limite curto e não repete',
    (tester) async {
      var probes = 0;
      var writes = 0;
      final client = ApiClient(
        wakeupTimeout: const Duration(seconds: 5),
        timeout: const Duration(seconds: 1),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/documentos/provedor')) {
            probes++;
            if (probes == 1) return Completer<http.Response>().future;
            return http.Response('{}', 200);
          }
          writes++;
          return Completer<http.Response>().future;
        }),
      );
      addTearDown(client.close);
      final result = expectLater(
        client.post('coletas'),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.message,
            'message',
            contains('1 segundos'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(probes, 2);
      expect(writes, 1);
      await tester.pump(const Duration(seconds: 1));
      await result;
      expect(writes, 1);
    },
  );

  test(
    'regra de negócio preserva mensagem/status e não vira erro de rede',
    () async {
      var calls = 0;
      final client = ApiClient(
        client: MockClient((request) async {
          calls++;
          return request.url.path.endsWith('/documentos/provedor')
              ? http.Response('{}', 200)
              : http.Response(
                  '{"message":"Operação não permitida"}',
                  403,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
        }),
      );
      addTearDown(client.close);
      await expectLater(
        client.post('coletas'),
        throwsA(
          isA<ApiException>()
              .having((e) => e is NetworkException, 'network', isFalse)
              .having((e) => e.statusCode, 'status', 403)
              .having((e) => e.message, 'message', 'Operação não permitida'),
        ),
      );
      expect(calls, 2);
    },
  );
}
