import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exceptions.dart';
import '../api/endpoints/posicao_api.dart';
import 'localizacao.dart';

/// Como está o envio da posição de uma viagem, do ponto de vista de quem
/// transporta. **Nenhum estado diz "compartilhando" antes do servidor
/// confirmar o primeiro envio.**
enum SituacaoDoEnvio {
  /// Ligado, esperando a primeira leitura do GPS ou a resposta do servidor.
  ligando,

  /// O servidor está recebendo a posição.
  enviando,

  /// O último envio foi há mais de [GerenteDePosicao.atrasoParaAvisar]: o GPS
  /// pode estar sem sinal.
  atrasado,

  /// Os últimos envios falharam ([GerenteDePosicao.falhasParaAvisar] seguidos):
  /// sem conexão, ou o servidor não está respondendo.
  comFalha,
}

/// Um compartilhamento de posição em andamento (uma viagem).
@immutable
class CompartilhamentoDePosicao {
  const CompartilhamentoDePosicao({
    required this.coletaId,
    required this.iniciadoEm,
    this.ultimoEnvioEm,
    this.falhas = 0,
  });

  final int coletaId;
  final DateTime iniciadoEm;

  /// Quando o servidor respondeu o último envio com sucesso.
  final DateTime? ultimoEnvioEm;

  /// Envios que falharam em seguida (volta a zero no primeiro que dá certo).
  final int falhas;

  /// O servidor já recebeu pelo menos uma posição.
  bool get confirmado => ultimoEnvioEm != null;

  CompartilhamentoDePosicao copiarCom({DateTime? ultimoEnvioEm, int? falhas}) =>
      CompartilhamentoDePosicao(
        coletaId: coletaId,
        iniciadoEm: iniciadoEm,
        ultimoEnvioEm: ultimoEnvioEm ?? this.ultimoEnvioEm,
        falhas: falhas ?? this.falhas,
      );
}

