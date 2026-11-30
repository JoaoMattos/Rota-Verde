import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/compras_api.dart';
import '../../../core/api/endpoints/pagamentos_api.dart';
import '../../mapa/data/oferta.dart';
import '../data/pagamento.dart';

/// Em que ponto está o pagamento de uma compra.
enum EtapaDoPagamento {
  carregando,

  /// Escolher Pix, crédito ou débito (e o cartão de teste e as parcelas).
  escolherMeio,

  /// Abrindo a cobrança ou confirmando o Pix.
  processando,

  /// Pix aberto, esperando o pagamento (simulado).
  aguardandoPix,

  /// Cartão sem resposta do provedor: a cobrança segue aberta.
  semResposta,

  /// Pago: o valor está em custódia até o recebimento ser confirmado.
  emCustodia,

  /// O provedor recusou; dá para tentar outro meio.
  recusado,

  /// Não deu para carregar.
  erro,
}

/// O pagamento de uma compra: carrega o provedor, a cobrança mais recente e a
/// conta que o servidor fechou, abre a cobrança e fecha o ciclo do Pix.
///
/// **Nenhum valor é calculado aqui.** O resumo (material, frete, taxa, total)
/// vem de `PATCH /compras/:id/logistica`, que aceita a mesma modalidade de novo
/// e devolve o mesmo fechamento; depois da cobrança aberta, os valores vêm dela.
class PagamentoController extends ChangeNotifier {
  PagamentoController({
    required this.coletaId,
    required this.tipoLogistica,
    required this._compras,
    required this._pagamentos,
  });

  final int coletaId;
  final Modalidade? tipoLogistica;
  final ComprasApi _compras;
  final PagamentosApi _pagamentos;

  EtapaDoPagamento _etapa = EtapaDoPagamento.carregando;
  ProvedorDePagamento? _provedor;
  Pagamento? _pagamento;
  ResumoFinanceiro? _resumo;
  String? _erro;
  MeioDePagamento _meio = MeioDePagamento.pix;
  String? _cartaoTeste;
  int _parcelas = 1;
  bool _descartado = false;

  EtapaDoPagamento get etapa => _etapa;
  ProvedorDePagamento? get provedor => _provedor;
  Pagamento? get pagamento => _pagamento;
  ResumoFinanceiro? get resumo => _resumo;
  String? get erro => _erro;
  MeioDePagamento get meio => _meio;
  String? get cartaoTeste => _cartaoTeste;
  int get parcelas => _parcelas;

  /// O que a tela mostra como "total a pagar", em centavos: o da cobrança, se
  /// ela existe e está viva; senão o do fechamento do servidor.
  int? get totalCentavos {
    final p = _pagamento;
    if (p != null &&
        (p.situacao.viva || p.situacao == SituacaoPagamento.liberado)) {
      return p.valorTotalCentavos;
    }
    return _resumo?.totalCompradorCentavos;
  }

  /// A tarja SIMULADO vale enquanto o servidor não disser que o provedor é
  /// real. Sem resposta (provedor e cobrança desconhecidos), a tarja fica: é o
  /// lado seguro.
  bool get simulado => _pagamento?.simulado ?? _provedor?.simulado ?? true;

  /// Os meios que o provedor aceita (e, sem provedor carregado, os três).
  List<MeioDePagamento> get meiosAceitos {
    final m = _provedor?.meios ?? const [];
    return m.isEmpty ? MeioDePagamento.values : m;
  }

  bool get cartaoPronto => !_meio.ehCartao || _cartaoTeste != null;
  bool get podePagar =>
      _etapa == EtapaDoPagamento.escolherMeio &&
      cartaoPronto &&
      (_resumo != null || _pagamento != null);

  void _set(EtapaDoPagamento etapa, {String? erro}) {
    if (_descartado) return;
    _etapa = etapa;
    _erro = erro;
    notifyListeners();
  }

  String _mensagem(Object e, String padrao) =>
      e is ApiException ? e.message : padrao;

  EtapaDoPagamento _etapaDe(Pagamento? p) {
    if (p == null) return EtapaDoPagamento.escolherMeio;
    return switch (p.situacao) {
      SituacaoPagamento.aguardando =>
        p.meio == MeioDePagamento.pix
            ? EtapaDoPagamento.aguardandoPix
            : EtapaDoPagamento.semResposta,
      SituacaoPagamento.emCustodia ||
      SituacaoPagamento.liberado => EtapaDoPagamento.emCustodia,
      SituacaoPagamento.recusado => EtapaDoPagamento.recusado,
      // Cancelada, expirada ou estornada: a cobrança morreu e dá para abrir outra.
      _ => EtapaDoPagamento.escolherMeio,
    };
  }

