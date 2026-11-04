import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../data/logs.dart';
import 'consulta_admin.dart';

/// A linha do tempo de negócio de todos os usuários (cadastro, oferta,
/// negociação, compra, pagamento, frete, entrega, documentos, avaliação,
/// administração). A paginação é **por tempo**: cada página pede `ate` = o
/// instante do último item da anterior, e o mesmo segundo pode repetir, então
/// os eventos repetidos são descartados pela chave.
class ProcessosController extends ChangeNotifier {
  ProcessosController({
    required this._buscar,
    Map<String, Object?> filtros = const {},
    this.limite = 100,
    DateTime Function()? agora,
  }) : _filtros = Map.of(filtros),
       _agora = agora ?? DateTime.now;

  final Future<dynamic> Function(Map<String, Object?> filtros) _buscar;
  final DateTime Function() _agora;
  final int limite;

  Map<String, Object?> _filtros;
  EstadoDaConsulta _estado = EstadoDaConsulta.carregando;
  String? _erro;
  String? _erroDaAtualizacao;
  String? _erroAoCarregarMais;
  final List<PaginaDeProcessos> _paginas = [];
  bool _carregandoMais = false;
  DateTime? _atualizadoEm;
  int _sequencia = 0;
  bool _descartado = false;

  Map<String, Object?> get filtros => Map.unmodifiable(_filtros);
  EstadoDaConsulta get estado => _estado;
  String? get erro => _erro;
  String? get erroDaAtualizacao => _erroDaAtualizacao;
  String? get erroAoCarregarMais => _erroAoCarregarMais;
  bool get carregandoMais => _carregandoMais;
  DateTime? get atualizadoEm => _atualizadoEm;
  bool get semAcesso => _estado == EstadoDaConsulta.semAcesso;

  List<EventoDeProcesso> get itens => PaginaDeProcessos.unir(_paginas);

  /// A página seguinte, mais antiga, existe.
  String? get proximoAte => _paginas.isEmpty ? null : _paginas.last.proximoAte;
  bool get temMais => proximoAte != null;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Future<void> aplicar(Map<String, Object?> filtros) {
    _filtros = Map.of(filtros);
    return carregar();
  }

  Future<void> carregar({bool silencioso = false}) async {
    if (_descartado || (semAcesso && silencioso)) return;
    final minha = ++_sequencia;
    _carregandoMais = false;
    _erroAoCarregarMais = null;
    if (!silencioso || _paginas.isEmpty) {
      _estado = EstadoDaConsulta.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final pagina = PaginaDeProcessos.fromJson(
        await _buscar({..._filtros, 'limite': limite}),
      );
      if (_descartado || minha != _sequencia) return;
      _paginas
        ..clear()
        ..add(pagina);
      _estado = EstadoDaConsulta.pronto;
      _erro = null;
      _erroDaAtualizacao = null;
      _atualizadoEm = _agora();
    } on Object catch (e) {
      if (_descartado || minha != _sequencia) return;
      _falhou(e, silencioso);
    }
    _avisar();
  }

  /// A atualização automática: só quando a lista é a primeira página.
  Future<void> atualizarSeguro() async {
    if (_paginas.length > 1 || _carregandoMais) return;
    await carregar(silencioso: true);
  }

  Future<void> carregarMais() async {
    final ate = proximoAte;
    if (_descartado || _carregandoMais || ate == null) return;
    final minha = _sequencia;
    _carregandoMais = true;
    _erroAoCarregarMais = null;
    _avisar();
    try {
      final pagina = PaginaDeProcessos.fromJson(
        await _buscar({..._filtros, 'limite': limite, 'ate': ate}),
      );
      if (_descartado || minha != _sequencia) return;
      _paginas.add(pagina);
    } on Object catch (e) {
      if (_descartado || minha != _sequencia) return;
      if (recusadoPeloServidor(e)) {
        _falhou(e, false);
      } else {
        _erroAoCarregarMais = e is ApiException && e.message.isNotEmpty
            ? e.message
            : 'Não foi possível carregar os mais antigos. Tente novamente.';
      }
    } finally {
      if (!_descartado && minha == _sequencia) _carregandoMais = false;
    }
    _avisar();
  }

  void _falhou(Object e, bool silencioso) {
    if (recusadoPeloServidor(e)) {
      _paginas.clear();
      _estado = EstadoDaConsulta.semAcesso;
      _erro = 'Sem acesso ao painel de administração.';
      _erroDaAtualizacao = null;
      return;
    }
    final mensagem = e is ApiException && e.message.isNotEmpty
        ? e.message
        : 'Não foi possível carregar a linha do tempo. Tente novamente.';
    if (silencioso && _paginas.isNotEmpty) {
      _erroDaAtualizacao = mensagem;
      return;
    }
    _paginas.clear();
    _estado = EstadoDaConsulta.erro;
    _erro = mensagem;
    _erroDaAtualizacao = null;
  }

  @override
  void dispose() {
    _descartado = true;
    _paginas.clear();
    super.dispose();
  }
}
