import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/api/endpoints/pagamentos_api.dart';
import '../../mapa/data/oferta.dart';
import '../data/etapa_compra.dart';
import '../data/negociacao.dart';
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
///
/// As propostas trazem a contraproposta do vendedor (RF23): o comprador aceita,
/// recusa ou responde com outro valor, e aceitar o leva à escolha da data,
/// como quando o vendedor aceita uma proposta.
class MinhasComprasController extends ChangeNotifier {
  MinhasComprasController({
    required this.usuarioId,
    required this._coletas,
    required this._compras,
    required this._pagamentos,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  final int usuarioId;
  final ColetasApi _coletas;
  final ComprasApi _compras;
  final PagamentosApi _pagamentos;
  final DateTime Function() _agora;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Oferta> _todas = const [];
  List<Proposta> _propostas = const [];
  String? _erroPropostas;
  bool _propostasCarregadas = false;
  int _maxRodadas = Proposta.maximoDeRodadas;
  FiltroDeCompras _filtro = FiltroDeCompras.todas;
  final Map<int, Pagamento> _cobrancas = {};
  int? _agindoEm;
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Oferta> get todas => _todas;
  List<Proposta> get propostas => _propostas;
  String? get erroPropostas => _erroPropostas;
  bool get propostasCarregadas => _propostasCarregadas;
  FiltroDeCompras get filtro => _filtro;
  DateTime get agora => _agora();

  /// O limite de rodadas que a lista de propostas trouxe.
  int get maxRodadas => _maxRodadas;

  /// A contraproposta (por id) em que há uma ação em curso.
  int? get agindoEm => _agindoEm;

  /// O motivo da última resposta a uma contraproposta que falhou.
  String? get erroDeAcao => _erroDeAcao;

  /// A compra (a oferta reservada para a pessoa) de uma coleta, se a lista já
  /// a tem.
  Oferta? compraDa(int coletaId) {
    for (final o in _todas) {
      if (o.id == coletaId) return o;
    }
    return null;
  }

  /// Contrapropostas do vendedor esperando a resposta da pessoa.
  int get contrapropostasAResponder =>
      _propostas.where((p) => p.contrapropostaAberta(agora)).length;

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

  /// Quantas coisas estão pedindo uma ação da pessoa (o selo da aba): as
  /// compras e as contrapropostas do vendedor a responder.
  int get pedemAcao =>
      _todas.where(pedeAcao).length + contrapropostasAResponder;

  /// Propostas que ainda esperam resposta (o contador da aba interna): as da
  /// pessoa que o vendedor não respondeu e as que ele respondeu com outro
  /// valor, ainda sem resposta dela. Sem a contraproposta na lista (servidor
  /// de antes), uma proposta em contraproposta conta, como antes.
  int get propostasEmAberto => _propostas
      .where(
        (p) =>
            p.status == StatusProposta.pendente ||
            (p.status == StatusProposta.contraProposta &&
                (p.contraproposta == null || p.contrapropostaAberta(agora))),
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
      final max = maxRodadasDa(resposta);
      final lidas = <Proposta>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          lidas.add(
            Proposta.fromJson(item.cast<String, dynamic>(), maxRodadas: max),
          );
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      _maxRodadas = max;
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

  /// O histórico da negociação de uma proposta (as rodadas em ordem), ou
  /// `null` se não foi possível ler: é um complemento, e a folha diz que ele
  /// não está disponível.
  Future<HistoricoDaNegociacao?> carregarRodadas(int negociacaoId) async {
    try {
      final r = await _compras.rodadas(negociacaoId);
      if (r is Map) {
        return HistoricoDaNegociacao.fromJson(r.cast<String, dynamic>());
      }
    } on Object {
      // Sem o histórico, a folha mostra o que a lista deu.
    }
    return null;
  }

  /// Aceita a contraproposta do vendedor: a pessoa passa a ser a compradora,
  /// pelo valor dele, e segue para escolher a data (como quando o vendedor
  /// aceita uma proposta). Recarrega as compras e as propostas. Devolve `true`
  /// se deu certo; se falhar, o motivo fica em [erroDeAcao].
  Future<bool> aceitarContraproposta(Proposta p) => _responder(
    p,
    (id) => _compras.aceitarProposta(id),
    'Não foi possível aceitar a contraproposta.',
  );

  /// Recusa a contraproposta do vendedor.
  Future<bool> recusarContraproposta(Proposta p) => _responder(
    p,
    (id) => _compras.recusarProposta(id),
    'Não foi possível recusar a contraproposta.',
  );

  Future<bool> _responder(
    Proposta p,
    Future<dynamic> Function(int id) acao,
    String padrao,
  ) async {
    final contra = p.contraproposta;
    if (contra == null || _agindoEm != null) return false;
    _agindoEm = contra.id;
    _erroDeAcao = null;
    notifyListeners();
    try {
      await acao(contra.id);
      if (_descartado) return true;
      _agindoEm = null;
      await Future.wait([carregar(silencioso: true), carregarPropostas()]);
      return true;
    } on Object catch (e) {
      if (_descartado) return false;
      _agindoEm = null;
      _erroDeAcao = e is ApiException ? e.message : padrao;
      notifyListeners();
      // A contraproposta pode ter expirado ou sido respondida em outro
      // aparelho: a lista é relida para a tela mostrar o estado de agora.
      await carregarPropostas();
      return false;
    }
  }

  /// Limpa o motivo da última falha (ao abrir outra folha).
  void limparErroDeAcao() {
    if (_erroDeAcao == null) return;
    _erroDeAcao = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