  Future<void> carregar() async {
    _set(EtapaDoPagamento.carregando);
    try {
      try {
        final d = await _pagamentos.provedor();
        if (d is Map) {
          _provedor = ProvedorDePagamento.fromJson(d.cast<String, dynamic>());
        }
      } on Object {
        // O catálogo só enfeita as opções; sem ele valem os três meios.
      }
      final atual = await _pagamentos.statusPagamento(coletaId);
      _pagamento = atual is Map
          ? Pagamento.fromJson(atual.cast<String, dynamic>())
          : null;
      final etapa = _etapaDe(_pagamento);
      if (etapa == EtapaDoPagamento.escolherMeio ||
          etapa == EtapaDoPagamento.recusado) {
        await _carregarResumo();
      }
      // O erro da conta (se houve) segue na tela: sem ela não dá para pagar.
      _set(etapa, erro: _erro);
    } on Object catch (e) {
      _set(
        EtapaDoPagamento.erro,
        erro: _mensagem(e, 'Não foi possível carregar o pagamento.'),
      );
    }
  }

  /// A conta do servidor: escolher de novo a mesma modalidade devolve o mesmo
  /// fechamento. Se falhar, a tela explica e não deixa pagar.
  Future<void> _carregarResumo() async {
    final tipo = tipoLogistica;
    if (tipo == null) return;
    try {
      final r = await _compras.definirLogistica(coletaId, tipo.codigo);
      final resumo = r is Map ? r['resumoFinanceiro'] : null;
      if (resumo is Map) {
        _resumo = ResumoFinanceiro.fromJson(resumo.cast<String, dynamic>());
      }
    } on Object catch (e) {
      _erro = _mensagem(e, 'Não foi possível calcular o valor a pagar.');
    }
  }

  void escolherMeio(MeioDePagamento m) {
    _meio = m;
    if (!m.ehCartao) _cartaoTeste = null;
    if (m == MeioDePagamento.debito) _parcelas = 1;
    notifyListeners();
  }

  void escolherCartaoTeste(String id) {
    _cartaoTeste = id;
    notifyListeners();
  }

  void escolherParcelas(int n) {
    final max = _provedor?.parcelasMaximas ?? 1;
    _parcelas = n.clamp(1, max < 1 ? 1 : max);
    notifyListeners();
  }

  /// Abre a cobrança no meio escolhido.
  Future<void> pagar() async {
    if (!podePagar) return;
    _set(EtapaDoPagamento.processando);
    try {
      final r = await _pagamentos.criar(
        coletaId,
        meio: _meio.codigo,
        cartaoTeste: _meio.ehCartao ? _cartaoTeste : null,
        parcelas: _meio == MeioDePagamento.credito ? _parcelas : null,
      );
      _pagamento = Pagamento.fromJson((r as Map).cast<String, dynamic>());
      _set(_etapaDe(_pagamento));
    } on Object catch (e) {
      _set(
        EtapaDoPagamento.escolherMeio,
        erro: _mensagem(e, 'Não foi possível abrir a cobrança.'),
      );
    }
  }

  /// Fecha o ciclo do Pix simulado ([aprovado] `false` simula a recusa).
  Future<void> confirmarPix({bool aprovado = true}) async {
    final p = _pagamento;
    if (p == null) return;
    _set(EtapaDoPagamento.processando);
    try {
      final r = await _pagamentos.confirmarSimulado(
        p.id,
        resultado: aprovado ? 'aprovado' : 'recusado',
      );
      _pagamento = Pagamento.fromJson((r as Map).cast<String, dynamic>());
      _set(_etapaDe(_pagamento));
    } on Object catch (e) {
      _set(
        EtapaDoPagamento.aguardandoPix,
        erro: _mensagem(e, 'Não foi possível confirmar o pagamento.'),
      );
    }
  }

  /// Cancela a cobrança aberta (o caminho para trocar de meio).
  Future<void> cancelarCobranca() async {
    final p = _pagamento;
    if (p == null) return;
    final antes = _etapa;
    _set(EtapaDoPagamento.processando);
    try {
      final r = await _pagamentos.cancelar(p.id);
      _pagamento = Pagamento.fromJson((r as Map).cast<String, dynamic>());
      _resumo = null;
      await _carregarResumo();
      _set(EtapaDoPagamento.escolherMeio, erro: _erro);
    } on Object catch (e) {
      _set(antes, erro: _mensagem(e, 'Não foi possível cancelar a cobrança.'));
    }
  }

  /// Depois de uma recusa, volta à escolha do meio.
  Future<void> tentarOutroMeio() async {
    _set(EtapaDoPagamento.carregando);
    _pagamento = null;
    await _carregarResumo();
    _set(EtapaDoPagamento.escolherMeio, erro: _erro);
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
