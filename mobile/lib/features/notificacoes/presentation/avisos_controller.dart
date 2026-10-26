import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/notificacoes_api.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/aviso.dart';

/// A central de notificações da pessoa (tela 10.1): os avisos, quantos não
/// foram lidos e a chegada de aviso novo enquanto o aplicativo está aberto.
///
/// **Não há push** (o servidor não tem FCM nem APNs): o aplicativo consulta
/// `GET /notificacoes` a cada [aCada] enquanto está à frente, como a web faz a
/// cada 10 s, e só então. Quem aparece depois da primeira leitura e ainda não
/// foi lido é "novo": [aoChegar] recebe esses avisos (o banner do shell). A
/// primeira leitura só marca o que já existia, para a pessoa não ser recebida
/// com um banner por aviso antigo.
///
/// O servidor só sabe marcar **todos** como lidos (`PATCH /notificacoes/mark-read`),
/// então é o que o app oferece; não há "marcar este".
class AvisosController extends ChangeNotifier {
  AvisosController({
    required this._api,
    DateTime Function()? agora,
    this.aCada = const Duration(seconds: 20),
    this.aoChegar,
  }) : _agora = agora ?? DateTime.now;

  final NotificacoesApi _api;
  final DateTime Function() _agora;

  /// De quanto em quanto tempo consulta, com o aplicativo à frente; `null`
  /// desliga a consulta automática (testes).
  final Duration? aCada;

  /// Chamado com os avisos não lidos que apareceram desde a última leitura, do
  /// mais antigo para o mais novo.
  void Function(List<Aviso> novos)? aoChegar;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Aviso> _avisos = const [];
  int _naoLidas = 0;
  DateTime? _atualizadoEm;
  final Set<int> _vistos = {};
  bool _primeiraLeituraFeita = false;
  bool _lendo = false;
  bool _marcando = false;
  String? _erroDeAcao;
  Timer? _timer;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Aviso> get avisos => _avisos;

  /// Quantos avisos não foram lidos (o número do servidor, de todos eles).
  int get naoLidas => _naoLidas;
  DateTime? get atualizadoEm => _atualizadoEm;
  bool get marcando => _marcando;
  String? get erroDeAcao => _erroDeAcao;
  DateTime get agora => _agora();

  /// A lista chegou cheia: o servidor só devolve os 50 mais recentes.
  bool get comLimite => _avisos.length >= 50;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Liga a consulta automática (e lê agora). Quem chama é o shell, quando o
  /// aplicativo está à frente.
  void retomar() {
    if (_descartado) return;
    _timer?.cancel();
    unawaited(carregar(silencioso: true));
    final intervalo = aCada;
    if (intervalo != null) {
      _timer = Timer.periodic(intervalo, (_) {
        unawaited(carregar(silencioso: true));
      });
    }
  }

  /// Desliga a consulta automática (aplicativo em segundo plano).
  void pausar() {
    _timer?.cancel();
    _timer = null;
  }

  /// Lê os avisos. [silencioso] não troca a tela por "carregando" e, se falhar,
  /// mantém o que já estava.
  Future<void> carregar({bool silencioso = false}) async {
    if (_lendo || _descartado) return;
    _lendo = true;
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      if (_estado != EstadoDaLista.carregando || _erro != null) {
        _estado = EstadoDaLista.carregando;
        _erro = null;
        _avisar();
      }
    }
    try {
      final lista = ListaDeAvisos.tentar(await _api.getNotificacoes());
      if (_descartado) return;
      if (lista == null) {
        throw const ApiException('Resposta inesperada da lista de avisos.');
      }
      final novos = _primeiraLeituraFeita
          ? [
              for (final a in lista.avisos)
                if (!a.lida && !_vistos.contains(a.id)) a,
            ]
          : const <Aviso>[];
      _vistos.addAll(lista.avisos.map((a) => a.id));
      _primeiraLeituraFeita = true;
      _avisos = lista.avisos;
      _naoLidas = lista.naoLidas;
      _estado = EstadoDaLista.pronto;
      _erro = null;
      _atualizadoEm = _agora();
      _avisar();
      if (novos.isNotEmpty) {
        novos.sort((a, b) => a.criadoEm.compareTo(b.criadoEm));
        aoChegar?.call(novos);
      }
    } on Object catch (e) {
      if (_descartado) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = e is ApiException
          ? e.message
          : 'Não foi possível carregar as notificações. Tente novamente.';
      _estado = EstadoDaLista.erro;
      _avisar();
    } finally {
      _lendo = false;
    }
  }

  /// Marca **todos** os avisos como lidos. Mostra já, desfaz se o servidor
  /// recusar. `true` se deu certo.
  Future<bool> marcarLidas() async {
    if (_marcando || _naoLidas == 0) return false;
    _marcando = true;
    _erroDeAcao = null;
    final antes = (_avisos, _naoLidas);
    _avisos = [for (final a in _avisos) a.lida ? a : a.comoLida()];
    _naoLidas = 0;
    _avisar();
    var deu = false;
    try {
      await _api.marcarComoLida();
      deu = true;
    } on Object catch (e) {
      _avisos = antes.$1;
      _naoLidas = antes.$2;
      _erroDeAcao = e is ApiException && e.message.isNotEmpty
          ? e.message
          : 'Não foi possível marcar as notificações como lidas.';
    }
    _marcando = false;
    _avisar();
    return deu;
  }

  @override
  void dispose() {
    _descartado = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// Entrega a central do shell às abas (a aba Mais mostra o número de não
/// lidas). As telas empurradas por cima do shell recebem o controlador pelo
/// construtor.
class AvisosDoShell extends InheritedNotifier<AvisosController> {
  const AvisosDoShell({
    super.key,
    required AvisosController controller,
    required super.child,
  }) : super(notifier: controller);

  static AvisosController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AvisosDoShell>()?.notifier;
}
