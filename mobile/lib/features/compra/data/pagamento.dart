/// Situação de uma cobrança (`SituacaoPagamento` do servidor).
enum SituacaoPagamento {
  /// Aberta e esperando o comprador pagar (Pix).
  aguardando('aguardando'),

  /// Paga: o valor fica retido até o comprador confirmar o recebimento.
  emCustodia('em_custodia'),

  /// O valor foi liberado ao vendedor.
  liberado('liberado'),
  recusado('recusado'),
  expirado('expirado'),
  estornado('estornado'),
  cancelado('cancelado');

  const SituacaoPagamento(this.codigo);

  final String codigo;

  static SituacaoPagamento doCodigo(String? codigo) =>
      SituacaoPagamento.values.firstWhere(
        (s) => s.codigo == codigo,
        orElse: () => SituacaoPagamento.aguardando,
      );

  /// A cobrança ainda prende o fluxo (só pode haver uma assim por compra).
  bool get viva => this == aguardando || this == emCustodia;

  /// O comprador pode abrir outra cobrança (trocar de meio ou tentar de novo).
  bool get permiteNova => !viva && this != liberado;
}

/// Meio de pagamento.
enum MeioDePagamento {
  pix('pix', 'Pix'),
  credito('credito', 'Cartão de crédito'),
  debito('debito', 'Cartão de débito');

  const MeioDePagamento(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  bool get ehCartao => this != pix;

  static MeioDePagamento? doCodigo(String? codigo) {
    for (final m in values) {
      if (m.codigo == codigo) return m;
    }
    return null;
  }
}

/// Uma cobrança, como a API a apresenta. Valores em **centavos** (o
/// `MoneyCodec` converte); nada é calculado aqui.
///
/// Não existe campo de número de cartão: a API não tem PCI-DSS e o app nunca
/// recebe nem guarda dígito de cartão. O copia-e-cola do Pix só vem para o
/// comprador.
class Pagamento {
  const Pagamento({
    required this.id,
    required this.coletaId,
    required this.situacao,
    required this.meio,
    required this.simulado,
    required this.valorMaterialCentavos,
    required this.comissaoCompradorCentavos,
    required this.valorTotalCentavos,
    this.aviso,
    this.valorFreteCentavos,
    this.pixCopiaECola,
    this.pixExpiraEm,
    this.cartaoBandeira,
    this.cartaoFinal,
    this.cartaoParcelas,
    this.autorizacao,
    this.motivoRecusa,
    this.tentativa,
  });

  final int id;
  final int coletaId;
  final SituacaoPagamento situacao;
  final MeioDePagamento meio;

  /// Verdadeiro enquanto o provedor é de mentira: a tarja SIMULADO acompanha.
  final bool simulado;
  final String? aviso;
  final int valorMaterialCentavos;
  final int? valorFreteCentavos;
  final int comissaoCompradorCentavos;
  final int valorTotalCentavos;
  final String? pixCopiaECola;
  final DateTime? pixExpiraEm;
  final String? cartaoBandeira;
  final String? cartaoFinal;
  final int? cartaoParcelas;
  final String? autorizacao;
  final String? motivoRecusa;
  final int? tentativa;

  factory Pagamento.fromJson(Map<String, dynamic> json) => Pagamento(
    id: json['id'] as int,
    coletaId: json['coletaId'] as int,
    situacao: SituacaoPagamento.doCodigo(json['situacao'] as String?),
    meio:
        MeioDePagamento.doCodigo(json['meio'] as String?) ??
        MeioDePagamento.pix,
    simulado: json['simulado'] as bool? ?? true,
    aviso: json['aviso'] as String?,
    valorMaterialCentavos: (json['valorMaterial'] as int?) ?? 0,
    valorFreteCentavos: json['valorFrete'] as int?,
    comissaoCompradorCentavos: (json['comissaoComprador'] as int?) ?? 0,
    valorTotalCentavos: (json['valorTotal'] as int?) ?? 0,
    pixCopiaECola: json['pixCopiaECola'] as String?,
    pixExpiraEm: json['pixExpiraEm'] is String
        ? DateTime.tryParse(json['pixExpiraEm'] as String)?.toLocal()
        : null,
    cartaoBandeira: json['cartaoBandeira'] as String?,
    cartaoFinal: json['cartaoFinal'] as String?,
    cartaoParcelas: json['cartaoParcelas'] as int?,
    autorizacao: json['autorizacao'] as String?,
    motivoRecusa: json['motivoRecusa'] as String?,
    tentativa: json['tentativa'] as int?,
  );
}

/// Um cenário do catálogo de cartões de teste.
class CartaoDeTeste {
  const CartaoDeTeste({
    required this.id,
    required this.rotulo,
    required this.descricao,
  });

  final String id;
  final String rotulo;
  final String descricao;

  factory CartaoDeTeste.fromJson(Map<String, dynamic> json) => CartaoDeTeste(
    id: json['id'] as String,
    rotulo: (json['rotulo'] as String?) ?? json['id'] as String,
    descricao: (json['descricao'] as String?) ?? '',
  );
}

/// Quem processa o dinheiro (`GET /pagamentos/provedor`, rota pública).
class ProvedorDePagamento {
  const ProvedorDePagamento({
    required this.nome,
    required this.simulado,
    required this.aviso,
    required this.meios,
    required this.parcelasMaximas,
    required this.cartoesTeste,
  });

  final String nome;
  final bool simulado;
  final String aviso;
  final List<MeioDePagamento> meios;
  final int parcelasMaximas;
  final List<CartaoDeTeste> cartoesTeste;

  factory ProvedorDePagamento.fromJson(Map<String, dynamic> json) =>
      ProvedorDePagamento(
        nome: (json['nome'] as String?) ?? 'Provedor',
        simulado: json['simulado'] as bool? ?? true,
        aviso: (json['aviso'] as String?) ?? '',
        meios: [
          for (final m in (json['meios'] as List?) ?? const [])
            ?MeioDePagamento.doCodigo(m as String?),
        ],
        parcelasMaximas: (json['parcelasMaximas'] as int?) ?? 1,
        cartoesTeste: [
          for (final c in (json['cartoesTeste'] as List?) ?? const [])
            CartaoDeTeste.fromJson((c as Map).cast<String, dynamic>()),
        ],
      );
}

/// A conta que o servidor fechou para a compra (`resumoFinanceiro`), pronta
/// para mostrar. O app **nunca** recalcula frete nem comissão.
class ResumoFinanceiro {
  const ResumoFinanceiro({
    required this.valorMaterialCentavos,
    required this.freteCobradoCentavos,
    required this.comissaoCompradorCentavos,
    required this.totalCompradorCentavos,
  });

  final int valorMaterialCentavos;
  final int freteCobradoCentavos;
  final int comissaoCompradorCentavos;
  final int totalCompradorCentavos;

  factory ResumoFinanceiro.fromJson(Map<String, dynamic> json) =>
      ResumoFinanceiro(
        valorMaterialCentavos: (json['valorMaterial'] as int?) ?? 0,
        freteCobradoCentavos: (json['freteCobrado'] as int?) ?? 0,
        comissaoCompradorCentavos: (json['comissaoComprador'] as int?) ?? 0,
        totalCompradorCentavos: (json['totalComprador'] as int?) ?? 0,
      );
}
