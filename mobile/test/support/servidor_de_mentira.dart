import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rota_verde/core/api/api_client.dart';

/// Uma resposta JSON em UTF-8, para a rota que precisa decidir na hora o que
/// responder (`ServidorDeMentira.rota`).
http.Response jsonResposta(Object? corpo, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(corpo)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

/// Uma chamada que o aplicativo fez ao servidor de mentira.
class Chamada {
  const Chamada(
    this.metodo,
    this.caminho,
    this.corpo, [
    this.consulta = const {},
  ]);

  final String metodo;

  /// Caminho sem o `/api` (`compras/7/agendar`).
  final String caminho;
  final Object? corpo;

  /// Os parâmetros da URL (`?gerador_id=2`).
  final Map<String, String> consulta;

  @override
  String toString() => '$metodo $caminho${corpo == null ? '' : ' $corpo'}';
}

/// Servidor de mentira com rotas registradas por "MÉTODO caminho".
///
/// Registra tudo o que o aplicativo pediu, para o teste conferir o **fio**
/// (rota, método e corpo exatos), e não só o que aparece na tela. Rota não
/// registrada responde 404, para o teste acusar chamada inesperada.
class ServidorDeMentira {
  ServidorDeMentira();

  final List<Chamada> chamadas = [];
  final Map<String, FutureOr<http.Response> Function(http.Request)> _rotas = {};

  void rota(
    String metodoECaminho,
    FutureOr<http.Response> Function(http.Request) resposta,
  ) => _rotas[metodoECaminho] = resposta;

  /// Responde [corpo] (JSON) com [status] sempre que a rota for chamada.
  ///
  /// O corpo sai em UTF-8, como o servidor de verdade: `http.Response` com
  /// texto usaria latin1 e estragaria os acentos das mensagens de erro.
  void json(String metodoECaminho, Object? corpo, {int status = 200}) => rota(
    metodoECaminho,
    (_) => http.Response.bytes(
      utf8.encode(jsonEncode(corpo)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    ),
  );

  /// Erro do servidor no formato do NestJS (`{ message }`).
  void erro(String metodoECaminho, String mensagem, {int status = 400}) => json(
    metodoECaminho,
    {'statusCode': status, 'message': mensagem},
    status: status,
  );

  /// Chamadas ao caminho dado (`POST compras/7/agendar`).
  Iterable<Chamada> de(String metodoECaminho) =>
      chamadas.where((c) => '${c.metodo} ${c.caminho}' == metodoECaminho);

  /// Responde a uma chamada como o servidor responderia (e a registra). Serve
  /// também de `handler` do `AppHarness`, para um aplicativo inteiro falar com
  /// este servidor.
  Future<http.Response> atender(http.Request request) async {
    final caminho = request.url.path.replaceFirst('/api/', '');
    // `documentos/provedor` é também o ping que acorda o servidor: sem rota
    // registrada ele só responde `{}`; com ela, vale a do teste (e fica
    // registrado, o ping inclusive).
    if (caminho == 'documentos/provedor' &&
        !_rotas.containsKey('GET documentos/provedor')) {
      return http.Response('{}', 200);
    }
    Object? corpo;
    if (request.body.isNotEmpty) corpo = jsonDecode(request.body);
    chamadas.add(
      Chamada(request.method, caminho, corpo, request.url.queryParameters),
    );
    final rota = _rotas['${request.method} $caminho'];
    if (rota == null) {
      return http.Response(
        jsonEncode({
          'message': 'Rota não registrada: ${request.method} $caminho',
        }),
        404,
      );
    }
    return rota(request);
  }

  ApiClient cliente({String? token = 'token'}) {
    final c = ApiClient(
      baseUrl: 'https://example.test/api',
      client: MockClient(atender),
    );
    c.token = token;
    return c;
  }
}
