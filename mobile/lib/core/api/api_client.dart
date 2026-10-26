import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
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
    // 2 × 22,707114 s observado, arredondado para cima em dezenas.
    // Medições e limitações em mobile/docs/revisao-83-84-85.md.
    this.wakeupTimeout = const Duration(seconds: 50),
    // A Render suspende a instancia gratuita apos 15 minutos sem trafego.
    // Um minuto de folga evita chegar exatamente na fronteira.
    this.idleBeforeSleep = const Duration(minutes: 14),
    DateTime Function()? now,
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now,
       _baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceFirst(
         RegExp(r'/+$'),
         '',
       );

  final http.Client _client;
  final String _baseUrl;
  final Duration timeout;
  final Duration wakeupTimeout;
  final Duration idleBeforeSleep;
  final DateTime Function() _now;
  final ValueNotifier<bool> _wakingUp = ValueNotifier(false);
  ValueListenable<bool> get wakingUp => _wakingUp;
  Future<void>? _wakeupInFlight;

  /// Ultima vez que o servidor respondeu qualquer coisa.
  ///
  /// SUBSTITUI um booleano que marcava 'ja acordei' uma unica vez por
  /// processo. No celular o processo vive horas em segundo plano, e a
  /// Render dorme 15 minutos depois da ultima requisicao: quem voltava ao
  /// app depois de 20 minutos encontrava o servidor dormindo, sem aviso e
  /// com o limite curto. O que decide se e preciso acordar nao e 'ja
  /// tentei', e 'ha quanto tempo o servidor nao ve trafego'.
  DateTime? _lastContact;
  bool _closed = false;
  String? token;
  FutureOr<void> Function()? onUnauthorized;
  Future<void>? _unauthorizedInFlight;

  /// Quem quer saber se o servidor está ao alcance: chamado quando uma
  /// requisição **não chegou** ao servidor (sem rede, sem resposta no prazo) e
  /// quando **qualquer** resposta chegou (um 4xx prova que ele está de pé). É
  /// assim, e não por um plugin de rede, que o app sabe que está "sem
  /// conexão": o que importa é conseguir falar com a API, não ter Wi-Fi.
  void Function()? aoFalharRede;
  void Function()? aoResponder;

  /// O endereço da API, sem a barra final (a fila guarda por servidor o que o
  /// `GET /health` anunciou).
  String get baseUrl => _baseUrl;

  /// [decodeMoney] `false` devolve o JSON como veio, **sem** o `MoneyCodec`.
  /// É o que o painel de administração usa: as respostas dele misturam campos
  /// de dinheiro que o codec converteria (`valorMaterial`) com somas e médias
  /// que ele não reconhece, e um valor com mais de duas casas (uma soma de
  /// ponto flutuante) faria o codec recusar a resposta inteira.
  Future<dynamic> get(
    String path, {
    Map<String, Object?>? query,
    bool decodeMoney = true,
  }) => request('GET', path, query: query, decodeMoney: decodeMoney);
  Future<dynamic> post(String path, {Object? body, bool decodeMoney = true}) =>
      request('POST', path, body: body, decodeMoney: decodeMoney);
  Future<dynamic> patch(String path, {Object? body, bool decodeMoney = true}) =>
      request('PATCH', path, body: body, decodeMoney: decodeMoney);
  Future<dynamic> delete(String path) => request('DELETE', path);

  /// [headers] são cabeçalhos a mais (a fila de ações manda `Idempotency-Key`);
  /// não substituem `Authorization`, `Accept` nem `Content-Type`.
  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    bool decodeMoney = true,
    Map<String, String>? headers,
  }) async {
    final response = await _send(
      method,
      path,
      body: body,
      query: query,
      headers: headers,
    );
    if (response.bodyBytes.isEmpty) return null;
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      return decodeMoney ? MoneyCodec.decode(json) : json;
    } on FormatException {
      throw ApiException(
        'Resposta inválida recebida da API.',
        statusCode: response.statusCode,
      );
    }
  }

  Future<Uint8List> download(
    String path, {
    Map<String, Object?>? query,
  }) async => (await _send('GET', path, query: query)).bodyBytes;

  Future<http.Response> _send(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    Map<String, String>? headers,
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
    try {
      await _ensureAwake();
    } on NetworkException {
      aoFalharRede?.call();
      rethrow;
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
    final abort = Completer<void>();
    final request = http.AbortableRequest(
      method,
      uri,
      abortTrigger: abort.future,
    )..followRedirects = false;
    if (headers != null) request.headers.addAll(headers);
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
      abort.complete();
      aoFalharRede?.call();
      throw NetworkException(
        'A API não respondeu em ${timeout.inSeconds} segundos. Verifique sua conexão e tente novamente.',
      );
    } on http.ClientException {
      aoFalharRede?.call();
      throw const NetworkException(
        'Não foi possível conectar à API. Verifique sua conexão e tente novamente.',
      );
    }
    // Qualquer resposta, inclusive 4xx, prova que o servidor esta de pe.
    _lastContact = _now();
    aoResponder?.call();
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

  Future<void> _ensureAwake() {
    if (_wakeupInFlight case final pending?) return pending;
    final last = _lastContact;
    if (last != null && _now().difference(last) < idleBeforeSleep) {
      return Future<void>.value();
    }
    return _wakeupInFlight = _wakeUp().whenComplete(() {
      _wakeupInFlight = null;
    });
  }

  Future<void> _wakeUp() async {
    _wakingUp.value = true;
    try {
      // Só este GET público pode ser repetido. Login, cadastro e operações
      // de negócio não são enviados antes de a API responder.
      for (var attempt = 0; attempt < 2; attempt++) {
        final abort = Completer<void>();
        final request = http.AbortableRequest(
          'GET',
          Uri.parse('$_baseUrl/documentos/provedor'),
          abortTrigger: abort.future,
        )..followRedirects = false;
        request.headers['Accept'] = 'application/json';
        try {
          final response = await _client
              .send(request)
              .then(http.Response.fromStream)
              .timeout(wakeupTimeout);
          if (response.statusCode >= 500) {
            throw const NetworkException(
              'O servidor está temporariamente indisponível. Tente novamente.',
            );
          }
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw ApiException(
              'Não foi possível preparar a conexão (HTTP ${response.statusCode}).',
              statusCode: response.statusCode,
            );
          }
          try {
            if (jsonDecode(utf8.decode(response.bodyBytes)) is! Map) {
              throw const FormatException();
            }
          } on FormatException {
            // Uma página HTML do proxy não significa que a API acordou.
            throw const NetworkException(
              'O servidor ainda não respondeu corretamente. Aguarde um momento e tente novamente.',
            );
          }
          _lastContact = _now();
          aoResponder?.call();
          return;
        } on TimeoutException {
          abort.complete();
          if (attempt == 1) {
            throw NetworkException(
              'O servidor no Render não respondeu após duas tentativas de ${wakeupTimeout.inSeconds} segundos. Aguarde um momento e tente novamente.',
            );
          }
        } on http.ClientException {
          if (attempt == 1) {
            throw const NetworkException(
              'Não foi possível conectar à API. Verifique sua conexão e tente novamente.',
            );
          }
        } on NetworkException {
          if (attempt == 1) rethrow;
        }
      }
    } finally {
      if (!_closed) _wakingUp.value = false;
    }
  }

  void close() {
    _closed = true;
    _client.close();
    _wakingUp.dispose();
  }
}
