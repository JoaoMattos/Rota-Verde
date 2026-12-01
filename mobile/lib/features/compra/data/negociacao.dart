import 'proposta.dart';

/// Quem fez a proposta de uma rodada (`papel` na rota de rodadas).
enum PapelNaNegociacao {
  comprador('comprador', 'Comprador'),
  vendedor('vendedor', 'Vendedor');

  const PapelNaNegociacao(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static PapelNaNegociacao? doCodigo(String? codigo) {
    for (final p in values) {
      if (p.codigo == codigo) return p;
    }
    return null;
  }
}

/// Uma rodada da negociação de preço (RF23): a proposta do comprador ou a
/// contraproposta do vendedor. Valores em **centavos**, como o `MoneyCodec`
/// entrega; nada é calculado aqui.
///
/// As rodadas formam uma cadeia (cada uma aponta a anterior em
/// `negociacaoPaiId`) de no máximo cinco. Quem responde é sempre a parte que
/// **não** propôs: o vendedor responde ao comprador e o comprador, à
/// contraproposta do vendedor.
class RodadaDaNegociacao {
  const RodadaDaNegociacao({
    required this.id,
    required this.rodada,
    required this.valorCentavos,
    required this.status,
    this.papel,
    this.proponenteId,
    this.proponenteNome,
    this.justificativa,
    this.expiraEm,
    this.criadoEm,
    this.respondidaEm,
  });

  final int id;

  /// 1 a 5, na ordem da cadeia.
  final int rodada;
  final int valorCentavos;
  final StatusProposta status;

  /// Quem propôs. Na contraproposta aninhada nas listas é sempre o vendedor.
  final PapelNaNegociacao? papel;
  final int? proponenteId;
  final String? proponenteNome;
  final String? justificativa;
  final DateTime? expiraEm;
  final DateTime? criadoEm;
  final DateTime? respondidaEm;

  /// Passou do prazo e o servidor ainda não marcou como expirada (ele só marca
  /// quando alguém tenta responder): responder daria erro, então a tela já a
  /// trata como expirada.
  bool vencida(DateTime agora) =>
      status == StatusProposta.pendente &&
      expiraEm != null &&
      expiraEm!.isBefore(agora);

  /// Ainda dá para responder (pendente e dentro do prazo).
  bool aberta(DateTime agora) =>
      status == StatusProposta.pendente && !vencida(agora);

  /// O estado que a tela mostra (pendente vencida vira expirada).
  StatusProposta estadoEm(DateTime agora) =>
      vencida(agora) ? StatusProposta.expirada : status;

  factory RodadaDaNegociacao.fromJson(
    Map<String, dynamic> json, {
    PapelNaNegociacao? papel,
  }) {
    final proponente = (json['proponente'] as Map?)?.cast<String, dynamic>();
    final nome = (proponente?['nomeCompleto'] as String?)?.trim();
    final justificativa = (json['justificativa'] as String?)?.trim();
    DateTime? data(Object? v) =>
        v is String ? DateTime.tryParse(v)?.toLocal() : null;
    return RodadaDaNegociacao(
      id: json['id'] as int,
      rodada: (json['rodada'] as int?) ?? 1,
      valorCentavos: (json['valorProposto'] as int?) ?? 0,
      status: StatusProposta.doCodigo(json['status'] as String?),
      papel: PapelNaNegociacao.doCodigo(json['papel'] as String?) ?? papel,
      proponenteId:
          (json['proponenteId'] as int?) ?? (proponente?['id'] as int?),
      proponenteNome: nome == null || nome.isEmpty ? null : nome,
      justificativa: justificativa == null || justificativa.isEmpty
          ? null
          : justificativa,
      expiraEm: data(json['expiraEm']),
      criadoEm: data(json['criadoEm']),
      respondidaEm: data(json['respondidaEm']),
    );
  }

  /// Lê uma rodada que pode vir nula ou malformada (a `contraproposta` das
  /// listas): ilegível vale como ausente, e a proposta segue sem ela.
  static RodadaDaNegociacao? ler(Object? bruto, {PapelNaNegociacao? papel}) {
    if (bruto is! Map) return null;
    try {
      return RodadaDaNegociacao.fromJson(
        bruto.cast<String, dynamic>(),
        papel: papel,
      );
    } on Object {
      return null;
    }
  }
}

/// A situação de uma rodada no histórico, por extenso.
String situacaoDaRodada(RodadaDaNegociacao r, DateTime agora) =>
    switch (r.estadoEm(agora)) {
      StatusProposta.pendente => 'Aguardando resposta',
      StatusProposta.aceita => 'Aceita',
      StatusProposta.recusada => 'Recusada',
      StatusProposta.expirada => 'Expirada',
      StatusProposta.contraProposta => 'Respondida com outra proposta',
    };

/// O histórico de uma negociação (`GET /compras/negociacao/:id/rodadas`):
/// todas as rodadas da cadeia em ordem crescente, a que espera resposta e o
/// que quem pediu pode fazer com ela. **Quem decide é o servidor**
/// ([podeResponder], [podeContrapropor]); a tela só obedece.
class HistoricoDaNegociacao {
  const HistoricoDaNegociacao({
    required this.negociacaoId,
    required this.coletaId,
    required this.maxRodadas,
    required this.rodadaAtual,
    required this.rodadas,
    this.compradorId,
    this.vendedorId,
    this.pendente,
    this.podeResponder = false,
    this.podeContrapropor = false,
  });

  final int negociacaoId;
  final int coletaId;
  final int? compradorId;
  final int? vendedorId;
  final int maxRodadas;
  final int rodadaAtual;

  /// Em ordem crescente de rodada.
  final List<RodadaDaNegociacao> rodadas;

  /// A rodada que espera resposta, ou `null`.
  final RodadaDaNegociacao? pendente;

  /// Quem pediu é quem deve responder a rodada pendente.
  final bool podeResponder;

  /// Pode responder com outra proposta (a pendente ainda não é a última
  /// rodada).
  final bool podeContrapropor;

  factory HistoricoDaNegociacao.fromJson(Map<String, dynamic> json) {
    final rodadas = <RodadaDaNegociacao>[
      for (final r in (json['rodadas'] as List?) ?? const [])
        ?RodadaDaNegociacao.ler(r),
    ]..sort((a, b) => a.rodada.compareTo(b.rodada));
    final max = (json['maxRodadas'] as int?) ?? Proposta.maximoDeRodadas;
    return HistoricoDaNegociacao(
      negociacaoId: (json['negociacaoId'] as int?) ?? 0,
      coletaId: (json['coletaId'] as int?) ?? 0,
      compradorId: json['compradorId'] as int?,
      vendedorId: json['vendedorId'] as int?,
      maxRodadas: max,
      rodadaAtual:
          (json['rodadaAtual'] as int?) ??
          (rodadas.isEmpty ? 1 : rodadas.last.rodada),
      rodadas: rodadas,
      pendente: RodadaDaNegociacao.ler(json['pendente']),
      podeResponder: json['podeResponder'] == true,
      podeContrapropor: json['podeContrapropor'] == true,
    );
  }
}

/// O limite de rodadas que uma lista de propostas trouxe (`maxRodadas`), ou o
/// que o app conhece, quando a resposta é de antes dele.
int maxRodadasDa(Object? resposta) => switch (resposta) {
  {'maxRodadas': final int m} when m > 0 => m,
  _ => Proposta.maximoDeRodadas,
};
