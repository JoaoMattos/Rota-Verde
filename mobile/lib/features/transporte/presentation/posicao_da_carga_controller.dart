import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/posicao_api.dart';
import '../data/posicao_da_carga.dart';

/// Onde a carga está, para o comprador: consulta `GET /posicao/:coletaId` de
/// tempos em tempos enquanto a tela está aberta.
///
/// Se uma consulta falha, **fica a última posição lida** com [erro] preenchido,
/// para a tela dizer que não conseguiu atualizar em vez de sumir com o ponto ou
/// fingir que ele está em dia.
class PosicaoDaCargaController extends ChangeNotifier {
  PosicaoDaCargaController({
    required this._api,
    required this.coletaId,
    this.intervalo = const Duration(seconds: 15),
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  final PosicaoApi _api;
  final int coletaId;
  final Duration intervalo;
  final DateTime Function() _agora;

  PosicaoDaCarga? _posicao;
  String? _erro;
  bool _lendo = false;
  bool _jaLeu = false;
  bool _descartado = false;
  Timer? _timer;

  /// A última posição lida (ou "não está compartilhando"); `null` antes da
  /// primeira resposta.
  PosicaoDaCarga? get posicao => _posicao;

  /// Por que a última consulta falhou; some quando uma consulta dá certo.
  String? get erro => _erro;

  /// Ainda não houve nenhuma resposta nem erro.
  bool get carregando => !_jaLeu && _erro == null;

  DateTime get agora => _agora();

  void iniciar() {
    unawaited(atualizar());
    _timer ??= Timer.periodic(intervalo, (_) => unawaited(atualizar()));
  }

  Future<void> atualizar() async {
    if (_lendo || _descartado) return;
    _lendo = true;
    try {
      final lida = PosicaoDaCarga.tentar(await _api.consultar(coletaId));
      if (_descartado) return;
      if (lida == null) {
        _erro = 'A resposta do servidor não pôde ser lida.';
      } else {
        _posicao = lida;
        _erro = null;
        _jaLeu = true;
      }
    } on UnauthorizedException {
      // A sessão acabou: a casca vai embora sozinha.
      return;
    } on NetworkException {
      if (_descartado) return;
      _erro = 'Sem conexão para ver a posição agora.';
    } on ApiException catch (e) {
      if (_descartado) return;
      _erro = switch (e.statusCode) {
        403 => 'Só o comprador e a transportadora desta carga veem a posição.',
        404 => 'A posição da carga não está disponível no servidor.',
        _ => 'Não foi possível ver a posição agora.',
      };
    } on Object {
      if (_descartado) return;
      _erro = 'Não foi possível ver a posição agora.';
    } finally {
      _lendo = false;
    }
    if (!_descartado) notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
