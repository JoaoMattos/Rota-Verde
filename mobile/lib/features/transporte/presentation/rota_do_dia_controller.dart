import 'package:flutter/foundation.dart';

import '../../../core/api/endpoints/rota_api.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/frete.dart' show mensagemDeTransporte;
import '../data/rota_do_dia.dart';

/// A Minha Rota (RF40): as paradas de um dia, na ordem em que fazê-las, como o
/// servidor as montou (`GET /rota/minha?dia=`).
///
/// O dia começa em hoje (o de São Paulo, que é o do servidor) e anda para
/// trás e para a frente. Trocar de dia no meio de uma leitura descarta a
/// resposta atrasada do dia anterior: a tela mostra sempre o dia escolhido.
class RotaDoDiaController extends ChangeNotifier {
  RotaDoDiaController({required this._rota, DateTime Function()? agora})
    : _agora = agora ?? DateTime.now {
    _dia = hoje;
  }

  final RotaApi _rota;
  final DateTime Function() _agora;

  late DateTime _dia;
  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  RotaDoDia? _rotaDoDia;
  int _pedido = 0;
  bool _descartado = false;

  /// O dia que a tela mostra (só a data).
  DateTime get dia => _dia;

  /// Hoje em São Paulo.
  DateTime get hoje => hojeEmSaoPaulo(_agora());

  bool get ehHoje => _dia == hoje;
  EstadoDaLista get estado => _estado;
  String? get erro => _erro;

  /// A rota lida, do dia escolhido.
  RotaDoDia? get rota => _rotaDoDia;
  List<ParadaDoDia> get paradas => _rotaDoDia?.paradas ?? const [];

  /// "Hoje", "Amanhã", "Ontem" ou "qui 03/12".
  String get rotulo => rotuloDoDia(_dia, hoje);

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Lê as paradas do dia escolhido. [silencioso] não troca a tela por
  /// "carregando" e, se falhar, mantém o que já estava (a atualização
  /// automática e o puxar para atualizar).
  Future<void> carregar({bool silencioso = false}) async {
    final pedido = ++_pedido;
    final dia = _dia;
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final r = await _rota.minha(dia: dia);
      if (_descartado || pedido != _pedido) return;
      if (r is! Map) {
        throw const FormatException('Resposta inesperada da rota.');
      }
      _rotaDoDia = RotaDoDia.fromJson(r.cast<String, dynamic>(), pedido: dia);
      _estado = EstadoDaLista.pronto;
      _erro = null;
    } on Object catch (e) {
      if (_descartado || pedido != _pedido) return;
      if (silencioso && _estado == EstadoDaLista.pronto) return;
      _erro = mensagemDeTransporte(
        e,
        'Não foi possível carregar a rota do dia. Tente novamente.',
      );
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  /// Mostra outro dia (só a data vale) e lê as paradas dele.
  Future<void> irPara(DateTime dia) {
    final novo = DateTime(dia.year, dia.month, dia.day);
    if (novo == _dia && _estado == EstadoDaLista.pronto) {
      return Future.value();
    }
    _dia = novo;
    // As paradas do dia anterior não valem para o novo: some com elas.
    _rotaDoDia = null;
    return carregar();
  }

  Future<void> diaAnterior() =>
      irPara(DateTime(_dia.year, _dia.month, _dia.day - 1));

  Future<void> proximoDia() =>
      irPara(DateTime(_dia.year, _dia.month, _dia.day + 1));

  Future<void> voltarParaHoje() => irPara(hoje);

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
