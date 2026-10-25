import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/api/endpoints/pagamentos_api.dart';
import '../../mapa/data/oferta.dart';
import '../data/etapa_compra.dart';
import '../data/pagamento.dart';
import '../data/proposta.dart';

enum EstadoDaLista { carregando, pronto, erro }

/// As compras e as propostas da pessoa.
///
/// **As compras são derivadas da lista de coletas**: o servidor não tem uma
/// rota "minhas compras" (a de `ComprasApi` era um placeholder), então o app lê
/// `GET /coletas` e fica com as que têm a pessoa como comprador, em qualquer
/// estado. O filtro é do app; a regra de quem vê o quê continua no servidor.
///
/// Quem já pagou só se sabe pela cobrança (`GET /pagamentos/:coletaId`), então
/// as compras na etapa de pagamento têm a cobrança consultada à parte. Sem
/// resposta, a compra continua pedindo o pagamento: é o lado seguro.
class MinhasComprasController extends ChangeNotifier {
  MinhasComprasController({
    required this.usuarioId,
    required this._coletas,
    required this._compras,
    required this._pagamentos,
  });

  final int usuarioId;
  final ColetasApi _coletas;
  final ComprasApi _compras;
  final PagamentosApi _pagamentos;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Oferta> _todas = const [];
  List<Proposta> _propostas = const [];
  String? _erroPropostas;
  bool _propostasCarregadas = false;
  FiltroDeCompras _filtro = FiltroDeCompras.todas;
  final Map<int, Pagamento> _cobrancas = {};
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Oferta> get todas => _todas;
  List<Proposta> get propostas => _propostas;
  String? get erroPropostas => _erroPropostas;
  bool get propostasCarregadas => _propostasCarregadas;
  FiltroDeCompras get filtro => _filtro;

  /// As compras do filtro, das mais recentes para as mais antigas.
  List<Oferta> get visiveis =>
      _todas.where(_filtro.aceita).toList(growable: false);

  /// A cobrança mais recente de uma compra na etapa de pagamento, se já se sabe.
  Pagamento? cobrancaDe(int coletaId) => _cobrancas[coletaId];

  /// A compra já foi paga (o valor está em custódia ou foi liberado).
  bool pago(Oferta o) => switch (_cobrancas[o.id]?.situacao) {
    SituacaoPagamento.emCustodia || SituacaoPagamento.liberado => true,
    _ => false,
  };

  /// A compra está pedindo algo da pessoa agora. Paga e esperando o transporte
  /// não pede nada.
  bool pedeAcao(Oferta o) {
    final etapa = etapaDaCompra(o);
    return etapa.pedeAcao && !(etapa == EtapaCompra.pagamento && pago(o));
  }

  /// Quantas compras estão pedindo uma ação da pessoa (o selo da aba).
  int get pedemAcao => _todas.where(pedeAcao).length;

  /// Propostas que ainda esperam resposta (o contador da aba interna).
  int get propostasEmAberto => _propostas
      .where(
        (p) =>
            p.status == StatusProposta.pendente ||
            p.status == StatusProposta.contraProposta,
      )
      .length;

  void escolherFiltro(FiltroDeCompras f) {
    _filtro = f;
    notifyListeners();
  }

  /// Carrega a lista. [silencioso] recarrega sem trocar a tela por "carregando"
  /// e, se falhar, mantém o que já estava (a atualização automática e o puxar
  /// para atualizar).
  Future<void> carregar({bool silencioso = false}) async {
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      notifyListeners();
    }
    try {
      final resposta = await _coletas.getColetas(limit: 100);
      final lista = switch (resposta) {
        {'data': final List<dynamic> d} => d,
        final List<dynamic> d => d,
        _ => throw const ApiException(
          'Resposta inesperada da lista de compras.',
        ),
      };
      final compras = <Oferta>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          final o = Oferta.fromJson(item.cast<String, dynamic>());
          if (o.compradorId == usuarioId) compras.add(o);
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      compras.sort((a, b) {
        final da = a.atualizadoEm ?? a.criadoEm ?? DateTime(1970);
        final db = b.atualizadoEm ?? b.criadoEm ?? DateTime(1970);
        return db.compareTo(da);
      });
      if (_descartado) return;
      _todas = compras;
      _estado = EstadoDaLista.pronto;
      _erro = null;
    } on ApiException catch (e) {
      if (_descartado) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = e.message;
      _estado = EstadoDaLista.erro;
    } on Object {
      if (_descartado) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = 'Não foi possível carregar as compras. Tente novamente.';
      _estado = EstadoDaLista.erro;
    }
    notifyListeners();
    if (_estado == EstadoDaLista.pronto) await _carregarCobrancas();
  }

  Future<void> _carregarCobrancas() async {
    final alvo = _todas.where((o) => etapaDaCompra(o) == EtapaCompra.pagamento);
    await Future.wait([
      for (final o in alvo)
        () async {
          try {
            final r = await _pagamentos.statusPagamento(o.id);
            if (r is Map) {
              _cobrancas[o.id] = Pagamento.fromJson(r.cast<String, dynamic>());
            } else {
              _cobrancas.remove(o.id);
            }
          } on Object {
            // Sem a cobrança, a compra segue pedindo o pagamento.
          }
        }(),
    ]);
    if (!_descartado) notifyListeners();
  }

  Future<void> carregarPropostas() async {
    try {
      final resposta = await _compras.minhasPropostas();
      final lista = switch (resposta) {
        {'data': final List<dynamic> d} => d,
        final List<dynamic> d => d,
        _ => const <dynamic>[],
      };
      if (_descartado) return;
      final lidas = <Proposta>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          lidas.add(Proposta.fromJson(item.cast<String, dynamic>()));
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      _propostas = lidas;
      _erroPropostas = null;
      _propostasCarregadas = true;
    } on ApiException catch (e) {
      if (_descartado) return;
      _erroPropostas = e.message;
    } on Object {
      if (_descartado) return;
      _erroPropostas = 'Não foi possível carregar as propostas.';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
