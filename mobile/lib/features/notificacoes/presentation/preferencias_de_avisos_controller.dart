import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/preferencias_api.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/preferencias_de_avisos.dart';

/// O que a pessoa quer receber, por categoria (tela 11.6).
///
/// `GET /preferencias` manda o catálogo (chave, nome, o que cobre, se pode ser
/// desligada, se está ligada) e `PATCH /preferencias` aceita só a categoria que
/// mudou e devolve o catálogo de novo. O interruptor mostra o novo valor na
/// hora e **desfaz** se o servidor recusar; a categoria que não pode ser
/// desligada nem chega a mandar o pedido (o servidor também recusaria).
class PreferenciasDeAvisosController extends ChangeNotifier {
  PreferenciasDeAvisosController(this._api);

  final PreferenciasApi _api;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<CategoriaDePreferencia> _categorias = const [];
  final Set<String> _salvando = {};
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<CategoriaDePreferencia> get categorias => _categorias;

  /// A categoria está sendo gravada agora.
  bool salvando(String chave) => _salvando.contains(chave);

  /// O motivo do último interruptor desfeito.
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
      final lidas = CategoriaDePreferencia.doServidor(
        await _api.getPreferencias(),
      );
      if (_descartado) return;
      if (lidas == null) {
        throw const ApiException('Resposta inesperada das preferências.');
      }
      _categorias = lidas;
      _estado = EstadoDaLista.pronto;
    } on Object catch (e) {
      if (_descartado) return;
      _erro = _mensagem(e, 'Não foi possível carregar as preferências.');
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  /// Liga ou desliga uma categoria. `true` se o servidor confirmou.
  Future<bool> alternar(String chave, bool ligada) async {
    final i = _categorias.indexWhere((c) => c.chave == chave);
    if (i < 0 || _salvando.contains(chave)) return false;
    final antes = _categorias[i];
    if (!antes.podeDesligar && !ligada) return false;
    if (antes.ligada == ligada) return true;
    _erroDeAcao = null;
    _salvando.add(chave);
    _categorias = [..._categorias]..[i] = antes.comLigada(ligada);
    _avisar();
    var deu = false;
    try {
      final resposta = await _api.updatePreferencias({
        'notificacoes': {chave: ligada},
      });
      final novas = CategoriaDePreferencia.doServidor(resposta);
      if (novas != null && !_descartado) _categorias = novas;
      deu = true;
    } on Object catch (e) {
      final j = _categorias.indexWhere((c) => c.chave == chave);
      if (j >= 0) _categorias = [..._categorias]..[j] = antes;
      _erroDeAcao = _mensagem(
        e,
        'Não foi possível salvar. A preferência voltou ao que era.',
      );
    }
    _salvando.remove(chave);
    _avisar();
    return deu;
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
