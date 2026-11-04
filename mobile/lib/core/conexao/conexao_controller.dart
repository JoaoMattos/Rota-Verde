import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../config/env.dart';
import '../format/versao.dart';

/// Se o app consegue falar com o servidor, e o que o servidor sabe fazer.
///
/// **"Sem conexão" quer dizer "a API não respondeu"**, e não "o aparelho está
/// sem Wi-Fi": é o que de fato impede o app de funcionar, e dispensa um plugin
/// de rede. O [ApiClient] avisa quando uma requisição não chegou ao servidor
/// ([registrarFalhaDeRede]) e quando qualquer resposta chegou, inclusive um
/// erro 4xx ([registrarContato]). Sem conexão, o controlador sonda `GET
/// /health` de tempos em tempos e volta ao normal na primeira resposta.
///
/// O `GET /health` também diz **o que o servidor sabe fazer** (`recursos`) e a
/// **versão mínima do aplicativo** que ele aceita (`app.versaoMinima`). O app só
/// liga o que depende de uma parte do servidor quando o servidor anuncia essa
/// parte: a chave de idempotência (`recursos.idempotencia`, de que a fila de
/// mensagens depende), a exclusão de conta (`recursos.exclusaoDeConta`), o
/// bloqueio de pessoas (`recursos.bloqueio`) e a exportação dos dados da conta
/// (`recursos.exportacaoDeDados`). O último valor lido fica no aparelho, para
/// saber a resposta mesmo **sem** conexão.
class ConexaoController extends ChangeNotifier {
  ConexaoController({
    required this._client,
    this.intervaloDaSonda = const Duration(seconds: 10),
    this.versaoDoApp = AppConfig.versao,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  /// Os recursos do servidor que o app conhece (`recursos` do `GET /health`).
  static const recursosConhecidos = [
    'idempotencia',
    'exclusaoDeConta',
    'bloqueio',
    'exportacaoDeDados',
  ];

  final ApiClient _client;

  /// De quanto em quanto tempo sonda o servidor enquanto está sem conexão.
  final Duration intervaloDaSonda;

  /// A versão deste aplicativo (a que a tela "Sobre o app" mostra).
  final String versaoDoApp;
  final DateTime Function() _agora;

  bool _semConexao = false;
  DateTime? _semConexaoDesde;
  DateTime? _ultimoContato;
  final Map<String, bool> _recursos = {};
  String? _versaoMinima;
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

  /// Se o servidor anunciou este recurso: `true` ou `false`, ou `null`
  /// enquanto nunca soube.
  bool? recurso(String nome) => _recursos[nome];

  /// O servidor reconhece o código único por ação (`Idempotency-Key`). `null`
  /// enquanto nunca soube; só com `true` o app enfileira o que duplicaria se
  /// fosse reenviado (a mensagem).
  bool? get servidorAceitaChaveUnica => _recursos['idempotencia'];

  bool get podeEnfileirarMensagem => servidorAceitaChaveUnica == true;

  /// O servidor tem a rota de exclusão de conta (`DELETE /users/me`). Sem ela
  /// a tela explica e leva ao e-mail, em vez de um botão que não funciona.
  bool get servidorExcluiConta => _recursos['exclusaoDeConta'] == true;

  /// O servidor tem as rotas de bloqueio (`/bloqueios`). Sem elas o app não
  /// mostra "Bloquear": um botão que não funciona seria pior que nenhum.
  bool get servidorBloqueia => _recursos['bloqueio'] == true;

  /// O servidor entrega os dados da conta (`GET /users/me/dados`). Sem a rota, a
  /// tela de privacidade diz que a exportação está prevista.
  bool get servidorExportaDados => _recursos['exportacaoDeDados'] == true;

  /// A menor versão do aplicativo que o servidor aceita, ou `null` se ele não
  /// informou nenhuma (hoje não informa).
  String? get versaoMinimaDoApp => _versaoMinima;

  /// Esta versão do app é mais velha que a mínima que o servidor aceita: o app
  /// para e pede a atualização. Só vale com uma versão mínima **válida**.
  bool get atualizacaoNecessaria {
    final minima = _versaoMinima;
    if (minima == null) return false;
    final c = compararVersoes(versaoDoApp, minima);
    return c != null && c < 0;
  }

  String _chave(String nome) => 'recursos.$nome|${_client.baseUrl}';
  String get _chaveDaVersaoMinima => 'app.versaoMinima|${_client.baseUrl}';

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Lê o que ficou guardado e confere o servidor uma vez. Não espera a rede.
  /// Só depois disto o controlador sonda o servidor sozinho: uma tela solta
  /// (ou um teste) que o consulta não ganha um relógio que ninguém desliga.
  Future<void> iniciar() async {
    if (_ativa) return;
    _ativa = true;
    if (_semConexao) {
      _sonda ??= Timer.periodic(intervaloDaSonda, (_) => unawaited(sondar()));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final nome in recursosConhecidos) {
        final guardado = prefs.getBool(_chave(nome));
        if (guardado != null) _recursos.putIfAbsent(nome, () => guardado);
      }
      final minima = prefs.getString(_chaveDaVersaoMinima);
      if (minima != null && partesDaVersao(minima) != null) {
        _versaoMinima ??= minima;
      }
      _avisar();
    } on Object {
      // Sem a preferência vale "não sei": nada que dependa do servidor liga.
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

  /// Consulta `GET /health`: confere se o servidor responde, o que ele sabe
  /// fazer e a versão mínima do app. Nunca lança.
  Future<void> sondar() async {
    if (_sondando || _descartado) return;
    _sondando = true;
    try {
      final r = await _client.get('health', decodeMoney: false);
      if (r is Map) await _guardar(r);
    } on Object {
      // Sem resposta, o [ApiClient] já registrou a falha de rede.
    } finally {
      _sondando = false;
    }
  }

  Future<void> _guardar(Map<dynamic, dynamic> health) async {
    final recursos = health['recursos'];
    final novos = <String, bool>{
      for (final nome in recursosConhecidos)
        nome: recursos is Map && recursos[nome] == true,
    };
    // A versão mínima só vale se for uma versão: lixo no health não trava o app.
    final app = health['app'];
    final bruta = app is Map ? app['versaoMinima'] : null;
    final minima = bruta is String && partesDaVersao(bruta) != null
        ? bruta.trim()
        : null;

    var mudou = false;
    for (final e in novos.entries) {
      if (_recursos[e.key] != e.value) {
        _recursos[e.key] = e.value;
        mudou = true;
      }
    }
    if (_versaoMinima != minima) {
      _versaoMinima = minima;
      mudou = true;
    }
    if (mudou) _avisar();

    try {
      final prefs = await SharedPreferences.getInstance();
      for (final e in novos.entries) {
        await prefs.setBool(_chave(e.key), e.value);
      }
      if (minima == null) {
        await prefs.remove(_chaveDaVersaoMinima);
      } else {
        await prefs.setString(_chaveDaVersaoMinima, minima);
      }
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
