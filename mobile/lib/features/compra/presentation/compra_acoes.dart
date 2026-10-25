import 'package:flutter/widgets.dart';

import '../../mapa/data/oferta.dart';
import '../data/etapa_compra.dart';
import 'compra_sheets.dart';
import 'entrega_sheet.dart';
import 'pagamento_sheet.dart';
import 'recebimento_sheet.dart';

/// Faz o que a etapa da compra pede, abrindo a folha certa: escolher a data
/// (retomando a reserva), escolher como o material chega (e seguir ao
/// pagamento), pagar ou confirmar o recebimento com a foto.
///
/// Devolve `true` se algo pode ter mudado no servidor, para quem chamou
/// recarregar. Etapas que só esperam (o vendedor, o transporte) não têm ação.
Future<bool> agirNaEtapa(BuildContext context, Oferta oferta) async {
  switch (etapaDaCompra(oferta)) {
    case EtapaCompra.escolherData:
      await mostrarCompra(context, oferta: oferta, retomar: true);
      return true;
    case EtapaCompra.escolherEntrega:
      final escolhida = await mostrarEntrega(context, oferta: oferta);
      if (escolhida == null || !context.mounted) return escolhida != null;
      await mostrarPagamento(context, oferta: oferta, tipoLogistica: escolhida);
      return true;
    case EtapaCompra.pagamento:
      return mostrarPagamento(context, oferta: oferta);
    case EtapaCompra.aCaminho:
      return mostrarRecebimento(context, oferta: oferta);
    case EtapaCompra.aguardandoVendedor:
    case EtapaCompra.concluida:
    case EtapaCompra.cancelada:
      return false;
  }
}
