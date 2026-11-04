import 'package:flutter/foundation.dart';

import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../compra/data/transacao.dart';
import '../../vender/data/detalhe_da_coleta.dart';
import '../data/recolha.dart';

/// O que a tela de uma recolha acrescenta à linha do histórico: quem são as
/// outras partes (`GET /coletas/:id`) e, se a recolha foi concluída, os valores
/// gravados no fechamento (`GET /compras/:id/transacao`).
///
/// As duas leituras são independentes: se uma falha, a outra aparece, e a
/// ficha diz o que não carregou em vez de sumir.
class RecolhaDetalheController extends ChangeNotifier {
  RecolhaDetalheController({
    required this.recolha,
    required this._coletas,
    required this._compras,
  });

  final Recolha recolha;
  final ColetasApi _coletas;
  final ComprasApi _compras;

  DetalheDaColeta? _detalhe;
  bool _carregandoDetalhe = true;
  TransacaoDaCompra? _transacao;
  bool _carregandoValores = false;
  String? _erroDosValores;
  bool _descartado = false;

  DetalheDaColeta? get detalhe => _detalhe;
  bool get carregandoDetalhe => _carregandoDetalhe;
  TransacaoDaCompra? get transacao => _transacao;
  bool get carregandoValores => _carregandoValores;
  String? get erroDosValores => _erroDosValores;

  /// Só uma recolha concluída tem fechamento de valores.
  bool get temValores => recolha.grupo == GrupoDeRecolha.realizada;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Future<void> carregar() => Future.wait([_lerDetalhe(), _lerValores()]);

  Future<void> _lerDetalhe() async {
    _carregandoDetalhe = true;
    _avisar();
    try {
      final r = await _coletas.getColetaById(recolha.id);
      if (r is Map) {
        _detalhe = DetalheDaColeta.fromJson(r.cast<String, dynamic>());
      }
    } on Object {
      // Sem os nomes das outras partes a ficha continua útil.
    }
    _carregandoDetalhe = false;
    _avisar();
  }

  Future<void> recarregarValores() => _lerValores();

  Future<void> _lerValores() async {
    if (!temValores) return;
    _carregandoValores = true;
    _erroDosValores = null;
    _avisar();
    try {
      final r = await _compras.getTransacao(recolha.id);
      if (r is Map) {
        _transacao = TransacaoDaCompra.fromJson(r.cast<String, dynamic>());
      } else {
        _erroDosValores = 'Não foi possível carregar os valores desta recolha.';
      }
    } on Object {
      _erroDosValores = 'Não foi possível carregar os valores desta recolha.';
    }
    _carregandoValores = false;
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
