import '../../../core/ui/material_visual.dart';
import '../../compra/data/negociacao.dart';
import '../../compra/data/proposta.dart';

/// Uma proposta que chegou num anúncio do vendedor
/// (`GET /compras/propostas-recebidas`). Valores em centavos.
///
/// A resposta não traz o preço anunciado: quem mostra a diferença junta com a
/// lista de coletas do próprio vendedor. As contrapropostas que o próprio
/// vendedor fez não vêm como itens soltos: vêm dentro da proposta que
/// responderam ([contraproposta]).
class PropostaRecebida {
  const PropostaRecebida({
    required this.id,
    required this.coletaId,
    required this.valorCentavos,
    required this.status,
    required this.rodada,
    required this.proponente,
    required this.titulo,
    required this.categoria,
    this.justificativa,
    this.quantidade,
    this.lugar,
    this.expiraEm,
    this.criadoEm,
    this.contraproposta,
    this.maxRodadas = Proposta.maximoDeRodadas,
  });

  /// A contraproposta que o vendedor fez a esta proposta, ou `null`.
  final RodadaDaNegociacao? contraproposta;

  /// O limite de rodadas que a lista trouxe.
  final int maxRodadas;

  /// Dá para responder com outro valor: a proposta está aberta e não é a
  /// última rodada (na quinta só cabe aceitar ou recusar).
  bool podeContrapropor(DateTime agora) =>
      podeResponder(agora) && rodada < maxRodadas;

  /// O vendedor contrapropôs e o comprador ainda não respondeu.
  bool aguardandoComprador(DateTime agora) =>
      contraproposta?.aberta(agora) ?? false;

  /// A negociação tem mais de uma rodada: vale mostrar o histórico.
  bool get temHistorico => rodada > 1 || contraproposta != null;

  final int id;
  final int coletaId;
  final int valorCentavos;
  final StatusProposta status;
  final int rodada;

  /// Quem propôs.
  final String proponente;
  final String titulo;
  final MaterialCat categoria;
  final String? justificativa;
  final String? quantidade;

  /// "Campinas, SP", quando o servidor devolve a cidade do proponente.
  final String? lugar;
  final DateTime? expiraEm;
  final DateTime? criadoEm;

  /// Passou do prazo e o servidor ainda não marcou como expirada (ele só marca
  /// quando alguém tenta responder): responder daria erro, então a tela já a
  /// trata como expirada.
  bool vencida(DateTime agora) =>
      status == StatusProposta.pendente &&
      expiraEm != null &&
      expiraEm!.isBefore(agora);

  /// Dá para aceitar ou recusar agora.
  bool podeResponder(DateTime agora) =>
      status == StatusProposta.pendente && !vencida(agora);

  /// O estado que a tela mostra (pendente vencida vira expirada).
  StatusProposta estadoEm(DateTime agora) =>
      vencida(agora) ? StatusProposta.expirada : status;

  /// [maxRodadas] é o limite que a lista trouxe (`maxRodadas`).
  factory PropostaRecebida.fromJson(
    Map<String, dynamic> json, {
    int maxRodadas = Proposta.maximoDeRodadas,
  }) {
    final coleta = (json['coleta'] as Map?)?.cast<String, dynamic>();
    final materiais = (coleta?['materiais'] as List?) ?? const [];
    final primeiro = materiais.isEmpty
        ? null
        : (materiais.first as Map).cast<String, dynamic>();
    final descricao = (primeiro?['descricao'] as String?)?.trim() ?? '';
    final categoria = MaterialCat.doCodigo(primeiro?['categoria'] as String?);
    final p = (json['proponente'] as Map?)?.cast<String, dynamic>();
    final cidade = (p?['cidade'] as String?)?.trim() ?? '';
    final estado = (p?['estado'] as String?)?.trim() ?? '';
    final lugar = [cidade, estado].where((t) => t.isNotEmpty).join(', ');
    final justificativa = (json['justificativa'] as String?)?.trim();
    DateTime? data(Object? v) =>
        v is String ? DateTime.tryParse(v)?.toLocal() : null;
    return PropostaRecebida(
      id: json['id'] as int,
      coletaId: (json['coletaId'] as int?) ?? (coleta?['id'] as int?) ?? 0,
      valorCentavos: (json['valorProposto'] as int?) ?? 0,
      status: StatusProposta.doCodigo(json['status'] as String?),
      rodada: (json['rodada'] as int?) ?? 1,
      proponente: (p?['nomeCompleto'] as String?) ?? 'Comprador',
      titulo: descricao.isEmpty ? categoria.label : descricao,
      categoria: categoria,
      justificativa: justificativa == null || justificativa.isEmpty
          ? null
          : justificativa,
      quantidade: coleta?['quantidadeEstimada'] as String?,
      lugar: lugar.isEmpty ? null : lugar,
      expiraEm: data(json['expiraEm']),
      criadoEm: data(json['criadoEm']),
      contraproposta: RodadaDaNegociacao.ler(
        json['contraproposta'],
        papel: PapelNaNegociacao.vendedor,
      ),
      maxRodadas: maxRodadas,
    );
  }
}
