import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';
import '../data/pagamento.dart';

/// Escolher como o material chega, depois que o vendedor aceitou a compra
/// (`PATCH /compras/:id/logistica`).
///
/// O servidor devolve a conta fechada (`resumoFinanceiro`); o app a guarda para
/// a tela de pagamento mostrar e **não calcula nada**: frete e taxa são dele.
///
/// Quando o anúncio está todo num dos três modos de transporte
/// ([Oferta.modoUnico]), a escolha segue o modo: no do comprador a pergunta é
/// "Você tem transporte próprio?"; nos outros dois só há uma saída, que já vem
/// marcada.
class EntregaController extends ChangeNotifier {
  EntregaController({required this.oferta, required this._compras})
    : _escolhida = _inicial(oferta);

  final Oferta oferta;
  final ComprasApi _compras;

  Modalidade? _escolhida;
  bool _enviando = false;
  String? _erro;
  ResumoFinanceiro? _resumo;
  bool _descartado = false;

  /// A modalidade que já vale ao abrir: a gravada, se o anúncio a oferece; a
  /// única do modo, quando o modo só tem uma (transportadora ou vendedor).
  static Modalidade? _inicial(Oferta o) {
    if (o.modalidades.contains(o.tipoLogistica)) return o.tipoLogistica;
    final modo = o.modoUnico;
    if (modo != null && modo.modalidades.length == 1) {
      return modo.modalidades.single;
    }
    return null;
  }

  Modalidade? get escolhida => _escolhida;
  bool get enviando => _enviando;
  String? get erro => _erro;

  /// Quem faz o transporte, quando o anúncio está todo num modo novo; `null`
  /// mantém a escolha de antes (as três modalidades).
  ModoDeTransporte? get modo => oferta.modoUnico;

  /// A conta prévia do servidor para a modalidade escolhida (muda na hora).
  ResumoFinanceiro? get previa => oferta.previaDe(_escolhida);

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
