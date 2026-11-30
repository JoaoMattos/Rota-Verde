import 'package:flutter/foundation.dart';

import '../../../core/api/endpoints/transporte_api.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/frete.dart';

/// Os fretes que a transportadora pode pegar e as propostas que ela já fez.
///
/// Os cards abertos saem de `GET /transporte/disponiveis` (o servidor só os cria
/// depois que o pagamento do comprador entra em custódia e já deixa de fora os
/// que a própria pessoa pediu); as propostas dela, de `GET
/// /transporte/minhas-propostas`. Cada lista tem o seu erro: "não consegui
/// perguntar" nunca é desenhado como "não há frete".
class FretesController extends ChangeNotifier {
  FretesController({required this.usuarioId, required this._transporte});

  final int usuarioId;
  final TransporteApi _transporte;

  EstadoDaLista _estado = EstadoDaLista.carregando;
  String? _erro;
  List<FreteDaTransportadora> _disponiveis = const [];
  List<FreteDaTransportadora> _propostas = const [];
  String? _erroPropostas;
  bool _propostasCarregadas = false;
  FiltroDePropostas _filtro = FiltroDePropostas.todas;
  int? _agindoEm;
  String? _erroDeAcao;
  bool _descartado = false;

  EstadoDaLista get estado => _estado;
  String? get erro => _erro;
  List<FreteDaTransportadora> get disponiveis => _disponiveis;
  List<FreteDaTransportadora> get propostas => _propostas;
  String? get erroPropostas => _erroPropostas;
  bool get propostasCarregadas => _propostasCarregadas;
  FiltroDePropostas get filtro => _filtro;

  /// O card (por id da proposta) em que há uma ação em curso.
  int? get agindoEm => _agindoEm;

  /// O motivo da última ação que falhou (aceitar, propor).
  String? get erroDeAcao => _erroDeAcao;

  List<FreteDaTransportadora> get propostasVisiveis =>
      _propostas.where(_filtro.aceita).toList(growable: false);

  /// Quantas propostas minhas esperam a resposta do comprador.
  int get aguardandoComprador =>
      _propostas.where((f) => f.status == StatusDoFrete.pendente).length;

  /// O card ainda está aberto (ninguém o pegou desde a última leitura).
  bool estaDisponivel(int propostaId) =>
      _disponiveis.any((f) => f.id == propostaId);

  void escolherFiltro(FiltroDePropostas f) {
    _filtro = f;
    notifyListeners();
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  /// Carrega as duas listas. [silencioso] não troca a tela por "carregando" e,
  /// se falhar, mantém o que já estava.
  Future<void> carregar({bool silencioso = false}) async {
    await Future.wait([_carregarDisponiveis(silencioso), carregarPropostas()]);
  }

  Future<void> _carregarDisponiveis(bool silencioso) async {
    if (!silencioso || _estado != EstadoDaLista.pronto) {
      _estado = EstadoDaLista.carregando;
      _erro = null;
      _avisar();
    }
    try {
      final lidos = fretesDaResposta(await _transporte.disponiveis());
      if (_descartado) return;
      _disponiveis = lidos;
      _estado = EstadoDaLista.pronto;
      _erro = null;
    } on Object catch (e) {
      if (_descartado) return;
      // Com a lista já na tela, uma falha de rede não a apaga: a mostrada ao
      // lado de um aviso de erro seria pior que a mostrada sozinha.
      if (_estado == EstadoDaLista.pronto && silencioso) return;
      _disponiveis = const [];
      _erro = mensagemDeTransporte(
        e,
        'Não foi possível carregar os fretes. Tente novamente.',
      );
      _estado = EstadoDaLista.erro;
    }
    _avisar();
  }

  Future<void> carregarPropostas() async {
    try {
      final lidas = fretesDaResposta(await _transporte.minhasPropostas());
      lidas.sort((a, b) {
        final da = a.respondidaEm ?? a.criadoEm ?? DateTime(1970);
        final db = b.respondidaEm ?? b.criadoEm ?? DateTime(1970);
        return db.compareTo(da);
      });
      if (_descartado) return;
      _propostas = lidas;
      _erroPropostas = null;
      _propostasCarregadas = true;
    } on Object catch (e) {
      if (_descartado) return;
      if (_propostasCarregadas) return;
      _erroPropostas = mensagemDeTransporte(
        e,
        'Não foi possível carregar as propostas.',
      );
    }
    _avisar();
  }

  /// Faz uma ação no servidor e recarrega. Devolve `true` se deu certo; se
  /// falhar, o motivo fica em [erroDeAcao] e as listas são relidas: duas
  /// transportadoras podem tocar no mesmo card ao mesmo tempo, e quem chega
  /// depois precisa ver a lista sem ele.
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
      _erroDeAcao = mensagemDeTransporte(e, padrao);
      _agindoEm = null;
      _avisar();
      await carregar(silencioso: true);
      return false;
    }
  }

  /// Aceita um card de preço fixo: o transporte passa a ser da pessoa e o
  /// comprador e o vendedor são avisados.
  Future<bool> aceitar(FreteDaTransportadora f) => _agir(
    f.id,
    () => _transporte.aceitarFixo(f.id),
    'Não foi possível aceitar o frete.',
  );

  /// Propõe (ou atualiza) o valor num card de leilão; o comprador decide.
  Future<bool> propor(
    FreteDaTransportadora f, {
    required int valorCentavos,
    String? prazo,
    String? observacoes,
  }) => _agir(
    f.id,
    () => _transporte.proporFrete(
      f.id,
      valorFrete: valorCentavos,
      prazoEstimado: prazo,
      observacoes: observacoes,
    ),
    'Não foi possível enviar a proposta.',
  );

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
