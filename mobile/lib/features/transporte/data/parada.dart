import 'package:flutter/material.dart';

import '../../../core/format/datas.dart';
import '../../../core/ui/feedback.dart';
import '../../mapa/data/oferta.dart';
import 'frete.dart';

/// Em que ponto está uma viagem aceita, do ponto de vista de quem transporta.
///
/// Sai do estado da coleta no servidor e, para "aguardando pagamento" e "pronta
/// para sair", da cobrança (`GET /pagamentos/:coletaId`, que quem transporta
/// pode ler depois do aceite): só com o valor em custódia o servidor deixa a
/// viagem começar, e ele recusaria o resto.
enum EtapaDaParada {
  /// Aceita, mas o valor ainda não está em custódia.
  aguardandoPagamento(
    'Aguardando pagamento',
    JTone.info,
    Icons.payments_rounded,
  ),

  /// Paga e em custódia: é hora de retirar a carga e partir.
  pronta('Pronta para sair', JTone.ok, Icons.local_shipping_rounded),

  emTransito('A caminho', JTone.info, Icons.route_rounded),

  /// O comprador confirmou o recebimento e o frete foi liberado.
  entregue('Entregue', JTone.ok, Icons.check_circle_rounded),
  cancelada('Cancelada', JTone.neutral, Icons.cancel_rounded),

  /// A compra desistiu e a coleta voltou ao mapa: o aceite não vale mais.
  desfeita('Sem efeito', JTone.neutral, Icons.undo_rounded);

  const EtapaDaParada(this.rotulo, this.tom, this.icone);

  final String rotulo;
  final JTone tom;
  final IconData icone;

  /// A viagem ainda está por fazer ou em andamento.
  bool get aberta =>
      this == aguardandoPagamento || this == pronta || this == emTransito;

  /// A etapa pede alguma coisa da transportadora agora.
  bool get pedeAcao => this == pronta;

  /// O botão que resolve a etapa, ou `null` quando só resta esperar.
  String? get acao => this == pronta ? 'Iniciar viagem' : null;
}

/// A etapa de uma viagem pelo estado da coleta. [pago]: a cobrança está em
/// custódia ou já foi liberada.
EtapaDaParada etapaDaParada(String? coletaStatus, {bool pago = false}) =>
    switch (coletaStatus) {
      'agendada' =>
        pago ? EtapaDaParada.pronta : EtapaDaParada.aguardandoPagamento,
      'em_transito' => EtapaDaParada.emTransito,
      'finalizada' => EtapaDaParada.entregue,
      'cancelada' => EtapaDaParada.cancelada,
      _ => EtapaDaParada.desfeita,
    };

/// A frase de uma linha que diz o que acontece agora com a viagem.
String situacaoDaParada(EtapaDaParada etapa) => switch (etapa) {
  EtapaDaParada.aguardandoPagamento =>
    'O valor ainda não está em custódia. A viagem só começa com ele.',
  EtapaDaParada.pronta =>
    'Pago e em custódia. Retire a carga com o vendedor e inicie a viagem.',
  EtapaDaParada.emTransito => 'A carga está a caminho do comprador.',
  EtapaDaParada.entregue =>
    'Entrega concluída: o comprador confirmou o recebimento.',
  EtapaDaParada.cancelada => 'Esta coleta foi cancelada.',
  EtapaDaParada.desfeita =>
    'A compra foi desfeita e a coleta voltou ao mapa. Este frete não vale mais.',
};

/// "Hoje · 09:00", "Amanhã · 14:30" ou "qui 29/10 · 09:00": quando a viagem
/// está marcada, visto de [agora]. `null` sem data.
String? quandoDaParada(DateTime? quando, DateTime agora) {
  if (quando == null) return null;
  final q = quando.toUtc();
  return '${rotuloDoDiaMarcado(quando, agora)} · ${hora(q.hour, q.minute)}';
}

/// Uma viagem da rota: o frete aceito e o que se sabe do estado dela.
class ParadaDaRota {
  const ParadaDaRota({required this.frete, required this.etapa});

  final FreteDaTransportadora frete;
  final EtapaDaParada etapa;

  int get id => frete.id;
  int get coletaId => frete.coletaId;
}

/// O que `GET /coletas/:id` acrescenta à viagem: o contato do vendedor, o
/// comprador, o destino (quando o servidor o souber) e o desfecho.
///
/// O servidor **não guarda o endereço do comprador**: `enderecoDestino` e a
/// posição de entrega não são gravados em ponto nenhum, então só o nome e a
/// cidade do comprador existem para mostrar.
class DetalheDaParada {
  const DetalheDaParada({
    this.vendedor,
    this.telefone,
    this.email,
    this.lugarDoVendedor,
    this.comprador,
    this.lugarDoComprador,
    this.destino,
    this.observacoes,
    this.motivoCancelamento,
    this.finalizadaEm,
    this.quantidade,
    this.materiais = const [],
  });

  /// A quantidade como o vendedor a escreveu ("Aprox. 1.200 kg"); a lista de
  /// propostas não a traz.
  final String? quantidade;
  final List<OfertaMaterial> materiais;

  /// O texto da quantidade (a escrita, ou a soma dos quilos por material).
  String? get quantidadeTexto => textoDaQuantidade(quantidade, materiais);

  final String? vendedor;
  final String? telefone;
  final String? email;
  final String? lugarDoVendedor;
  final String? comprador;
  final String? lugarDoComprador;
  final String? destino;
  final String? observacoes;
  final String? motivoCancelamento;
  final DateTime? finalizadaEm;

  factory DetalheDaParada.fromJson(Map<String, dynamic> json) {
    String? texto(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    String? lugar(Map<String, dynamic>? m) {
      final cidade = texto(m?['cidade']);
      final estado = texto(m?['estado']);
      final junto = [?cidade, ?estado].join(', ');
      return junto.isEmpty ? null : junto;
    }

    final gerador = (json['gerador'] as Map?)?.cast<String, dynamic>();
    final comprador = (json['comprador'] as Map?)?.cast<String, dynamic>();
    final fim = json['finalizadaEm'];
    return DetalheDaParada(
      vendedor: texto(gerador?['nomeCompleto']),
      telefone: texto(gerador?['telefone']),
      email: texto(gerador?['email']),
      lugarDoVendedor: lugar(gerador),
      comprador: texto(comprador?['nomeCompleto']),
      lugarDoComprador: lugar(comprador),
      destino: texto(json['enderecoDestino']),
      observacoes: texto(json['observacoes']),
      motivoCancelamento: texto(json['motivoCancelamento']),
      finalizadaEm: fim is String ? DateTime.tryParse(fim) : null,
      quantidade: texto(json['quantidadeEstimada']),
      materiais: [
        for (final m in (json['materiais'] as List?) ?? const [])
          if (m is Map) OfertaMaterial.fromJson(m.cast<String, dynamic>()),
      ],
    );
  }
}
