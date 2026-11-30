import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../mapa/data/oferta.dart';
import '../data/pagamento.dart';

/// Escolher como o material chega, depois que o vendedor aceitou a compra
/// (`PATCH /compras/:id/logistica`).
///
/// O servidor devolve a conta fechada (`resumoFinanceiro`); o app a guarda para
/// a tela de pagamento mostrar e **não calcula nada**: frete e taxa são dele.
class EntregaController extends ChangeNotifier {
  EntregaController({required this.oferta, required this._compras})
    : _escolhida = oferta.modalidades.contains(oferta.tipoLogistica)
          ? oferta.tipoLogistica
          : null;

  final Oferta oferta;
  final ComprasApi _compras;

  Modalidade? _escolhida;
  bool _enviando = false;
  String? _erro;
  ResumoFinanceiro? _resumo;
  bool _descartado = false;

  Modalidade? get escolhida => _escolhida;
  bool get enviando => _enviando;
  String? get erro => _erro;

  /// A conta que o servidor fechou, depois de confirmar.
  ResumoFinanceiro? get resumo => _resumo;

  /// O vendedor oferece esta modalidade para este anúncio.
  bool oferecida(Modalidade m) => oferta.modalidades.contains(m);

  bool get podeConfirmar => _escolhida != null && !_enviando;

  void escolher(Modalidade m) {
    if (!oferecida(m)) return;
    _escolhida = m;
    _erro = null;
    notifyListeners();
  }

  /// Grava a escolha no servidor. Devolve `true` se deu certo.
  Future<bool> confirmar() async {
    final m = _escolhida;
    if (m == null || _enviando) return false;
    _enviando = true;
    _erro = null;
    notifyListeners();
    try {
      final r = await _compras.definirLogistica(oferta.id, m.codigo);
      final resumo = r is Map ? r['resumoFinanceiro'] : null;
      if (resumo is Map) {
        _resumo = ResumoFinanceiro.fromJson(resumo.cast<String, dynamic>());
      }
      _enviando = false;
      if (!_descartado) notifyListeners();
      return true;
    } on Object catch (e) {
      _enviando = false;
      _erro = e is ApiException
          ? e.message
          : 'Não foi possível confirmar a entrega. Tente de novo.';
      if (!_descartado) notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
