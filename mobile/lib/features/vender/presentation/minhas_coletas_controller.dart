import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/api/endpoints/pagamentos_api.dart';
import '../../compra/data/pagamento.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../mapa/data/oferta.dart';
import '../data/etapa_venda.dart';
import '../data/proposta_recebida.dart';

/// Os anúncios do vendedor e as propostas e compras que chegaram neles.
///
/// Os anúncios saem de `GET /coletas?gerador_id=<eu>`; o filtro final por dono
/// é repetido aqui (a rota é pública) e a regra de quem pode o quê continua no
/// servidor. Quem pagou se sabe só pela cobrança (`GET /pagamentos/:coletaId`),
/// consultada para os anúncios agendados: sem resposta, a entrega fica
/// bloqueada, que é o lado seguro (o servidor também a recusaria).
class MinhasColetasController extends ChangeNotifier {
  MinhasColetasController({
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
  List<PropostaRecebida> _propostas = const [];
  String? _erroPropostas;
  bool _propostasCarregadas = false;
  FiltroDeColetas _filtro = FiltroDeColetas.todas;
  final Set<int> _pagas = {};
  int? _agindoEm;
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<Oferta> get todas => _todas;
  List<PropostaRecebida> get propostas => _propostas;
  String? get erroPropostas => _erroPropostas;
  bool get propostasCarregadas => _propostasCarregadas;
  FiltroDeColetas get filtro => _filtro;

  /// O anúncio (por id da coleta ou da proposta) em que há uma ação em curso.
  int? get agindoEm => _agindoEm;

  /// O motivo da última ação que falhou (aceitar, recusar, iniciar entrega…).
  String? get erroDeAcao => _erroDeAcao;

  DateTime get agora => _agora();

  List<Oferta> get visiveis =>
      _todas.where(_filtro.aceita).toList(growable: false);

  Oferta? coletaPorId(int id) {
    for (final o in _todas) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// A cobrança do anúncio está em custódia ou já foi liberada.
  bool pago(Oferta o) => _pagas.contains(o.id);

  EtapaDaVenda etapa(Oferta o) => etapaDaVenda(o, pago: pago(o));

  /// Propostas de preço ainda em aberto (e dentro do prazo) num anúncio.
  int pendentesDe(int coletaId) => _propostas
      .where((p) => p.coletaId == coletaId && p.podeResponder(agora))
      .length;

  /// As propostas que o vendedor ainda pode responder.
  List<PropostaRecebida> get propostasEmAberto =>
      _propostas.where((p) => p.podeResponder(agora)).toList(growable: false);

  /// As propostas já decididas, vencidas ou expiradas.
  List<PropostaRecebida> get propostasDoHistorico =>
      _propostas.where((p) => !p.podeResponder(agora)).toList(growable: false);

  /// Compras com a data escolhida, esperando o aceite do vendedor.
  List<Oferta> get comprasAAceitar => _todas
      .where((o) => etapa(o) == EtapaDaVenda.aceitarCompra)
      .toList(growable: false);

  /// Vendas aceitas, em andamento: esperando o pagamento, prontas para sair ou
  /// a caminho.
  List<Oferta> get vendasEmAndamento => _todas
      .where(
        (o) => switch (etapa(o)) {
          EtapaDaVenda.aguardandoPagamento ||
          EtapaDaVenda.iniciarEntrega ||
          EtapaDaVenda.emTransito => true,
          _ => false,
        },
      )
      .toList(growable: false);

  /// Quantas coisas esperam o vendedor (o selo da aba): propostas em aberto,
  /// compras a aceitar e entregas a iniciar.
  int get pedemAcao =>
      propostasEmAberto.length + _todas.where((o) => etapa(o).pedeAcao).length;

  void escolherFiltro(FiltroDeColetas f) {
    _filtro = f;
    notifyListeners();
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  String _mensagem(Object e, String padrao) =>
      e is ApiException ? e.message : padrao;

  /// Carrega os anúncios, as propostas e a cobrança dos agendados. [silencioso]
  /// não troca a tela por "carregando" e, se falhar, mantém o que já estava.
  Future<void> carregar({bool silencioso = false}) async {
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final resposta = await _coletas.getColetas(
        geradorId: usuarioId,
        limit: 100,
      );
      final lista = switch (resposta) {
        {'data': final List<dynamic> d} => d,
        final List<dynamic> d => d,
        _ => throw const ApiException(
          'Resposta inesperada da lista de coletas.',
        ),
      };
      final minhas = <Oferta>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          final o = Oferta.fromJson(item.cast<String, dynamic>());
          if (o.geradorId == usuarioId) minhas.add(o);
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      minhas.sort((a, b) {
        final da = a.atualizadoEm ?? a.criadoEm ?? DateTime(1970);
        final db = b.atualizadoEm ?? b.criadoEm ?? DateTime(1970);
        return db.compareTo(da);
      });
      if (_descartado) return;
      _todas = minhas;
      _estado = EstadoDaLista.pronto;
      _erro = null;
    } on Object catch (e) {
      if (_descartado) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = _mensagem(
        e,
        'Não foi possível carregar as coletas. Tente novamente.',
      );
      _estado = EstadoDaLista.erro;
    }
    _avisar();
    if (_estado == EstadoDaLista.pronto) {
      await Future.wait([_carregarCobrancas(), carregarPropostas()]);
    }
  }

  Future<void> _carregarCobrancas() async {
    final alvo = _todas.where((o) => o.status == 'agendada').toList();
    final novas = <int>{};
    await Future.wait([
      for (final o in alvo)
        () async {
          try {
            final r = await _pagamentos.statusPagamento(o.id);
            if (r is Map) {
              final situacao = SituacaoPagamento.doCodigo(
                r['situacao'] as String?,
              );
              if (situacao == SituacaoPagamento.emCustodia ||
                  situacao == SituacaoPagamento.liberado) {
                novas.add(o.id);
              }
            }
          } on Object {
            // Sem a cobrança, a entrega segue bloqueada.
          }
        }(),
    ]);
    if (_descartado) return;
    _pagas
      ..removeWhere((id) => alvo.any((o) => o.id == id))
      ..addAll(novas);
    _avisar();
  }

  Future<void> carregarPropostas() async {
    try {
      final resposta = await _compras.propostasRecebidas();
      final lista = switch (resposta) {
        {'data': final List<dynamic> d} => d,
        final List<dynamic> d => d,
        _ => const <dynamic>[],
      };
      final lidas = <PropostaRecebida>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          lidas.add(PropostaRecebida.fromJson(item.cast<String, dynamic>()));
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      if (_descartado) return;
      _propostas = lidas;
      _erroPropostas = null;
      _propostasCarregadas = true;
    } on Object catch (e) {
      if (_descartado) return;
      _erroPropostas = _mensagem(e, 'Não foi possível carregar as propostas.');
    }
    _avisar();
  }

  /// Faz uma ação no servidor e recarrega. Devolve `true` se deu certo; se
  /// falhar, o motivo fica em [erroDeAcao].
  Future<bool> _agir(
    int id,
    Future<void> Function() acao,
    String padrao,
  ) async {
    if (_agindoEm != null) return false;
    _agindoEm = id;
    _erroDeAcao = null;
    _avisar();
    try {
      await acao();
      _agindoEm = null;
      await carregar(silencioso: true);
      return true;
    } on Object catch (e) {
      _erroDeAcao = _mensagem(e, padrao);
      _agindoEm = null;
      _avisar();
      return false;
    }
  }

  /// Aceita uma proposta: o comprador passa a ser o proponente, o preço final
  /// vira o proposto e as outras propostas pendentes são encerradas.
  Future<bool> aceitarProposta(PropostaRecebida p) => _agir(
    p.id,
    () => _compras.aceitarProposta(p.id),
    'Não foi possível aceitar a proposta.',
  );

  Future<bool> recusarProposta(PropostaRecebida p) => _agir(
    p.id,
    () => _compras.recusarProposta(p.id),
    'Não foi possível recusar a proposta.',
  );

  /// Aceita ou recusa a compra de um anúncio (prazo de 48 h).
  Future<bool> responderCompra(Oferta o, {required bool aceitar}) => _agir(
    o.id,
    () => _compras.responderCompra(o.id, aceitar: aceitar),
    aceitar
        ? 'Não foi possível aceitar a compra.'
        : 'Não foi possível recusar a compra.',
  );

  /// Põe a carga na rua (`start_transit`); o servidor só deixa com o valor em
  /// custódia.
  Future<bool> iniciarEntrega(Oferta o) => _agir(
    o.id,
    () => _coletas.alterarStatus(o.id, 'start_transit'),
    'Não foi possível iniciar a entrega.',
  );

  /// Cancela um anúncio que ainda não tem comprador.
  Future<bool> cancelarAnuncio(Oferta o) => _agir(
    o.id,
    () => _coletas.alterarStatus(o.id, 'cancel'),
    'Não foi possível cancelar o anúncio.',
  );

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
