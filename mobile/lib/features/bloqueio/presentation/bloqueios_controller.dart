import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/bloqueios_api.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/pessoa_bloqueada.dart';

/// A lista de pessoas bloqueadas (Configurações › Privacidade).
///
/// Quem sai da lista só sai **depois** que o servidor confirma: desbloquear é
/// voltar a receber mensagens de alguém, e a tela não pode dizer que voltou
/// antes de ter voltado.
class BloqueiosController extends ChangeNotifier {
  BloqueiosController(this._api);

  final BloqueiosApi _api;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<PessoaBloqueada> _pessoas = const [];
  final Set<int> _desbloqueando = {};
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<PessoaBloqueada> get pessoas => _pessoas;

  /// O desbloqueio desta pessoa está a caminho.
  bool desbloqueando(int usuarioId) => _desbloqueando.contains(usuarioId);

  /// O motivo do último desbloqueio que não deu certo.
  String? get erroDeAcao => _erroDeAcao;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  String _mensagem(Object e, String padrao) =>
      e is ApiException && e.message.isNotEmpty ? e.message : padrao;

  Future<void> carregar() async {
    _estado = EstadoDaLista.carregando;
    _erro = null;
    _avisar();
    try {
      final lidas = PessoaBloqueada.daResposta(await _api.listar());
      if (_descartado) return;
      if (lidas == null) {
        throw const ApiException('Resposta inesperada da lista de bloqueios.');
      }
      _pessoas = lidas;
      _estado = EstadoDaLista.pronto;
    } on Object catch (e) {
      if (_descartado) return;
      _erro = _mensagem(e, 'Não foi possível carregar as pessoas bloqueadas.');
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  /// Desbloqueia. `true` se o servidor confirmou (e a pessoa saiu da lista).
  Future<bool> desbloquear(int usuarioId) async {
    if (_desbloqueando.contains(usuarioId)) return false;
    _erroDeAcao = null;
    _desbloqueando.add(usuarioId);
    _avisar();
    var deu = false;
    try {
      await _api.desbloquear(usuarioId);
      _pessoas = [
        for (final p in _pessoas)
          if (p.usuarioId != usuarioId) p,
      ];
      deu = true;
    } on Object catch (e) {
      _erroDeAcao = _mensagem(e, 'Não foi possível desbloquear agora.');
    } finally {
      _desbloqueando.remove(usuarioId);
    }
    _avisar();
    return deu;
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