/// Envia ao servidor a posição do aparelho enquanto a transportadora
/// **escolhe** compartilhá-la numa viagem.
///
/// Uma única leitura do GPS serve a todas as viagens ligadas (a posição é a do
/// aparelho). Só lê o GPS enquanto há viagem ligada: sem nenhuma, a escuta e o
/// aviso do sistema se desfazem. O compartilhamento vive **só na memória**: se
/// o aplicativo for encerrado, ele para, e a próxima viagem pede o
/// consentimento de novo.
///
/// Para sozinho, com o motivo em [avisoDe], quando o servidor diz que não vale
/// mais (a carga saiu de trânsito, a coleta não é desta transportadora), quando
/// a sessão acaba ou quando o GPS deixa de funcionar.
class GerenteDePosicao extends ChangeNotifier {
  GerenteDePosicao({
    required this._localizacao,
    required this._api,
    this.intervalo = const Duration(seconds: 15),
    this.tique = const Duration(seconds: 5),
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  /// Seguidos que falham até a tela avisar que o envio não está indo.
  static const falhasParaAvisar = 3;

  /// Sem envio novo por este tempo, a tela avisa que o GPS pode estar sem sinal.
  static const atrasoParaAvisar = Duration(seconds: 90);

  /// Uma leitura mais velha que isto não é enviada: o comprador veria a carga
  /// onde ela já não está (o servidor também recusa as de mais de 10 minutos).
  static const idadeMaximaDaLeitura = Duration(minutes: 5);

  /// De quanto em quanto tempo a posição é enviada.
  final Duration intervalo;

  /// De quanto em quanto tempo o gerente confere se há envio a fazer e a tela
  /// atualiza o "há quanto tempo".
  final Duration tique;

  final Localizacao _localizacao;
  final PosicaoApi _api;
  final DateTime Function() _agora;

  final Map<int, CompartilhamentoDePosicao> _ativos = {};
  final Map<int, String> _consentimentos = {};
  final Map<int, String> _avisos = {};
  final Map<int, DateTime> _ultimaTentativa = {};
  final Map<int, Future<void>> _emVoo = {};
  StreamSubscription<PosicaoDoAparelho>? _leituras;
  Timer? _relogio;
  PosicaoDoAparelho? _ultimaLeitura;
  bool _descartado = false;

  /// O relógio do gerente (as telas contam o "há quanto tempo" por ele).
  DateTime get agora => _agora();

  /// O compartilhamento ligado desta viagem, ou `null`.
  CompartilhamentoDePosicao? de(int coletaId) => _ativos[coletaId];

  bool compartilha(int coletaId) => _ativos.containsKey(coletaId);

  /// Quantas viagens estão com a posição ligada.
  int get quantas => _ativos.length;

  /// Por que o compartilhamento desta viagem parou sem a pessoa pedir; some
  /// quando ela liga de novo.
  String? avisoDe(int coletaId) => _avisos[coletaId];

  SituacaoDoEnvio? situacaoDe(int coletaId) {
    final c = _ativos[coletaId];
    if (c == null) return null;
    if (c.falhas >= falhasParaAvisar) return SituacaoDoEnvio.comFalha;
    final ultimo = c.ultimoEnvioEm;
    if (ultimo == null) return SituacaoDoEnvio.ligando;
    if (_agora().difference(ultimo) > atrasoParaAvisar) {
      return SituacaoDoEnvio.atrasado;
    }
    return SituacaoDoEnvio.enviando;
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Liga a posição desta viagem. A permissão já tem de estar concedida (a
  /// tela pede antes) e [consentimento] é a versão do texto que a pessoa
  /// aceitou: sem ela o servidor recusa o envio.
  Future<void> iniciar(int coletaId, {required String consentimento}) async {
    if (_descartado || _ativos.containsKey(coletaId)) return;
    _avisos.remove(coletaId);
    _consentimentos[coletaId] = consentimento;
    _ultimaTentativa.remove(coletaId);
    _ativos[coletaId] = CompartilhamentoDePosicao(
      coletaId: coletaId,
      iniciadoEm: _agora(),
    );
    _ligar();
    _avisar();
    // Já há uma leitura fresca (outra viagem ligada): confirma sem esperar.
    final leitura = _ultimaLeitura;
    if (leitura != null) await _enviar(coletaId, leitura);
  }

  /// A pessoa parou de compartilhar esta viagem: a posição deixa de ser
  /// enviada e o servidor apaga a que guardava. Devolve `false` se o servidor
  /// não confirmou o apagamento (o envio, ainda assim, parou aqui).
  Future<bool> parar(int coletaId) async {
    _desligarViagem(coletaId);
    _avisar();
    return _apagarNoServidor(coletaId);
  }

  /// Desliga todas as viagens (sair da conta, fechar a casca). Nunca lança e
  /// não espera mais que alguns segundos.
  Future<void> pararTudo() async {
    final ids = _ativos.keys.toList();
    if (ids.isEmpty) return;
    for (final id in ids) {
      _desligarViagem(id);
    }
    _avisar();
    try {
      await Future.wait([
        for (final id in ids) _apagarNoServidor(id),
      ]).timeout(const Duration(seconds: 4));
    } on Object {
      // Sem conexão a posição fica no servidor, marcada como desatualizada, até
      // a carga sair de trânsito.
    }
  }

  Future<bool> _apagarNoServidor(int coletaId) async {
    // Um envio que está a caminho não pode chegar depois do apagamento e
    // recriar a posição.
    final voo = _emVoo[coletaId];
    if (voo != null) await voo;
    try {
      await _api.parar(coletaId);
      return true;
    } on Object {
      return false;
    }
  }

  void _ligar() {
    _leituras ??= _localizacao.acompanhar().listen(
      _aoLer,
      onError: _aoFalharOGps,
    );
    _relogio ??= Timer.periodic(tique, (_) => unawaited(_aoTicar()));
  }

  /// Tira a viagem da lista; sem mais nenhuma, solta o GPS.
  void _desligarViagem(int coletaId) {
    _ativos.remove(coletaId);
    _consentimentos.remove(coletaId);
    _ultimaTentativa.remove(coletaId);
    if (_ativos.isEmpty) _soltarOGps();
  }

  void _soltarOGps() {
    final leituras = _leituras;
    _leituras = null;
    if (leituras != null) unawaited(leituras.cancel());
    _relogio?.cancel();
    _relogio = null;
    _ultimaLeitura = null;
  }

  /// A viagem parou por decisão do servidor ou do aparelho, não da pessoa.
  void _encerrar(int coletaId, String aviso) {
    if (!_ativos.containsKey(coletaId)) return;
    _desligarViagem(coletaId);
    _avisos[coletaId] = aviso;
    _avisar();
  }

  void _aoLer(PosicaoDoAparelho leitura) {
    _ultimaLeitura = leitura;
    for (final id in _ativos.keys.toList()) {
      unawaited(_enviar(id, leitura));
    }
  }

  Future<void> _aoTicar() async {
    final leitura = _ultimaLeitura;
    if (leitura != null) {
      // A última leitura vale enquanto for recente: um aparelho parado não
      // gera leitura nova, e a carga continua onde estava.
      for (final id in _ativos.keys.toList()) {
        unawaited(_enviar(id, leitura));
      }
    }
    _avisar();
  }

  void _aoFalharOGps(Object erro) {
    final ids = _ativos.keys.toList();
    if (ids.isEmpty) return;
    for (final id in ids) {
      _encerrar(
        id,
        'O GPS deixou de responder (a localização foi desligada ou a '
        'permissão foi retirada), então o compartilhamento parou.',
      );
      unawaited(_apagarNoServidor(id));
    }
  }

  Future<void> _enviar(int coletaId, PosicaoDoAparelho leitura) {
    final voo = _emVoo[coletaId];
    if (voo != null) return voo;
    final agora = _agora();
    if (agora.difference(leitura.registradaEm) > idadeMaximaDaLeitura) {
      return Future<void>.value();
    }
    final ultima = _ultimaTentativa[coletaId];
    if (ultima != null && agora.difference(ultima) < intervalo) {
      return Future<void>.value();
    }
    final consentimento = _consentimentos[coletaId];
    if (consentimento == null || !_ativos.containsKey(coletaId)) {
      return Future<void>.value();
    }
    _ultimaTentativa[coletaId] = agora;
    final futuro = _mandar(coletaId, leitura, consentimento);
    _emVoo[coletaId] = futuro;
    return futuro.whenComplete(() => _emVoo.remove(coletaId));
  }

  Future<void> _mandar(
    int coletaId,
    PosicaoDoAparelho leitura,
    String consentimento,
  ) async {
    try {
      await _api.enviar(
        coletaId,
        latitude: leitura.latitude,
        longitude: leitura.longitude,
        precisaoM: leitura.precisaoM,
        registradaEm: leitura.registradaEm,
        consentimento: consentimento,
      );
      final atual = _ativos[coletaId];
      if (atual == null) return;
      _ativos[coletaId] = atual.copiarCom(ultimoEnvioEm: _agora(), falhas: 0);
      _avisar();
    } on UnauthorizedException {
      // A sessão acabou: a casca vai embora, e o servidor já não responde a
      // esta conta.
      for (final id in _ativos.keys.toList()) {
        _encerrar(id, 'Sua sessão terminou, e o compartilhamento parou.');
      }
    } on NetworkException {
      _falhou(coletaId);
    } on ApiException catch (e) {
      final aviso = switch (e.statusCode) {
        403 =>
          'O servidor não aceita mais o envio desta carga por este '
              'aparelho, então o compartilhamento parou.',
        404 =>
          'O servidor não reconhece este compartilhamento, então ele '
              'parou.',
        409 =>
          'A carga não está mais em trânsito, então o compartilhamento '
              'parou.',
        _ => null,
      };
      if (aviso != null) {
        _encerrar(coletaId, aviso);
      } else {
        _falhou(coletaId);
      }
    } on Object {
      _falhou(coletaId);
    }
  }

  void _falhou(int coletaId) {
    final atual = _ativos[coletaId];
    if (atual == null) return;
    _ativos[coletaId] = atual.copiarCom(falhas: atual.falhas + 1);
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    _soltarOGps();
    _ativos.clear();
    super.dispose();
  }
}
