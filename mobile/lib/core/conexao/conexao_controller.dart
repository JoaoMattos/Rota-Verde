import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';

/// Se o app consegue falar com o servidor, e o que o servidor sabe fazer.
///
/// **"Sem conexão" quer dizer "a API não respondeu"**, e não "o aparelho está
/// sem Wi-Fi": é o que de fato impede o app de funcionar, e dispensa um plugin
/// de rede. O [ApiClient] avisa quando uma requisição não chegou ao servidor
/// ([registrarFalhaDeRede]) e quando qualquer resposta chegou, inclusive um
/// erro 4xx ([registrarContato]). Sem conexão, o controlador sonda `GET
/// /health` de tempos em tempos e volta ao normal na primeira resposta.
///
/// Também guarda o único recurso do servidor de que a fila depende: a chave de
/// idempotência ([servidorAceitaChaveUnica]), que o `GET /health` anuncia em
/// `recursos.idempotencia`. O último valor lido fica no aparelho, para saber a
/// resposta mesmo **sem** conexão.
class ConexaoController extends ChangeNotifier {
  ConexaoController({
    required this._client,
    this.intervaloDaSonda = const Duration(seconds: 10),
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  final ApiClient _client;

  /// De quanto em quanto tempo sonda o servidor enquanto está sem conexão.
  final Duration intervaloDaSonda;
  final DateTime Function() _agora;

  bool _semConexao = false;
  DateTime? _semConexaoDesde;
  DateTime? _ultimoContato;
  bool? _chaveUnica;
  Timer? _sonda;
  bool _sondando = false;
  bool _ativa = false;
  bool _descartado = false;

  /// Chamado quando o servidor volta a responder depois de um período sem
  /// conexão (a fila de ações o usa para enviar o que esperava).
  VoidCallback? aoVoltar;

  /// A última requisição não chegou ao servidor e nenhuma resposta veio depois.
  bool get semConexao => _semConexao;

  /// Desde quando está sem conexão.
  DateTime? get semConexaoDesde => _semConexaoDesde;

  /// A última vez que o servidor respondeu qualquer coisa.
  DateTime? get ultimoContato => _ultimoContato;

  /// O servidor reconhece o código único por ação (`Idempotency-Key`). `null`
  /// enquanto nunca soube; só com `true` o app enfileira o que duplicaria se
  /// fosse reenviado (a mensagem).
  bool? get servidorAceitaChaveUnica => _chaveUnica;

  bool get podeEnfileirarMensagem => _chaveUnica == true;

  String get _chaveGuardada => 'recursos.idempotencia|${_client.baseUrl}';

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Lê o que ficou guardado e confere o servidor uma vez. Não espera a rede.
  /// Só depois disto o controlador sonda o servidor sozinho: uma tela solta
  /// (ou um teste) que o consulta não ganha um relógio que ninguém desliga.
  Future<void> iniciar() async {
    _ativa = true;
    if (_semConexao) {
      _sonda ??= Timer.periodic(intervaloDaSonda, (_) => unawaited(sondar()));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _chaveUnica ??= prefs.getBool(_chaveGuardada);
      _avisar();
    } on Object {
      // Sem a preferência vale "não sei": a mensagem não entra na fila.
    }
    unawaited(sondar());
  }

  /// O [ApiClient] diz que uma requisição não chegou ao servidor.
  void registrarFalhaDeRede() {
    if (_descartado) return;
    if (!_semConexao) {
      _semConexao = true;
      _semConexaoDesde = _agora();
      _avisar();
    }
    if (_ativa) {
      _sonda ??= Timer.periodic(intervaloDaSonda, (_) => unawaited(sondar()));
    }
  }

  /// O [ApiClient] diz que o servidor respondeu (qualquer resposta).
  void registrarContato() {
    if (_descartado) return;
    _ultimoContato = _agora();
    if (!_semConexao) return;
    _semConexao = false;
    _semConexaoDesde = null;
    _sonda?.cancel();
    _sonda = null;
    _avisar();
    aoVoltar?.call();
  }

  /// Consulta `GET /health`: confere se o servidor responde e o que ele sabe
  /// fazer. Nunca lança.
  Future<void> sondar() async {
    if (_sondando || _descartado) return;
    _sondando = true;
    try {
      final r = await _client.get('health', decodeMoney: false);
      if (r is Map) {
        final recursos = r['recursos'];
        final aceita = recursos is Map && recursos['idempotencia'] == true;
        await _guardarChaveUnica(aceita);
      }
    } on Object {
      // Sem resposta, o [ApiClient] já registrou a falha de rede.
    } finally {
      _sondando = false;
    }
  }

  Future<void> _guardarChaveUnica(bool aceita) async {
    if (_chaveUnica != aceita) {
      _chaveUnica = aceita;
      _avisar();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_chaveGuardada, aceita);
    } on Object {
      // Guardar é conforto: o valor de agora já vale.
    }
  }

  /// Para a sonda (o app saiu de cena). O estado fica como está.
  void parar() {
    _ativa = false;
    _sonda?.cancel();
    _sonda = null;
  }

  @override
  void dispose() {
    _descartado = true;
    _sonda?.cancel();
    _sonda = null;
    super.dispose();
  }
}
