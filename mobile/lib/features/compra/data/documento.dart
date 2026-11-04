import '../../../core/ui/feedback.dart';

/// Os documentos que uma compra gera (`TipoDocumento` do servidor).
enum TipoDeDocumento {
  nfe('nfe', 'Nota Fiscal Eletrônica (NF-e)', 'XML', 'application/xml'),
  mtr(
    'mtr',
    'Manifesto de Transporte de Resíduos (MTR)',
    'JSON',
    'application/json',
  );

  const TipoDeDocumento(this.codigo, this.nome, this.formato, this.mime);

  final String codigo;
  final String nome;

  /// O arquivo "de verdade" do documento: o PDF é só o impresso dele.
  final String formato;
  final String mime;

  static TipoDeDocumento doCodigo(String? codigo) => TipoDeDocumento.values
      .firstWhere((t) => t.codigo == codigo, orElse: () => TipoDeDocumento.nfe);
}

/// Em que ponto está a emissão (`SituacaoDocumento`).
enum SituacaoDoDocumento {
  pendente('pendente', 'Emitindo…', JTone.warn),
  emitido('emitido', 'Emitido', JTone.ok),
  rejeitado('rejeitado', 'Rejeitado pelo órgão', JTone.bad),
  falhou('falhou', 'Falha na emissão', JTone.bad),
  cancelado('cancelado', 'Cancelado', JTone.neutral);

  const SituacaoDoDocumento(this.codigo, this.rotulo, this.tom);

  final String codigo;
  final String rotulo;
  final JTone tom;

  static SituacaoDoDocumento doCodigo(String? codigo) =>
      SituacaoDoDocumento.values.firstWhere(
        (s) => s.codigo == codigo,
        orElse: () => SituacaoDoDocumento.pendente,
      );

  /// Só o que falhou ou foi rejeitado se emite de novo: numeração fiscal não se
  /// repete.
  bool get reemitivel => this == falhou || this == rejeitado;
}

/// Um documento da compra, como `GET /documentos/:coletaId` o apresenta (sem o
/// conteúdo, que vem à parte e pode passar de 64 KB).
class DocumentoDaCompra {
  const DocumentoDaCompra({
    required this.id,
    required this.coletaId,
    required this.tipo,
    required this.situacao,
    required this.simulado,
    required this.temConteudo,
    this.numero,
    this.serie,
    this.chaveAcesso,
    this.codigoBarras,
    this.protocolo,
    this.valorTotalCentavos,
    this.temPendencias = false,
    this.motivoRecusa,
    this.tentativa = 1,
    this.emitidoEm,
    this.criadoEm,
    this.aviso,
  });

  final int id;
  final int coletaId;
  final TipoDeDocumento tipo;
  final SituacaoDoDocumento situacao;
  final bool simulado;
  final bool temConteudo;
  final String? numero;
  final String? serie;
  final String? chaveAcesso;
  final String? codigoBarras;
  final String? protocolo;
  final int? valorTotalCentavos;

  /// O cadastro tem lacunas que o emissor apontou. Quem compra não resolve
  /// nenhuma: a tela só diz que não afeta a compra, e a lista fica no servidor.
  final bool temPendencias;
  final String? motivoRecusa;
  final int tentativa;
  final DateTime? emitidoEm;
  final DateTime? criadoEm;
  final String? aviso;

  /// Quando o documento nasceu ou foi tentado pela última vez.
  DateTime? get data => emitidoEm ?? criadoEm;

  factory DocumentoDaCompra.fromJson(Map<String, dynamic> json) {
    DateTime? data(Object? v) =>
        v is String ? DateTime.tryParse(v)?.toLocal() : null;
    String? texto(Object? v) {
      final t = v?.toString().trim();
      return t == null || t.isEmpty ? null : t;
    }

    return DocumentoDaCompra(
      id: json['id'] as int,
      coletaId: (json['coletaId'] as int?) ?? 0,
      tipo: TipoDeDocumento.doCodigo(json['tipo'] as String?),
      situacao: SituacaoDoDocumento.doCodigo(json['situacao'] as String?),
      simulado: json['simulado'] as bool? ?? true,
      temConteudo: json['temConteudo'] as bool? ?? false,
      numero: texto(json['numero']),
      serie: texto(json['serie']),
      chaveAcesso: texto(json['chaveAcesso']),
      codigoBarras: texto(json['codigoBarras']),
      protocolo: texto(json['protocolo']),
      valorTotalCentavos: json['valorTotal'] as int?,
      temPendencias:
          json['pendencias'] is List && (json['pendencias'] as List).isNotEmpty,
      motivoRecusa: texto(json['motivoRecusa']),
      tentativa: (json['tentativa'] as int?) ?? 1,
      emitidoEm: data(json['emitidoEm']),
      criadoEm: data(json['criadoEm']),
      aviso: texto(json['aviso']),
    );
  }
}

/// Quem emite os documentos (`GET /documentos/provedor`, rota pública).
///
/// O aviso vem do servidor e nunca é escrito na tela: se um dia o emissor for
/// real, `simulado` vira `false` lá e a faixa some sozinha.
class ProvedorDeDocumentos {
  const ProvedorDeDocumentos({
    required this.nome,
    required this.simulado,
    required this.aviso,
  });

  final String nome;
  final bool simulado;
  final String aviso;

  factory ProvedorDeDocumentos.fromJson(Map<String, dynamic> json) =>
      ProvedorDeDocumentos(
        nome: (json['nome'] as String?) ?? (json['provedor'] as String?) ?? '',
        simulado: json['simulado'] as bool? ?? true,
        aviso: (json['aviso'] as String?) ?? '',
      );
}

/// O arquivo de um documento (`GET /documentos/item/:id`): o XML da NF-e ou o
/// JSON do manifesto, embrulhado com o aviso de simulação.
class ConteudoDoDocumento {
  const ConteudoDoDocumento({
    required this.id,
    required this.tipo,
    required this.nomeArquivo,
    required this.contentType,
    required this.conteudo,
    required this.simulado,
    this.aviso,
  });

  final int id;
  final TipoDeDocumento tipo;
  final String nomeArquivo;
  final String contentType;
  final String conteudo;
  final bool simulado;
  final String? aviso;

  factory ConteudoDoDocumento.fromJson(Map<String, dynamic> json) {
    final tipo = TipoDeDocumento.doCodigo(json['tipo'] as String?);
    return ConteudoDoDocumento(
      id: json['id'] as int,
      tipo: tipo,
      nomeArquivo:
          (json['nomeArquivo'] as String?) ??
          '${tipo.codigo}-${json['id']}.${tipo.formato.toLowerCase()}',
      contentType: (json['contentType'] as String?) ?? tipo.mime,
      conteudo: (json['conteudo'] as String?) ?? '',
      simulado: json['simulado'] as bool? ?? true,
      aviso: json['aviso'] as String?,
    );
  }
}
