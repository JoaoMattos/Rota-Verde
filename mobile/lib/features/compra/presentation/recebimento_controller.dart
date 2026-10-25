import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/format/quantidade.dart';
import '../../mapa/data/oferta.dart';
import '../data/transacao.dart';

/// Confirmar o recebimento (`PATCH /compras/:id/finalizar-entrega`).
///
/// É o ato que **solta o dinheiro da custódia** para o vendedor, por isso o
/// servidor exige uma foto do material: sem prova, vira palavra contra
/// palavra. O peso real e as observações são opcionais.
class RecebimentoController extends ChangeNotifier {
  RecebimentoController({
    required this.oferta,
    required this._compras,
    required this._seletor,
  });

  /// O servidor recusa imagem acima de 2 MB (contados no texto do data URL).
  static const limiteDaFoto = 2 * 1024 * 1024;

  final Oferta oferta;
  final ComprasApi _compras;
  final SeletorDeFoto _seletor;

  FotoEscolhida? _foto;
  bool _lendoFoto = false;
  bool _enviando = false;
  String? _erro;
  bool _concluida = false;
  TransacaoDaCompra? _transacao;
  bool _descartado = false;

  FotoEscolhida? get foto => _foto;
  bool get lendoFoto => _lendoFoto;
  bool get enviando => _enviando;
  String? get erro => _erro;

  /// A compra foi concluída e o pagamento liberado.
  bool get concluida => _concluida;

  /// O fechamento, quando o servidor o devolveu depois de concluir.
  TransacaoDaCompra? get transacao => _transacao;

  bool get podeConfirmar => _foto != null && !_enviando && !_lendoFoto;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Future<void> escolherFoto(OrigemDaFoto origem) async {
    if (_lendoFoto || _enviando) return;
    _lendoFoto = true;
    _erro = null;
    _avisar();
    try {
      final f = await _seletor.escolher(origem);
      if (f != null) {
        if (f.dataUrl.length > limiteDaFoto) {
          _erro =
              'A imagem passa de 2 MB. Tire a foto de novo, de mais longe, ou '
              'escolha outra.';
        } else {
          _foto = f;
        }
      }
    } on FotoIndisponivel catch (e) {
      _erro = e.mensagem;
    } on Object {
      _erro = 'Não foi possível pegar a foto. Tente de novo.';
    } finally {
      _lendoFoto = false;
    }
    _avisar();
  }

  void removerFoto() {
    _foto = null;
    _avisar();
  }

  /// Envia a confirmação. [pesoTexto] e [observacoes] são os campos livres;
  /// peso preenchido que não seja número válido barra o envio.
  Future<bool> confirmar({
    String pesoTexto = '',
    String observacoes = '',
  }) async {
    final f = _foto;
    if (f == null || _enviando) return false;
    final peso = pesoTexto.trim().isEmpty ? null : pesoDigitado(pesoTexto);
    if (pesoTexto.trim().isNotEmpty && peso == null) {
      _erro = 'Informe o peso em kg só com números, por exemplo 1.184 ou 2,5.';
      _avisar();
      return false;
    }
    _enviando = true;
    _erro = null;
    _avisar();
    try {
      await _compras.finalizarCompra(
        oferta.id,
        quantidadeRealKg: peso,
        observacoes: observacoes.trim().isEmpty ? null : observacoes.trim(),
        fotos: [f.dataUrl],
      );
      _concluida = true;
      try {
        final r = await _compras.getTransacao(oferta.id);
        if (r is Map) {
          _transacao = TransacaoDaCompra.fromJson(r.cast<String, dynamic>());
        }
      } on Object {
        // A compra já está concluída; o resumo é um complemento.
      }
      return true;
    } on Object catch (e) {
      _erro = e is ApiException
          ? e.message
          : 'Não foi possível confirmar o recebimento. Tente de novo.';
      return false;
    } finally {
      _enviando = false;
      _avisar();
    }
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
