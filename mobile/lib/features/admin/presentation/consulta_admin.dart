import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../data/pagina.dart';

/// Em que pé está uma consulta ao painel de administração.
///
/// [semAcesso] é o estado de uma conta sem o papel `admin` (ou que o perdeu): o
/// servidor recusou com 403. Esconder a tela não é controle de acesso, quem
/// manda é o servidor, e o app só mostra o que ele recusou.
enum EstadoDaConsulta { carregando, pronto, erro, semAcesso }

/// O servidor recusou por falta de permissão.
bool recusadoPeloServidor(Object erro) =>
    erro is ApiException && erro.statusCode == 403;

String _mensagem(Object erro, String padrao) =>
    erro is ApiException && erro.message.isNotEmpty ? erro.message : padrao;

/// Uma leitura única do painel (a Torre, a Saúde, um pedido), que a tela
/// atualiza de tempos em tempos. **Não guarda nada fora da memória**: quando a
/// tela some (ou a pessoa sai), os dados somem junto.
class ConsultaAdmin<T> extends ChangeNotifier {
  ConsultaAdmin({
    required this._buscar,
    required this._ler,
    DateTime Function()? agora,
    this.mensagemDeErro = 'Não foi possível carregar. Tente novamente.',
  }) : _agora = agora ?? DateTime.now;

  final Future<dynamic> Function() _buscar;
  final T Function(Object? json) _ler;
  final DateTime Function() _agora;
  final String mensagemDeErro;

  EstadoDaConsulta _estado = EstadoDaConsulta.carregando;
  T? _dados;
  String? _erro;
  String? _erroDaAtualizacao;
  DateTime? _atualizadoEm;
  int _sequencia = 0;
  bool _descartado = false;

  EstadoDaConsulta get estado => _estado;
  T? get dados => _dados;

  /// O erro que deixou a tela sem nada para mostrar.
  String? get erro => _erro;

  /// A falha de uma atualização automática: os dados antigos ficam à vista, e
  /// a tela avisa que não estão em dia.
  String? get erroDaAtualizacao => _erroDaAtualizacao;

  /// Quando a última leitura deu certo.
  DateTime? get atualizadoEm => _atualizadoEm;

  bool get semAcesso => _estado == EstadoDaConsulta.semAcesso;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Lê de novo. [silencioso] (a atualização automática) mantém a tela como
  /// está enquanto espera e, se falhar, mantém os dados que já tinha.
  Future<void> carregar({bool silencioso = false}) async {
    if (_descartado || (semAcesso && silencioso)) return;
    final minha = ++_sequencia;
    if (!silencioso || _dados == null) {
      _estado = EstadoDaConsulta.carregando;
      _erro = null;
      _avisar();
    }
    Object? json;
    try {
      json = await _buscar();
    } on Object catch (e) {
      if (_descartado || minha != _sequencia) return;
      _falhou(e, silencioso);
      _avisar();
      return;
    }
    if (_descartado || minha != _sequencia) return;
    try {
      _dados = _ler(json);
    } on Object {
      _falhou(
        const FormatException('resposta'),
        silencioso,
        padrao:
            'O servidor respondeu num formato que o aplicativo não entende.',
      );
      _avisar();
      return;
    }
    _estado = EstadoDaConsulta.pronto;
    _erro = null;
    _erroDaAtualizacao = null;
    _atualizadoEm = _agora();
    _avisar();
  }

  void _falhou(Object e, bool silencioso, {String? padrao}) {
    if (recusadoPeloServidor(e)) {
      // Sem acesso não sobra dado de administração na memória.
      _dados = null;
      _estado = EstadoDaConsulta.semAcesso;
      _erro = _mensagem(e, 'Sem acesso ao painel de administração.');
      _erroDaAtualizacao = null;
      return;
    }
    final mensagem = _mensagem(e, padrao ?? mensagemDeErro);
    if (silencioso && _dados != null) {
      _erroDaAtualizacao = mensagem;
      return;
    }
    _dados = null;
    _estado = EstadoDaConsulta.erro;
    _erro = mensagem;
    _erroDaAtualizacao = null;
  }

  @override
  void dispose() {
    _descartado = true;
    _dados = null;
    super.dispose();
  }
}

/// Uma lista paginada do painel (pedidos, contas, logs), com filtros. Mostra
/// "carregar mais" em vez de números de página, que é como se rola no celular.
///
/// A atualização automática só recarrega a primeira página, e só se a pessoa
/// ainda não desceu além dela: refazer páginas já lidas faria a lista pular.
class ListaAdminController<T> extends ChangeNotifier {
  ListaAdminController({
    required this._buscar,
    required this._ler,
    Map<String, Object?> filtros = const {},
    this.tamanho = 25,
    DateTime Function()? agora,
  }) : _filtros = Map.of(filtros),
       _agora = agora ?? DateTime.now;

