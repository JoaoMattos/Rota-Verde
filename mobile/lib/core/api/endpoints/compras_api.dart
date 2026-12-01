import '../api_client.dart';
import '../api_exceptions.dart';

class ComprasApi {
  const ComprasApi(this._client);
  final ApiClient _client;

  /// Compra pelo preço anunciado: a coleta passa a `negociando`, com o
  /// comprador gravado e o prazo de 30 minutos para escolher a data.
  Future<dynamic> aceitarPrecoFixo(int coletaId) =>
      _client.post('compras/$coletaId/aceitar');

  /// Escolhe a janela de data e hora e, junto, como o material sai. O vendedor
  /// tem 48 h para aceitar a compra.
  Future<dynamic> agendar(
    int coletaId, {
    required int disponibilidadeId,
    String? tipoLogistica,
  }) => _client.post(
    'compras/$coletaId/agendar',
    body: {
      'disponibilidadeId': disponibilidadeId,
      if (tipoLogistica != null) 'tipoLogistica': tipoLogistica,
    },
  );

  /// Depois do aceite do vendedor: como o material chega. A resposta traz o
  /// `resumoFinanceiro` e o `valorAPagar` já calculados pelo servidor (o app
  /// só mostra). Escolher a mesma modalidade de novo é permitido e devolve o
  /// mesmo resumo.
  Future<dynamic> definirLogistica(int coletaId, String tipoLogistica) =>
      _client.patch(
        'compras/$coletaId/logistica',
        body: {'tipoLogistica': tipoLogistica},
      );

  /// As propostas que a pessoa enviou como comprador
  /// (`{ data: [...], maxRodadas }`). Cada uma traz a `contraproposta` do
  /// vendedor a ela, ou `null`.
  Future<dynamic> minhasPropostas() => _client.get('compras/minhas-propostas');

  /// As propostas de compradores nos anúncios da pessoa
  /// (`{ data: [...], maxRodadas }`), cada uma com a `contraproposta` que o
  /// vendedor fez a ela. As contrapropostas não vêm como itens soltos.
  Future<dynamic> propostasRecebidas() =>
      _client.get('compras/propostas-recebidas');

  /// O histórico de uma negociação (RF23): as rodadas da cadeia em ordem, a
  /// que espera resposta e se quem pediu pode responder ou contrapropor
  /// (`podeResponder`, `podeContrapropor`). Vale o id de qualquer rodada da
  /// cadeia; quem não é parte recebe 403.
  Future<dynamic> rodadas(int negociacaoId) =>
      _client.get('compras/negociacao/$negociacaoId/rodadas');

  /// O vendedor aceita ou recusa a compra depois de o comprador escolher data e
  /// hora (ele tem 48 h). Recusar devolve o anúncio ao mapa e estorna, se
  /// houver valor em custódia.
  Future<dynamic> responderCompra(
    int coletaId, {
    required bool aceitar,
    String? motivo,
  }) => _client.patch(
    'compras/$coletaId/responder-compra',
    body: {'aceitar': aceitar, if (motivo != null) 'motivo': motivo},
  );

  /// Desfaz a compra enquanto o vendedor não aceitou: a oferta volta ao mapa.
  Future<dynamic> desistir(int coletaId) =>
      _client.patch('compras/$coletaId/desistir');

  /// [valorProposto] em centavos; nenhuma taxa é calculada no mobile.
  Future<dynamic> criarProposta(
    int coletaId, {
    required int valorProposto,
    String? justificativa,
    int? negociacaoPaiId,
  }) => _client.post(
    'compras/$coletaId/proposta',
    body: {
      'valorProposto': valorProposto,
      if (justificativa != null) 'justificativa': justificativa,
      if (negociacaoPaiId != null) 'negociacaoPaiId': negociacaoPaiId,
    },
  );

  /// Aceita a rodada pendente. Responde quem **não** propôs: o vendedor, a
  /// proposta do comprador; o comprador, a contraproposta do vendedor. O
  /// efeito é o mesmo nos dois casos: o comprador fica gravado, o preço vira o
  /// da rodada e ele segue para escolher a data.
  Future<dynamic> aceitarProposta(int negociacaoId) =>
      _client.patch('compras/negociacao/$negociacaoId/aceitar');

  /// Recusa a rodada pendente (mesma regra de quem responde).
  Future<dynamic> recusarProposta(int negociacaoId) =>
      _client.patch('compras/negociacao/$negociacaoId/recusar');

  /// Responde a rodada pendente com outro valor (RF23), até a quinta rodada:
  /// é a contraproposta do vendedor a uma proposta do comprador e, do lado do
  /// comprador, a nova proposta em resposta à contraproposta. A rodada
  /// respondida vira `contra_proposta` no servidor. [valorProposto] em
  /// centavos.
  Future<dynamic> contrapropor(
    int coletaId, {
    required int negociacaoPaiId,
    required int valorProposto,
    String? justificativa,
  }) => criarProposta(
    coletaId,
    valorProposto: valorProposto,
    justificativa: justificativa,
    negociacaoPaiId: negociacaoPaiId,
  );

  /// O fechamento da compra (valores gravados). Só existe depois de finalizada.
  Future<dynamic> getTransacao(int coletaId) =>
      _client.get('compras/$coletaId/transacao');

  /// Minhas propostas não equivale a minhas compras concluídas/diretas.
  Future<dynamic> getMinhasCompras() => Future.error(
    const ApiException(
      'Listagem de minhas compras ainda não está disponível no backend.',
    ),
  );

  /// [chaveUnica] é o código da ação (`Idempotency-Key`), o mesmo que a fila
  /// usará se a conexão cair no meio.
  Future<dynamic> finalizarCompra(
    int coletaId, {
    double? quantidadeRealKg,
    String? observacoes,
    List<String>? fotos,
    String? chaveUnica,
  }) => _client.request(
    'PATCH',
    'compras/$coletaId/finalizar-entrega',
    body: {
      if (quantidadeRealKg != null) 'quantidadeRealKg': quantidadeRealKg,
      if (observacoes != null) 'observacoes': observacoes,
      if (fotos != null) 'fotos': fotos,
    },
    headers: chaveUnica == null ? null : {'Idempotency-Key': chaveUnica},
  );
}
