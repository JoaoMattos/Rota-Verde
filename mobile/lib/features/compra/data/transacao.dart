import '../../mapa/data/oferta.dart';

/// O fechamento de uma compra concluída (`GET /compras/:id/transacao`).
///
/// Os valores gravados são a verdade histórica da compra: o servidor já devolve
/// os derivados somados em centavos, e o app **só mostra**, sem refazer conta.
class TransacaoDaCompra {
  const TransacaoDaCompra({
    required this.valorCompraCentavos,
    required this.comissaoCompradorCentavos,
    required this.freteCobradoCentavos,
    required this.totalCompradorCentavos,
    required this.liquidoVendedorCentavos,
    required this.liquidoTransportadoraCentavos,
    this.comissaoVendedorCentavos = 0,
    this.comissaoTransporteCentavos = 0,
    this.fretePagoTerceiroCentavos = 0,
    this.tipoLogistica,
  });

  final int valorCompraCentavos;
  final int comissaoCompradorCentavos;

  /// Frete que o comprador pagou (zero na retirada).
  final int freteCobradoCentavos;
  final int totalCompradorCentavos;
  final int liquidoVendedorCentavos;

  /// Quanto fica para a transportadora; zero quando não houve frete de terceiro.
  final int liquidoTransportadoraCentavos;

  /// A taxa da plataforma descontada do vendedor.
  final int comissaoVendedorCentavos;

  /// A taxa da plataforma descontada do frete.
  final int comissaoTransporteCentavos;

  /// O frete que foi para a transportadora (zero quando o vendedor entregou).
  final int fretePagoTerceiroCentavos;
  final Modalidade? tipoLogistica;

  factory TransacaoDaCompra.fromJson(Map<String, dynamic> json) =>
      TransacaoDaCompra(
        valorCompraCentavos: (json['valorCompra'] as int?) ?? 0,
        comissaoCompradorCentavos: (json['comissaoComprador'] as int?) ?? 0,
        freteCobradoCentavos: (json['freteCobrado'] as int?) ?? 0,
        totalCompradorCentavos: (json['totalComprador'] as int?) ?? 0,
        liquidoVendedorCentavos: (json['liquidoVendedor'] as int?) ?? 0,
        liquidoTransportadoraCentavos:
            (json['liquidoTransportadora'] as int?) ?? 0,
        comissaoVendedorCentavos: (json['comissaoVendedor'] as int?) ?? 0,
        comissaoTransporteCentavos: (json['comissaoTransporte'] as int?) ?? 0,
        fretePagoTerceiroCentavos: (json['valorFrete'] as int?) ?? 0,
        tipoLogistica: Modalidade.doCodigo(json['tipoLogistica'] as String?),
      );
}
