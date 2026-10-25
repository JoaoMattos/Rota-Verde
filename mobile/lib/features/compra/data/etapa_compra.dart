import '../../../core/format/datas.dart';
import '../../../core/ui/feedback.dart';
import '../../mapa/data/oferta.dart';

/// Em que ponto está uma compra, do ponto de vista de quem comprou.
///
/// Sai do estado da coleta no servidor, sem inventar etapa: o que diferencia
/// "escolher data" de "aguardando o vendedor" é só a data já estar gravada, e o
/// que diferencia "escolher entrega" de "pagamento" é a modalidade já estar
/// escolhida. Se o pagamento já caiu em custódia, quem sabe é a cobrança
/// (`GET /pagamentos/:id`), e o detalhe da compra a consulta.
enum EtapaCompra {
  /// A oferta está reservada e falta escolher a data (30 minutos).
  escolherData('Escolher data', JTone.warn),

  /// A data foi enviada e o vendedor tem 48 h para aceitar.
  aguardandoVendedor('Aguardando vendedor', JTone.warn),

  /// O vendedor aceitou; falta escolher como o material chega.
  escolherEntrega('Escolher entrega', JTone.info),

  /// Entrega escolhida; falta pagar (ou o pagamento já está em custódia).
  pagamento('Pagamento', JTone.info),

  /// O material está a caminho; falta confirmar o recebimento.
  aCaminho('Em trânsito', JTone.info),

  concluida('Concluída', JTone.ok),
  cancelada('Cancelada', JTone.neutral);

  const EtapaCompra(this.rotulo, this.tom);

  final String rotulo;
  final JTone tom;

  /// O rótulo do botão que resolve a etapa, ou `null` quando não há o que
  /// fazer (esperar o vendedor, por exemplo).
  String? get acao => switch (this) {
    escolherData => 'Escolher data',
    escolherEntrega => 'Escolher entrega',
    pagamento => 'Pagar',
    aCaminho => 'Confirmar recebimento',
    _ => null,
  };

  /// A etapa pede alguma coisa da pessoa agora.
  bool get pedeAcao => switch (this) {
    escolherData || escolherEntrega || pagamento || aCaminho => true,
    _ => false,
  };
}

/// A etapa de uma compra (uma [Oferta] com comprador).
EtapaCompra etapaDaCompra(Oferta o) => switch (o.status) {
  'negociando' =>
    o.agendadaPara == null
        ? EtapaCompra.escolherData
        : EtapaCompra.aguardandoVendedor,
  'agendada' =>
    o.tipoLogistica == null
        ? EtapaCompra.escolherEntrega
        : EtapaCompra.pagamento,
  'em_transito' => EtapaCompra.aCaminho,
  'finalizada' => EtapaCompra.concluida,
  _ => EtapaCompra.cancelada,
};

/// "qui 29/10 · 09:00": o dia e a hora da coleta que a pessoa escolheu.
///
/// Lidos em UTC, como as janelas: o servidor monta `agendadaPara` com a hora
/// que o vendedor digitou, e converter para o fuso do aparelho a deslocaria.
String? coletaAgendadaTexto(Oferta o) {
  final quando = o.agendadaPara?.toUtc();
  if (quando == null) return null;
  final dia = DateTime(quando.year, quando.month, quando.day);
  return '${diaCurto(dia)} · ${hora(quando.hour, quando.minute)}';
}

/// A frase de uma linha que diz o que acontece agora com a compra.
String situacaoDaCompra(Oferta o, {DateTime? agora}) {
  switch (etapaDaCompra(o)) {
    case EtapaCompra.escolherData:
      return 'Escolha a data da coleta. A oferta está reservada para você.';
    case EtapaCompra.aguardandoVendedor:
      final prazo = o.expiraEm?.toLocal();
      return prazo == null
          ? 'Aguardando o vendedor aceitar a compra.'
          : 'O vendedor responde até ${diaCurto(prazo)} às '
                '${hora(prazo.hour, prazo.minute)}.';
    case EtapaCompra.escolherEntrega:
      return 'O vendedor aceitou. Escolha como o material chega.';
    case EtapaCompra.pagamento:
      return 'Falta o pagamento, que fica em custódia até você receber.';
    case EtapaCompra.aCaminho:
      return 'O material está a caminho. Confirme quando chegar.';
    case EtapaCompra.concluida:
      return 'Compra concluída.';
    case EtapaCompra.cancelada:
      return o.motivoCancelamento?.trim().isNotEmpty == true
          ? o.motivoCancelamento!.trim()
          : 'Esta compra foi desfeita.';
  }
}

/// Os filtros da lista (os mesmos da web).
enum FiltroDeCompras {
  todas('Todas'),
  negociando('Negociando'),
  agendadas('Agendadas'),
  emTransito('Em trânsito'),
  finalizadas('Finalizadas');

  const FiltroDeCompras(this.rotulo);

  final String rotulo;

  bool aceita(Oferta o) => switch (this) {
    todas => true,
    negociando => o.status == 'negociando',
    agendadas => o.status == 'agendada',
    emTransito => o.status == 'em_transito',
    finalizadas => o.status == 'finalizada',
  };
}
