import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/api/endpoints/pagamentos_api.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/fila/fila_de_acoes.dart';
import '../../compra/data/negociacao.dart';
import '../../compra/data/pagamento.dart';
import '../../compra/data/proposta.dart';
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
    this._fila,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now {
    final fila = _fila;
    if (fila != null) {
      fila.addListener(_avisar);
      // O início da entrega que estava na fila chegou ao servidor: o anúncio
      // muda de "pronta para sair" para "a caminho".
      _concluidasNaFila = fila.concluidas.listen((a) {
        if (a.tipo == TipoDeAcao.iniciarViagem) {
          unawaited(carregar(silencioso: true));
        }
      });
    }
  }

  final int usuarioId;
  final ColetasApi _coletas;
  final ComprasApi _compras;
  final PagamentosApi _pagamentos;
  final FilaDeAcoes? _fila;
  final DateTime Function() _agora;
  StreamSubscription<AcaoNaFila>? _concluidasNaFila;
  bool _guardada = false;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<Oferta> _todas = const [];
  List<PropostaRecebida> _propostas = const [];
  String? _erroPropostas;
  bool _propostasCarregadas = false;
  int _maxRodadas = Proposta.maximoDeRodadas;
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

  /// As propostas a que o vendedor respondeu com outro valor, esperando o
  /// comprador (RF23): não pedem nada do vendedor, mas ainda não acabaram.
  List<PropostaRecebida> get propostasAguardandoComprador => _propostas
      .where((p) => !p.podeResponder(agora) && p.aguardandoComprador(agora))
      .toList(growable: false);

  /// As propostas já decididas, vencidas ou expiradas.
  List<PropostaRecebida> get propostasDoHistorico => _propostas
      .where((p) => !p.podeResponder(agora) && !p.aguardandoComprador(agora))
      .toList(growable: false);

  /// O limite de rodadas que a lista de propostas trouxe.
  int get maxRodadas => _maxRodadas;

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
      final max = maxRodadasDa(resposta);
      final lidas = <PropostaRecebida>[];
      for (final item in lista) {
        if (item is! Map) continue;
        try {
          lidas.add(
            PropostaRecebida.fromJson(
              item.cast<String, dynamic>(),
              maxRodadas: max,
            ),
          );
        } on Object {
          // Linha ilegível: segue com as outras.
        }
      }
      if (_descartado) return;
      _maxRodadas = max;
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
  ///
  /// [semConexao] trata a ação que pode esperar na fila: chamado quando o
  /// servidor não respondeu, devolve `true` se a ação ficou guardada (então
  /// nada é acusado como erro).
  Future<bool> _agir(
    int id,
    Future<void> Function() acao,
    String padrao, {
    Future<bool> Function(NetworkException erro)? semConexao,
  }) async {
    if (_agindoEm != null) return false;
    _agindoEm = id;
    _erroDeAcao = null;
    _guardada = false;
    _avisar();
    try {
      await acao();
      _agindoEm = null;
      await carregar(silencioso: true);
      return true;
    } on NetworkException catch (e) {
      final guardou = semConexao == null ? false : await semConexao(e);
      _guardada = guardou;
      if (!guardou) _erroDeAcao ??= _mensagem(e, padrao);
      _agindoEm = null;
      _avisar();
      return false;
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

  /// Responde a proposta com outro valor (RF23): a proposta do comprador vira
  /// `contra_proposta` e nasce a contraproposta, com 48 h para ele responder.
  /// [valorCentavos] em centavos; o servidor recusa depois da quinta rodada, e
  /// a recusa fica em [erroDeAcao].
  Future<bool> contrapropor(
    PropostaRecebida p, {
    required int valorCentavos,
    String? justificativa,
  }) => _agir(
    p.id,
    () => _compras.contrapropor(
      p.coletaId,
      negociacaoPaiId: p.id,
      valorProposto: valorCentavos,
      justificativa: justificativa,
    ),
    'Não foi possível enviar a contraproposta.',
  );

  /// O histórico da negociação de uma proposta, ou `null` se não foi possível
  /// ler (a folha diz que ele não está disponível).
  Future<HistoricoDaNegociacao?> carregarRodadas(int negociacaoId) async {
    try {
      final r = await _compras.rodadas(negociacaoId);
      if (r is Map) {
        return HistoricoDaNegociacao.fromJson(r.cast<String, dynamic>());
      }
    } on Object {
      // Complemento: sem ele a folha mostra o que a lista deu.
    }
    return null;
  }

  /// Limpa o motivo da última falha (ao abrir outra folha).
  void limparErroDeAcao() {
    if (_erroDeAcao == null) return;
    _erroDeAcao = null;
    _avisar();
  }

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
  ///
  /// Sem resposta do servidor, o início **vai para a fila** (devolve `false`,
  /// com [guardadaNaFila] verdadeiro): a entrega só começa de fato quando ele
  /// chega ao servidor.
  Future<bool> iniciarEntrega(Oferta o) {
    // O código da ação vai já na primeira tentativa (ver a fila).
    final codigo = _fila?.novoCodigo();
    return _agir(
      o.id,
      () => _coletas.alterarStatus(o.id, 'start_transit', chaveUnica: codigo),
      'Não foi possível iniciar a entrega.',
      semConexao: (e) async {
        final fila = _fila;
        if (fila == null) return false;
        try {
          await fila.enfileirar(
            tipo: TipoDeAcao.iniciarViagem,
            coletaId: o.id,
            titulo: 'Iniciar entrega',
            detalhe: o.titulo,
            metodo: 'PATCH',
            caminho: 'coletas/${o.id}/status',
            corpo: {'action': 'start_transit'},
            codigo: codigo,
          );
          return true;
        } on FilaIndisponivel catch (indisponivel) {
          _erroDeAcao = '${e.message} ${indisponivel.mensagem}';
          return false;
        }
      },
    );
  }

  /// O último "iniciar entrega" não chegou ao servidor e ficou na fila.
  bool get guardadaNaFila => _guardada;

  /// O início da entrega deste anúncio está na fila, esperando a conexão.
  bool inicioNaFila(Oferta o) =>
      _fila?.temPendente(o.id, TipoDeAcao.iniciarViagem) ?? false;

  /// O servidor recusou o início que estava na fila: o motivo, ou `null`.
  String? recusaDaFila(Oferta o) {
    final falhas = _fila
        ?.daColeta(o.id, tipo: TipoDeAcao.iniciarViagem)
        .where((a) => a.estado == EstadoDaAcao.falhou);
    return falhas == null || falhas.isEmpty ? null : falhas.first.motivo;
  }

  /// Cancela um anúncio que ainda não tem comprador.
  Future<bool> cancelarAnuncio(Oferta o) => _agir(
    o.id,
    () => _coletas.alterarStatus(o.id, 'cancel'),
    'Não foi possível cancelar o anúncio.',
  );

  @override
  void dispose() {
    _descartado = true;
    _fila?.removeListener(_avisar);
    unawaited(_concluidasNaFila?.cancel());
    super.dispose();
  }
}
