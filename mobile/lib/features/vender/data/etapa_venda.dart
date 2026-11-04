import 'package:flutter/material.dart';

import '../../../core/format/datas.dart';
import '../../../core/ui/feedback.dart';
import '../../mapa/data/oferta.dart';

/// Em que ponto está um anúncio, do ponto de vista de quem vende.
///
/// Sai do estado da coleta no servidor e, para "aguardando pagamento" e "pronta
/// para sair", da cobrança (`GET /pagamentos/:coletaId`): o vendedor só pode
/// pôr a carga na rua com o valor em custódia, e o servidor recusa se não
/// houver.
enum EtapaDaVenda {
  /// No mapa, sem comprador nem proposta.
  disponivel('Disponível', JTone.ok, Icons.storefront_rounded),

  /// Com propostas de preço, ainda sem comprador.
  negociando('Negociando', JTone.warn, Icons.handshake_rounded),

  /// Há comprador (preço fechado) escolhendo a data; ele tem 30 minutos.
  aguardandoData(
    'Aguardando o comprador',
    JTone.warn,
    Icons.hourglass_top_rounded,
  ),

  /// O comprador escolheu a data: o vendedor tem 48 h para aceitar a compra.
  aceitarCompra('Compra a aceitar', JTone.warn, Icons.rule_rounded),

  /// Aceita, esperando o pagamento do comprador.
  aguardandoPagamento(
    'Aguardando pagamento',
    JTone.info,
    Icons.payments_rounded,
  ),

  /// Paga e em custódia: a entrega pode começar.
  iniciarEntrega('Pronta para sair', JTone.ok, Icons.local_shipping_rounded),

  emTransito('Em trânsito', JTone.info, Icons.local_shipping_rounded),
  concluida('Finalizada', JTone.ok, Icons.check_circle_rounded),
  cancelada('Cancelada', JTone.neutral, Icons.cancel_rounded);

  const EtapaDaVenda(this.rotulo, this.tom, this.icone);

  final String rotulo;
  final JTone tom;
  final IconData icone;

  /// A etapa pede alguma coisa do vendedor agora.
  bool get pedeAcao => this == aceitarCompra || this == iniciarEntrega;

  /// O botão que resolve a etapa, ou `null` quando só resta esperar.
  String? get acao => switch (this) {
    aceitarCompra => 'Responder à compra',
    iniciarEntrega => 'Iniciar entrega',
    _ => null,
  };
}

/// A etapa de um anúncio (uma [Oferta] do próprio vendedor). [pago] vale para
/// as agendadas: a cobrança está em custódia ou já foi liberada.
EtapaDaVenda etapaDaVenda(Oferta o, {bool pago = false}) => switch (o.status) {
  'disponivel' =>
    o.compradorId == null
        ? EtapaDaVenda.disponivel
        : EtapaDaVenda.aguardandoData,
  'negociando' =>
    o.compradorId == null
        ? EtapaDaVenda.negociando
        : (o.agendadaPara == null
              ? EtapaDaVenda.aguardandoData
              : EtapaDaVenda.aceitarCompra),
  'agendada' =>
    pago ? EtapaDaVenda.iniciarEntrega : EtapaDaVenda.aguardandoPagamento,
  'em_transito' => EtapaDaVenda.emTransito,
  'finalizada' => EtapaDaVenda.concluida,
  _ => EtapaDaVenda.cancelada,
};

/// A frase de uma linha que diz o que acontece agora com o anúncio.
String situacaoDaVenda(
  Oferta o, {
  int propostasPendentes = 0,
  bool pago = false,
}) {
  switch (etapaDaVenda(o, pago: pago)) {
    case EtapaDaVenda.disponivel:
      return 'Visível no mapa.';
    case EtapaDaVenda.negociando:
      return switch (propostasPendentes) {
        0 => 'Em negociação.',
        1 => '1 proposta pendente.',
        final n => '$n propostas pendentes.',
      };
    case EtapaDaVenda.aguardandoData:
      return 'O comprador está escolhendo a data da coleta.';
    case EtapaDaVenda.aceitarCompra:
      final prazo = o.expiraEm?.toLocal();
      return prazo == null
          ? 'Responda à compra.'
          : 'Responda até ${diaCurto(prazo)} às '
                '${hora(prazo.hour, prazo.minute)}.';
    case EtapaDaVenda.aguardandoPagamento:
      return 'Aguardando o comprador pagar. A entrega só começa com o valor '
          'em custódia.';
    case EtapaDaVenda.iniciarEntrega:
      return 'Pago e em custódia. A entrega já pode começar.';
    case EtapaDaVenda.emTransito:
      return 'O material está a caminho do comprador.';
    case EtapaDaVenda.concluida:
      return 'Venda concluída. O valor foi liberado.';
    case EtapaDaVenda.cancelada:
      return o.motivoCancelamento?.trim().isNotEmpty == true
          ? o.motivoCancelamento!.trim()
          : 'Este anúncio foi cancelado.';
  }
}

/// Os filtros de Minhas coletas (os da web, mais "Em trânsito").
enum FiltroDeColetas {
  todas('Todas'),
  disponiveis('Disponíveis'),
  negociando('Negociando'),
  agendadas('Agendadas'),
  emTransito('Em trânsito'),
  finalizadas('Finalizadas');

  const FiltroDeColetas(this.rotulo);

  final String rotulo;

  bool aceita(Oferta o) => switch (this) {
    todas => true,
    disponiveis => o.status == 'disponivel',
    negociando => o.status == 'negociando',
    agendadas => o.status == 'agendada',
    emTransito => o.status == 'em_transito',
    finalizadas => o.status == 'finalizada',
  };
}
