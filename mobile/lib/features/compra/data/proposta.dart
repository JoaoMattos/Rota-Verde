import '../../../core/ui/feedback.dart';
import '../../../core/ui/material_visual.dart';

/// Estado de uma proposta (`NegociacaoStatus` do servidor).
enum StatusProposta {
  pendente('pendente', 'Pendente', JTone.warn),
  aceita('aceita', 'Aceita', JTone.ok),
  recusada('recusada', 'Recusada', JTone.bad),
  expirada('expirada', 'Expirada', JTone.neutral),
  contraProposta('contra_proposta', 'Contraproposta', JTone.info);

  const StatusProposta(this.codigo, this.rotulo, this.tom);

  final String codigo;
  final String rotulo;
  final JTone tom;

  static StatusProposta doCodigo(String? codigo) =>
      StatusProposta.values.firstWhere(
        (s) => s.codigo == codigo,
        orElse: () => StatusProposta.pendente,
      );
}

/// Uma proposta que a pessoa enviou a um anúncio. Valores em centavos.
class Proposta {
  const Proposta({
    required this.id,
    required this.coletaId,
    required this.valorCentavos,
    required this.status,
    required this.rodada,
    required this.titulo,
    required this.categoria,
    required this.vendedor,
    this.justificativa,
    this.anunciadoCentavos,
    this.quantidade,
    this.expiraEm,
    this.criadoEm,
  });

  final int id;
  final int coletaId;
  final int valorCentavos;
  final StatusProposta status;
  final int rodada;
  final String titulo;
  final MaterialCat categoria;
  final String vendedor;
  final String? justificativa;

  /// Preço que o anúncio tinha (o sugerido), para comparar com a proposta.
  final int? anunciadoCentavos;
  final String? quantidade;
  final DateTime? expiraEm;
  final DateTime? criadoEm;

  factory Proposta.fromJson(Map<String, dynamic> json) {
    final coleta = (json['coleta'] as Map?)?.cast<String, dynamic>();
    final materiais = (coleta?['materiais'] as List?) ?? const [];
    final primeiro = materiais.isEmpty
        ? null
        : (materiais.first as Map).cast<String, dynamic>();
    final descricao = (primeiro?['descricao'] as String?)?.trim() ?? '';
    final categoria = MaterialCat.doCodigo(primeiro?['categoria'] as String?);
    final gerador = (coleta?['gerador'] as Map?)?.cast<String, dynamic>();
    return Proposta(
      id: json['id'] as int,
      coletaId: (json['coletaId'] as int?) ?? (coleta?['id'] as int?) ?? 0,
      valorCentavos: (json['valorProposto'] as int?) ?? 0,
      status: StatusProposta.doCodigo(json['status'] as String?),
      rodada: (json['rodada'] as int?) ?? 1,
      titulo: descricao.isEmpty ? categoria.label : descricao,
      categoria: categoria,
      vendedor: (gerador?['nomeCompleto'] as String?) ?? 'Vendedor',
      justificativa: json['justificativa'] as String?,
      anunciadoCentavos: coleta?['precoSugerido'] as int?,
      quantidade: coleta?['quantidadeEstimada'] as String?,
      expiraEm: json['expiraEm'] is String
          ? DateTime.tryParse(json['expiraEm'] as String)?.toLocal()
          : null,
      criadoEm: json['criadoEm'] is String
          ? DateTime.tryParse(json['criadoEm'] as String)?.toLocal()
          : null,
    );
  }
}
