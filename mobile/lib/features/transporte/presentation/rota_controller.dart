import 'package:flutter/foundation.dart';

import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/api/endpoints/pagamentos_api.dart';
import '../../../core/api/endpoints/transporte_api.dart';
import '../../compra/data/pagamento.dart';
import '../../compra/data/transacao.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/frete.dart';
import '../data/parada.dart';

/// As viagens da transportadora: os fretes que ela aceitou e em que ponto cada
/// um está.
///
/// O servidor não tem uma rota "minha rota": a lista sai de `GET
/// /transporte/minhas-propostas`, ficando só com as propostas **aceitas**, e o
/// estado de cada viagem é o da coleta. Quem pagou se sabe pela cobrança (`GET
/// /pagamentos/:coletaId`, que a transportadora pode ler depois do aceite),
/// consultada para as viagens agendadas: sem resposta, a viagem fica bloqueada,
/// que é o lado seguro (o servidor também a recusaria).
class RotaController extends ChangeNotifier {
  RotaController({
    required this.usuarioId,
    required this._transporte,
    required this._coletas,
    required this._compras,
    required this._pagamentos,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  final int usuarioId;
  final TransporteApi _transporte;
  final ColetasApi _coletas;
  final ComprasApi _compras;
  final PagamentosApi _pagamentos;
  final DateTime Function() _agora;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<FreteDaTransportadora> _fretes = const [];
  final Set<int> _pagas = {};
  int? _agindoEm;
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;

  /// O motivo da última ação que falhou (iniciar a viagem).
  String? get erroDeAcao => _erroDeAcao;

  /// A viagem (por id da proposta) em que há uma ação em curso.
  int? get agindoEm => _agindoEm;

  DateTime get agora => _agora();

  List<ParadaDaRota> get paradas => [
    for (final f in _fretes)
      ParadaDaRota(
        frete: f,
        etapa: etapaDaParada(f.coletaStatus, pago: _pagas.contains(f.coletaId)),
      ),
  ];

  /// Já partiram: a carga está a caminho do comprador.
  List<ParadaDaRota> get emAndamento => paradas
      .where((p) => p.etapa == EtapaDaParada.emTransito)
      .toList(growable: false);

  /// Ainda por fazer, na ordem da data marcada (as sem data por último).
  List<ParadaDaRota> get aFazer {
    final lista = paradas
        .where(
          (p) =>
              p.etapa == EtapaDaParada.pronta ||
              p.etapa == EtapaDaParada.aguardandoPagamento,
        )
        .toList();
    lista.sort((a, b) {
      final da = a.frete.agendadaPara;
      final db = b.frete.agendadaPara;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return lista;
  }

  /// Entregues, canceladas ou desfeitas, das mais recentes para as mais
  /// antigas.
  List<ParadaDaRota> get encerradas {
    final lista = paradas.where((p) => !p.etapa.aberta).toList();
    lista.sort((a, b) {
      final da = a.frete.respondidaEm ?? a.frete.criadoEm ?? DateTime(1970);
      final db = b.frete.respondidaEm ?? b.frete.criadoEm ?? DateTime(1970);
      return db.compareTo(da);
    });
    return lista;
  }

  /// Quantas viagens estão em aberto (o selo da aba).
  int get abertas => emAndamento.length + aFazer.length;

  /// Quantas viagens estão prontas para sair.
  int get prontas => paradas.where((p) => p.etapa.pedeAcao).length;

  ParadaDaRota? paradaPorId(int propostaId) {
    for (final p in paradas) {
      if (p.id == propostaId) return p;
    }
    return null;
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Carrega as viagens e a cobrança das agendadas. [silencioso] não troca a
  /// tela por "carregando" e, se falhar, mantém o que já estava.
  Future<void> carregar({bool silencioso = false}) async {
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final todas = fretesDaResposta(await _transporte.minhasPropostas());
      final aceitas = todas
          .where((f) => f.status == StatusDoFrete.aceita)
          .toList(growable: false);
      if (_descartado) return;
      _fretes = aceitas;
      _estado = EstadoDaLista.pronto;
      _erro = null;
    } on Object catch (e) {
      if (_descartado) return;
      if (_estado == EstadoDaLista.pronto) return;
      _erro = mensagemDeTransporte(
        e,
        'Não foi possível carregar a rota. Tente novamente.',
      );
      _estado = EstadoDaLista.erro;
    }
    _avisar();
    if (_estado == EstadoDaLista.pronto) await _carregarCobrancas();
  }

  Future<void> _carregarCobrancas() async {
    final alvo = _fretes.where((f) => f.coletaStatus == 'agendada').toList();
    final novas = <int>{};
    await Future.wait([
      for (final f in alvo)
        () async {
          try {
            final r = await _pagamentos.statusPagamento(f.coletaId);
            if (r is Map) {
              final situacao = SituacaoPagamento.doCodigo(
                r['situacao'] as String?,
              );
              if (situacao == SituacaoPagamento.emCustodia ||
                  situacao == SituacaoPagamento.liberado) {
                novas.add(f.coletaId);
              }
            }
          } on Object {
            // Sem a cobrança, a viagem segue bloqueada.
          }
        }(),
    ]);
    if (_descartado) return;
    _pagas
      ..removeWhere((id) => alvo.any((f) => f.coletaId == id))
      ..addAll(novas);
    _avisar();
  }

  /// A coleta como ela está agora no servidor (contato do vendedor, comprador,
  /// destino), ou `null` se não foi possível ler: é um complemento, e a viagem
  /// segue mostrando o que a lista deu.
  Future<DetalheDaParada?> carregarDetalhe(int coletaId) async {
    try {
      final r = await _coletas.getColetaById(coletaId);
      if (r is Map) return DetalheDaParada.fromJson(r.cast<String, dynamic>());
    } on Object {
      // Complemento: sem ele a folha mostra o que a lista deu.
    }
    return null;
  }

  /// O fechamento da compra, com o valor que sobra para a transportadora,
  /// **como o servidor o calculou**. Só existe depois da entrega concluída.
  Future<TransacaoDaCompra?> carregarFechamento(int coletaId) async {
    try {
      final r = await _compras.getTransacao(coletaId);
      if (r is Map) {
        return TransacaoDaCompra.fromJson(r.cast<String, dynamic>());
      }
    } on Object {
      // Sem o fechamento, a folha não mostra o repasse.
    }
    return null;
  }

  /// Começa a viagem (`start_transit`): a carga sai e o comprador já pode
  /// confirmar o recebimento. O servidor só deixa com o valor em custódia.
  /// Devolve `true` se deu certo; se falhar, o motivo fica em [erroDeAcao] e a
  /// lista é relida (o vendedor pode ter começado antes).
  Future<bool> iniciarViagem(ParadaDaRota p) async {
    if (_agindoEm != null) return false;
    _agindoEm = p.id;
    _erroDeAcao = null;
    _avisar();
    try {
      await _coletas.alterarStatus(p.coletaId, 'start_transit');
      _agindoEm = null;
      await carregar(silencioso: true);
      return true;
    } on Object catch (e) {
      _erroDeAcao = mensagemDeTransporte(
        e,
        'Não foi possível iniciar a viagem.',
      );
      _agindoEm = null;
      _avisar();
      await carregar(silencioso: true);
      return false;
    }
  }

  /// Limpa o motivo da última falha (ao abrir outra folha).
  void limparErroDeAcao() {
    if (_erroDeAcao == null) return;
    _erroDeAcao = null;
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
