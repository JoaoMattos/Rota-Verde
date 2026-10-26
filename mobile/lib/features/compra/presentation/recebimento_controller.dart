import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/fila/fila_de_acoes.dart';
import '../../../core/format/quantidade.dart';
import '../../mapa/data/oferta.dart';
import '../data/transacao.dart';

/// Confirmar o recebimento (`PATCH /compras/:id/finalizar-entrega`).
///
/// É o ato que **solta o dinheiro da custódia** para o vendedor, por isso o
/// servidor exige uma foto do material: sem prova, vira palavra contra
/// palavra. O peso real e as observações são opcionais.
///
/// Sem conexão, a confirmação **não se perde**: com a [fila] ela é guardada no
/// aparelho e enviada quando o servidor voltar a responder. Enquanto isso o
/// pagamento **continua em custódia**, e a tela diz isso (a confirmação só vale
/// quando chega ao servidor).
class RecebimentoController extends ChangeNotifier {
  RecebimentoController({
    required this.oferta,
    required this._compras,
    required this._seletor,
    this._fila,
  }) {
    final fila = _fila;
    if (fila != null) {
      fila.addListener(_avisar);
      _concluidasNaFila = fila.concluidas.listen(_aoConcluirNaFila);
    }
  }

  /// O servidor recusa imagem acima de 2 MB (contados no texto do data URL).
  static const limiteDaFoto = 2 * 1024 * 1024;

  final Oferta oferta;
  final ComprasApi _compras;
  final SeletorDeFoto _seletor;
  final FilaDeAcoes? _fila;

  FotoEscolhida? _foto;
  bool _lendoFoto = false;
  bool _enviando = false;
  String? _erro;

  /// O texto do erro que veio de uma permissão negada (câmera ou galeria).
  String? _erroDePermissao;
  bool _concluida = false;
  TransacaoDaCompra? _transacao;
  bool _descartado = false;
  StreamSubscription<AcaoNaFila>? _concluidasNaFila;

  FotoEscolhida? get foto => _foto;
  bool get lendoFoto => _lendoFoto;
  bool get enviando => _enviando;
  String? get erro => _erro;

  /// O erro mostrado é a permissão da câmera ou da galeria negada: só a pessoa
  /// a liga de novo, nos ajustes do aparelho.
  bool get precisaDosAjustes => _erro != null && _erro == _erroDePermissao;

  /// A confirmação está guardada na fila, esperando a conexão (ou já foi para
  /// o servidor, que a está processando). **Não é "concluída"**: o pagamento
  /// só é liberado ao vendedor quando ela chega ao servidor.
  bool get naFila =>
      !_concluida &&
      (_fila?.temPendente(oferta.id, TipoDeAcao.confirmarRecebimento) ?? false);

  /// O servidor recusou a confirmação que estava na fila: o motivo, ou `null`.
  String? get recusaDaFila {
    if (_concluida) return null;
    final falhas = _fila
        ?.daColeta(oferta.id, tipo: TipoDeAcao.confirmarRecebimento)
        .where((a) => a.estado == EstadoDaAcao.falhou);
    return falhas == null || falhas.isEmpty ? null : falhas.first.motivo;
  }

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
      _erroDePermissao = e.permissaoNegada ? e.mensagem : null;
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
    final obs = observacoes.trim().isEmpty ? null : observacoes.trim();
    // O código da ação vai já nesta primeira tentativa: se a resposta se
    // perder, a fila reenvia com o mesmo código.
    final codigo = _fila?.novoCodigo();
    try {
      await _compras.finalizarCompra(
        oferta.id,
        quantidadeRealKg: peso,
        observacoes: obs,
        fotos: [f.dataUrl],
        chaveUnica: codigo,
      );
      _concluida = true;
      await _lerFechamento();
      return true;
    } on NetworkException catch (e) {
      // O servidor não respondeu: pode ter executado ou não. A confirmação vai
      // para a fila com um código único, e o reenvio não duplica a liberação.
      final fila = _fila;
      if (fila == null) {
        _erro = e.message;
        return false;
      }
      try {
        await fila.enfileirar(
          tipo: TipoDeAcao.confirmarRecebimento,
          coletaId: oferta.id,
          titulo: 'Confirmar recebimento',
          detalhe: '${oferta.titulo} · com foto',
          metodo: 'PATCH',
          caminho: 'compras/${oferta.id}/finalizar-entrega',
          corpo: {
            'quantidadeRealKg': ?peso,
            'observacoes': ?obs,
            'fotos': [f.dataUrl],
          },
          codigo: codigo,
        );
      } on FilaIndisponivel catch (indisponivel) {
        _erro =
            '${e.message} E não foi possível guardar a confirmação neste '
            'aparelho: ${indisponivel.mensagem}';
      }
      return false;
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

  Future<void> _lerFechamento() async {
    try {
      final r = await _compras.getTransacao(oferta.id);
      if (r is Map) {
        _transacao = TransacaoDaCompra.fromJson(r.cast<String, dynamic>());
      }
    } on Object {
      // A compra já está concluída; o resumo é um complemento.
    }
  }

  /// A confirmação que estava na fila chegou ao servidor com a folha aberta:
  /// agora sim a compra está concluída.
  void _aoConcluirNaFila(AcaoNaFila a) {
    if (a.coletaId != oferta.id || a.tipo != TipoDeAcao.confirmarRecebimento) {
      return;
    }
    _concluida = true;
    _avisar();
    unawaited(
      _lerFechamento().then((_) {
        if (!_descartado) _avisar();
      }),
    );
  }

  @override
  void dispose() {
    _descartado = true;
    _fila?.removeListener(_avisar);
    unawaited(_concluidasNaFila?.cancel());
    super.dispose();
  }
}