  final Future<dynamic> Function(Map<String, Object?> filtros) _buscar;
  final PaginaAdmin<T> Function(Object? json) _ler;
  final DateTime Function() _agora;
  final int tamanho;

  Map<String, Object?> _filtros;
  EstadoDaConsulta _estado = EstadoDaConsulta.carregando;
  String? _erro;
  String? _erroDaAtualizacao;
  String? _erroAoCarregarMais;
  List<T> _itens = const [];
  PaginaAdmin<T>? _ultima;
  int _paginas = 0;
  bool _carregandoMais = false;
  DateTime? _atualizadoEm;
  int _sequencia = 0;
  bool _descartado = false;

  Map<String, Object?> get filtros => Map.unmodifiable(_filtros);
  EstadoDaConsulta get estado => _estado;
  String? get erro => _erro;
  String? get erroDaAtualizacao => _erroDaAtualizacao;
  String? get erroAoCarregarMais => _erroAoCarregarMais;
  List<T> get itens => _itens;
  int get total => _ultima?.total ?? 0;
  bool get disponivel => _ultima?.disponivel ?? true;
  String? get motivo => _ultima?.motivo;
  Map<String, int> get fichas => _ultima?.fichas ?? const {};
  Map<String, dynamic> get bruto => _ultima?.bruto ?? const {};
  bool get carregandoMais => _carregandoMais;
  DateTime? get atualizadoEm => _atualizadoEm;
  bool get semAcesso => _estado == EstadoDaConsulta.semAcesso;

  /// Há mais itens no servidor do que na tela.
  bool get temMais => disponivel && _itens.length < total;

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  Map<String, Object?> _comPagina(int pagina) => {
    ..._filtros,
    'pagina': pagina,
    'tamanho': tamanho,
  };

  /// Troca os filtros e lê a primeira página.
  Future<void> aplicar(Map<String, Object?> filtros) {
    _filtros = Map.of(filtros);
    return carregar();
  }

  /// Lê a primeira página de novo (puxar para baixo, tentar de novo).
  Future<void> carregar({bool silencioso = false}) async {
    if (_descartado || (semAcesso && silencioso)) return;
    final minha = ++_sequencia;
    _carregandoMais = false;
    _erroAoCarregarMais = null;
    if (!silencioso || _ultima == null) {
      _estado = EstadoDaConsulta.carregando;
      _erro = null;
      _avisar();
    }
    PaginaAdmin<T> pagina;
    try {
      pagina = _ler(await _buscar(_comPagina(1)));
    } on Object catch (e) {
      if (_descartado || minha != _sequencia) return;
      _falhou(e, silencioso);
      _avisar();
      return;
    }
    if (_descartado || minha != _sequencia) return;
    _ultima = pagina;
    _itens = pagina.itens;
    _paginas = 1;
    _estado = EstadoDaConsulta.pronto;
    _erro = null;
    _erroDaAtualizacao = null;
    _atualizadoEm = _agora();
    _avisar();
  }

  /// A atualização automática: só quando a lista ainda é a primeira página.
  Future<void> atualizarSeguro() async {
    if (_paginas > 1 || _carregandoMais) return;
    await carregar(silencioso: true);
  }

  Future<void> carregarMais() async {
    if (_descartado || _carregandoMais || !temMais) return;
    final minha = _sequencia;
    _carregandoMais = true;
    _erroAoCarregarMais = null;
    _avisar();
    try {
      final pagina = _ler(await _buscar(_comPagina(_paginas + 1)));
      if (_descartado || minha != _sequencia) return;
      _ultima = pagina;
      _itens = [..._itens, ...pagina.itens];
      _paginas++;
    } on Object catch (e) {
      if (_descartado || minha != _sequencia) return;
      if (recusadoPeloServidor(e)) {
        _falhou(e, false);
      } else {
        _erroAoCarregarMais = _mensagem(
          e,
          'Não foi possível carregar mais. Tente novamente.',
        );
      }
    } finally {
      if (!_descartado && minha == _sequencia) _carregandoMais = false;
    }
    _avisar();
  }

  void _falhou(Object e, bool silencioso) {
    if (recusadoPeloServidor(e)) {
      _itens = const [];
      _ultima = null;
      _paginas = 0;
      _estado = EstadoDaConsulta.semAcesso;
      _erro = _mensagem(e, 'Sem acesso ao painel de administração.');
      _erroDaAtualizacao = null;
      return;
    }
    final mensagem = _mensagem(
      e,
      'Não foi possível carregar a lista. Tente novamente.',
    );
    if (silencioso && _ultima != null) {
      _erroDaAtualizacao = mensagem;
      return;
    }
    _itens = const [];
    _ultima = null;
    _paginas = 0;
    _estado = EstadoDaConsulta.erro;
    _erro = mensagem;
    _erroDaAtualizacao = null;
  }

  @override
  void dispose() {
    _descartado = true;
    _itens = const [];
    _ultima = null;
    super.dispose();
  }
}
