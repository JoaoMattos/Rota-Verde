import '../../../core/format/brl.dart';
import '../../compra/data/transacao.dart';
import 'recolha.dart';

/// Uma linha da ficha de valores de uma recolha concluída.
class LinhaDeValor {
  const LinhaDeValor(this.rotulo, this.valor, {this.forte = false});

  final String rotulo;
  final String valor;

  /// A linha do total (o que a pessoa pagou ou recebeu).
  final bool forte;
}

/// Os valores de uma recolha concluída, do lado de quem a pessoa foi.
///
/// **Só mostra** o que o servidor gravou no fechamento
/// (`GET /compras/:id/transacao`): material, taxas, frete e os totais já vêm
/// calculados. O app não soma, não aplica taxa e não arredonda nada. O comprador
/// vê o que pagou; o vendedor e a transportadora, o líquido que ficou com eles.
List<LinhaDeValor> linhasDeValores(PapelNaRecolha papel, TransacaoDaCompra t) =>
    switch (papel) {
      PapelNaRecolha.comprou => [
        LinhaDeValor('Material', brl(t.valorCompraCentavos)),
        LinhaDeValor(
          'Frete',
          t.freteCobradoCentavos == 0
              ? 'Sem frete'
              : brl(t.freteCobradoCentavos),
        ),
        LinhaDeValor('Taxa da plataforma', brl(t.comissaoCompradorCentavos)),
        LinhaDeValor('Total pago', brl(t.totalCompradorCentavos), forte: true),
      ],
      PapelNaRecolha.vendeu => [
        LinhaDeValor('Material', brl(t.valorCompraCentavos)),
        LinhaDeValor('Taxa da plataforma', brl(t.comissaoVendedorCentavos)),
        LinhaDeValor(
          'Líquido recebido',
          brl(t.liquidoVendedorCentavos),
          forte: true,
        ),
      ],
      PapelNaRecolha.transportou => [
        LinhaDeValor('Frete', brl(t.fretePagoTerceiroCentavos)),
        LinhaDeValor('Taxa da plataforma', brl(t.comissaoTransporteCentavos)),
        LinhaDeValor(
          'Líquido recebido',
          brl(t.liquidoTransportadoraCentavos),
          forte: true,
        ),
      ],
    };
