import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/mensagens_api.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/conversa.dart';

/// A lista de conversas da pessoa: uma por coleta em que ela é parte (vendedor,
/// comprador ou transportadora), das mais recentes para as mais antigas, como o
/// servidor as ordena.
///
/// O selo da aba Mensagens é a soma das mensagens ainda não lidas.
class ConversasController extends ChangeNotifier {
  ConversasController({required this.usuarioId, required this._api});

  final int usuarioId;
  final MensagensApi _api;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Conversa> _conversas = const [];
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Conversa> get conversas => _conversas;

  /// Quantas mensagens de outras pessoas esperam leitura (o selo da aba).
  int get naoLidas => _conversas.fold(0, (soma, c) => soma + c.naoLidas);

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Carrega a lista. [silencioso] não troca a tela por "carregando" e, se
  /// falhar, mantém a que já estava.
  Future<void> carregar({bool silencioso = false}) async {
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final lidas = conversasDaResposta(await _api.conversas());
      if (_descartado) return;
      _conversas = lidas;
      _estado = EstadoDaLista.pronto;
      _erro = null;
    } on Object catch (e) {
      if (_descartado) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = e is ApiException
          ? e.message
          : 'Não foi possível carregar as conversas. Tente novamente.';
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
