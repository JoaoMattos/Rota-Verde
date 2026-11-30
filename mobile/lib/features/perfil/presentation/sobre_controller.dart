import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';

/// Como o servidor está agora: `GET /health`, que não pede login.
enum EstadoDoServidor {
  consultando('Consultando…'),
  operando('Operando'),

  /// O servidor respondeu, mas o banco não: `status: degraded`.
  comFalhas('Com falhas'),
  semResposta('Sem resposta');

  const EstadoDoServidor(this.rotulo);

  final String rotulo;
}

/// O que o suporte pede para diagnosticar um problema (tela 11.9): a versão,
/// o ambiente, o endereço da API, o estado do servidor e o aparelho.
///
/// A API não informa a própria versão nem a versão mínima que o app aceita
/// (isso é a tarefa #82, de versionar a API): o que existe é o estado.
class SobreController extends ChangeNotifier {
  SobreController(this._client);

  final ApiClient _client;
  EstadoDoServidor _servidor = EstadoDoServidor.consultando;
  DateTime? _consultadoEm;
  bool _descartado = false;

  EstadoDoServidor get servidor => _servidor;
  DateTime? get consultadoEm => _consultadoEm;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Future<void> consultar() async {
    _servidor = EstadoDoServidor.consultando;
    _avisar();
    EstadoDoServidor novo;
    try {
      final r = await _client.get('health');
      novo = switch (r) {
        {'status': 'ok'} => EstadoDoServidor.operando,
        {'status': 'degraded'} => EstadoDoServidor.comFalhas,
        _ => EstadoDoServidor.semResposta,
      };
    } on Object {
      novo = EstadoDoServidor.semResposta;
    }
    if (_descartado) return;
    _servidor = novo;
    _consultadoEm = DateTime.now();
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
