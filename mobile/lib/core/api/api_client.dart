import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/env.dart';
import 'api_exceptions.dart';
import 'money_codec.dart';

class ApiClient {
  ApiClient({
    http.Client? client,
    String? baseUrl,
    this.token,
    this.onUnauthorized,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client(),
       _baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceFirst(
         RegExp(r'/+$'),
         '',
       );

  final http.Client _client;
  final String _baseUrl;
  final Duration timeout;
  String? token;
  final FutureOr<void> Function()? onUnauthorized;
  Future<void>? _unauthorizedInFlight;

  Future<dynamic> get(String path, {Map<String, Object?>? query}) =>
      request('GET', path, query: query);
  Future<dynamic> post(String path, {Object? body}) =>
      request('POST', path, body: body);
  Future<dynamic> patch(String path, {Object? body}) =>
      request('PATCH', path, body: body);
  Future<dynamic> delete(String path) => request('DELETE', path);

  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
  }) async {
    final response = await _send(method, path, body: body, query: query);
    if (response.bodyBytes.isEmpty) return null;
    try {
      return MoneyCodec.decode(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      throw ApiException(
        'Resposta inválida recebida da API.',
        statusCode: response.statusCode,
      );
    }
  }

  Future<Uint8List> download(String path) async =>
      (await _send('GET', path)).bodyBytes;

  Future<http.Response> _send(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
  }) async {
    // Apenas caminhos relativos: o token nunca é enviado a outro domínio.
    final relative = Uri.parse(path);
    if (relative.hasScheme ||
        relative.hasAuthority ||
        relative.pathSegments.contains('..')) {
      throw ArgumentError.value(
        path,
        'path',
        'Use um caminho relativo da API.',
      );
    }
    var uri = Uri.parse('$_baseUrl/${path.replaceFirst(RegExp(r'^/+'), '')}');
    if (query != null) {
      uri = uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          for (final entry in query.entries)
            if (entry.value != null) entry.key: entry.value.toString(),
        },
      );
    }
    final request = http.Request(method, uri)..followRedirects = false;
    request.headers['Accept'] = 'application/json';
    final currentToken = token;
    if (currentToken != null && currentToken.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $currentToken';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(MoneyCodec.encode(body));
    }
    late http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      throw const NetworkException(
        'A API não respondeu em 30 segundos. Ela pode estar em hibernação no Render. Aguarde um momento e tente novamente.',
      );
    } on http.ClientException {
      throw const NetworkException(
        'Não foi possível conectar à API. Verifique sua conexão e tente novamente.',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    dynamic errors;
    String message = 'Falha na requisição (HTTP ${response.statusCode}).';
    try {
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload is Map<String, dynamic>) {
        errors = payload['errors'] ?? payload['message'];
        final raw = payload['message'];
        if (raw is String && raw.isNotEmpty) message = raw;
        if (raw is List && raw.isNotEmpty) message = raw.join(', ');
      }
    } on FormatException {
      // Proxies podem devolver HTML; preserva o status e a mensagem legível.
    }
    if (response.statusCode == 401) {
      token = null;
      try {
        await (_unauthorizedInFlight ??= Future<void>.sync(() async {
          await onUnauthorized?.call();
        }));
      } catch (_) {
        // Falhas na navegação não devem ocultar a expiração da sessão.
      } finally {
        _unauthorizedInFlight = null;
      }
      throw UnauthorizedException(message);
    }
    throw ApiException(
      message,
      statusCode: response.statusCode,
      errors: errors,
    );
  }

  void close() => _client.close();
}
