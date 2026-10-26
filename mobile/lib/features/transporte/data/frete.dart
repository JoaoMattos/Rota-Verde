import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/geo/distancia.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/material_visual.dart';
import '../../mapa/data/oferta.dart';

/// Como o frete é fechado.
enum ModeloDoFrete {
  /// O valor já vem do anúncio (o vendedor o definiu e o comprador o pagou):
  /// a transportadora aceita ou não. É o único jeito de o servidor criar um card
  /// hoje.
  fixo('Preço fixo', JTone.ok),

  /// A transportadora propõe o valor e o comprador decide. O servidor ainda
  /// aceita proposta, mas nenhum fluxo atual cria card assim: só aparece em
  /// cards antigos.
  leilao('Leilão de frete', JTone.warn);

  const ModeloDoFrete(this.rotulo, this.tom);

  final String rotulo;
  final JTone tom;

  static ModeloDoFrete doCodigo(String? codigo) =>
      codigo == 'negociavel' ? leilao : fixo;
}

/// O estado de uma proposta de transporte (`PropostaTransporteStatus`).
enum StatusDoFrete {
  /// Para quem propôs: o comprador ainda não respondeu.
  pendente('Aguardando o comprador', JTone.warn),
  aceita('Aceita', JTone.ok),
  recusada('Recusada', JTone.bad),
  expirada('Expirada', JTone.neutral);

  const StatusDoFrete(this.rotulo, this.tom);

  final String rotulo;
  final JTone tom;

  static StatusDoFrete doCodigo(String? codigo) => StatusDoFrete.values
      .firstWhere((s) => s.name == codigo, orElse: () => pendente);
}

/// Um frete como a transportadora o vê: um card aberto (`GET
/// /transporte/disponiveis`) ou uma proposta dela (`GET
/// /transporte/minhas-propostas`). As duas rotas devolvem a mesma proposta, com
/// campos da coleta de tamanhos diferentes; o que uma não traz fica `null`.
///
/// Valores em **centavos**, como o `MoneyCodec` entrega. O app só mostra: a taxa
/// de transporte da plataforma sai no repasse, calculado no servidor.
class FreteDaTransportadora {
  const FreteDaTransportadora({
    required this.id,
    required this.coletaId,
    required this.modelo,
    required this.status,
    required this.materiais,
    required this.origem,
    this.freteCentavos,
    this.propostoCentavos,
    this.transportadoraId,
    this.prazo,
    this.observacoes,
    this.coletaStatus,
    this.quantidade,
    this.destino,
    this.latOrigem,
    this.lngOrigem,
    this.latDestino,
    this.lngDestino,
    this.agendadaPara,
    this.vendedor,
    this.lugarDoVendedor,
    this.respondidaEm,
    this.criadoEm,
  });

  /// O id da **proposta** de transporte (é com ele que se aceita ou propõe).
  final int id;
  final int coletaId;
  final ModeloDoFrete modelo;
  final StatusDoFrete status;
  final List<OfertaMaterial> materiais;
  final String origem;

  /// O frete do card (`valorFrete`): o combinado no preço fixo.
  final int? freteCentavos;

  /// O valor que uma transportadora propôs no leilão (`valorFretePropostos`).
  final int? propostoCentavos;

  /// Quem aceitou, ou quem fez a proposta pendente.
  final int? transportadoraId;
  final String? prazo;
  final String? observacoes;

  /// O estado da coleta; só `minhas-propostas` o traz.
  final String? coletaStatus;
  final String? quantidade;
  final String? destino;
  final double? latOrigem;
  final double? lngOrigem;
  final double? latDestino;
  final double? lngDestino;
  final DateTime? agendadaPara;
  final String? vendedor;
  final String? lugarDoVendedor;
  final DateTime? respondidaEm;
  final DateTime? criadoEm;

  bool get leilao => modelo == ModeloDoFrete.leilao;

  MaterialCat get categoriaPrincipal =>
      materiais.isEmpty ? MaterialCat.outro : materiais.first.categoria;

  /// O nome do lote: a descrição do primeiro material, ou o nome da categoria.
  String get titulo {
    if (materiais.isEmpty) return 'Material não descrito';
    final d = materiais.first.descricao;
    return d.isEmpty ? materiais.first.categoria.label : d;
  }

  /// "+ 2 materiais" quando o lote tem mais de um, ou `null` com um só.
  String? get outrosMateriais {
    if (materiais.length < 2) return null;
    return '+ ${materiais.length - 1} '
        '${materiais.length == 2 ? 'material' : 'materiais'}';
  }

  /// O texto da quantidade: o escrito pelo vendedor ou, na falta dele, a soma
  /// dos quilos declarados por material.
  String? get quantidadeTexto => textoDaQuantidade(quantidade, materiais);

  /// "Aprox. 1.200 kg · + 1 material": a linha de baixo do nome nos cards; vazia
  /// quando não há o que dizer (o card então não reserva a linha).
  String get resumoDaCarga => [?quantidadeTexto, ?outrosMateriais].join(' · ');

  /// Bairro ou último trecho do endereço de retirada.
  String get regiao {
    final partes = origem.split(',');
    return (partes.length > 1 ? partes.last : partes.first).trim();
  }

  /// A distância em linha reta entre a retirada e a entrega, se as duas
  /// posições existem.
  double? get distanciaKm {
    final a = latOrigem;
    final b = lngOrigem;
    final c = latDestino;
    final d = lngDestino;
    if (a == null || b == null || c == null || d == null) return null;
    if (a == 0 && b == 0) return null;
    return kmEntre(a, b, c, d);
  }

  String? get coletaMarcada => diaEHoraMarcados(agendadaPara);

  /// O valor que vale para esta transportadora: o que ela propôs, senão o
  /// frete do card (a mesma regra da web).
  int? get valorCentavos => propostoCentavos ?? freteCentavos;

  /// Ela fez a proposta pendente deste card de leilão.
  bool jaProposto(int usuarioId) =>
      leilao && transportadoraId == usuarioId && propostoCentavos != null;

  /// Outra transportadora tem proposta pendente neste leilão: enviar a sua
  /// **substitui** a dela (o servidor guarda uma só por card).
  bool outraProposta(int usuarioId) =>
      leilao &&
      status == StatusDoFrete.pendente &&
      transportadoraId != null &&
      transportadoraId != usuarioId &&
      propostoCentavos != null;

  factory FreteDaTransportadora.fromJson(Map<String, dynamic> json) {
    final coleta =
        (json['coleta'] as Map?)?.cast<String, dynamic>() ?? const {};
    final gerador = (coleta['gerador'] as Map?)?.cast<String, dynamic>();
    final cidade = (gerador?['cidade'] as String?)?.trim() ?? '';
    final estado = (gerador?['estado'] as String?)?.trim() ?? '';
    final nome = (gerador?['nomeCompleto'] as String?)?.trim();
    return FreteDaTransportadora(
      id: json['id'] as int,
      coletaId: (json['coletaId'] as int?) ?? (coleta['id'] as int?) ?? 0,
      modelo: ModeloDoFrete.doCodigo(
        (json['modeloPrecoTransporte'] ?? json['modeloPreco']) as String?,
      ),
      status: StatusDoFrete.doCodigo(json['status'] as String?),
      freteCentavos: json['valorFrete'] as int?,
      propostoCentavos: json['valorFretePropostos'] as int?,
      transportadoraId: json['transportadoraId'] as int?,
      prazo: _texto(json['prazoEstimado']),
      observacoes: _texto(json['observacoes']),
      coletaStatus: coleta['status'] as String?,
      quantidade: _texto(coleta['quantidadeEstimada']),
      materiais: [
        for (final m in (coleta['materiais'] as List?) ?? const [])
          if (m is Map) OfertaMaterial.fromJson(m.cast<String, dynamic>()),
      ],
      origem: _texto(coleta['enderecoOrigem']) ?? '',
      destino: _texto(coleta['enderecoDestino']),
      latOrigem: _numero(coleta['latOrigem']),
      lngOrigem: _numero(coleta['lngOrigem']),
      latDestino: _numero(coleta['latDestino']),
      lngDestino: _numero(coleta['lngDestino']),
      agendadaPara: _data(coleta['agendadaPara']),
      vendedor: nome == null || nome.isEmpty ? null : nome,
      lugarDoVendedor: [
        cidade,
        estado,
      ].where((t) => t.isNotEmpty).join(', ').nullSeVazio,
      respondidaEm: _data(json['respondidaEm']),
      criadoEm: _data(json['criadoEm']),
    );
  }
}

extension on String {
  String? get nullSeVazio => isEmpty ? null : this;
}

/// O texto da quantidade de uma carga: o que o vendedor escreveu ou, na falta
/// dele, a soma dos quilos declarados por material. `null` quando nenhum dos
/// dois existe.
String? textoDaQuantidade(String? escrito, List<OfertaMaterial> materiais) {
  final texto = escrito?.trim();
  if (texto != null && texto.isNotEmpty) return texto;
  var soma = 0.0;
  for (final m in materiais) {
    soma += m.pesoKg ?? 0;
  }
  return soma > 0 ? kg(soma) : null;
}

String? _texto(Object? valor) {
  if (valor is! String) return null;
  final t = valor.trim();
  return t.isEmpty ? null : t;
}

double? _numero(Object? valor) {
  if (valor is num) return valor.toDouble();
  if (valor is String) return double.tryParse(valor);
  return null;
}

DateTime? _data(Object? valor) =>
    valor is String ? DateTime.tryParse(valor) : null;

/// Os fretes de uma resposta de `/transporte/*` (`{ data: [...] }`, ou a lista
/// solta). Uma linha ilegível fica de fora, sem derrubar as outras.
List<FreteDaTransportadora> fretesDaResposta(Object? resposta) {
  final lista = switch (resposta) {
    {'data': final List<dynamic> d} => d,
    final List<dynamic> d => d,
    _ => throw const ApiException('Resposta inesperada da lista de fretes.'),
  };
  final fretes = <FreteDaTransportadora>[];
  for (final item in lista) {
    if (item is! Map) continue;
    try {
      fretes.add(FreteDaTransportadora.fromJson(item.cast<String, dynamic>()));
    } on Object {
      // Linha ilegível: segue com as outras.
    }
  }
  return fretes;
}

/// O estado da coleta em palavras ("Em trânsito"), como a web o mostra.
String rotuloDaColeta(String? status) => switch (status) {
  'disponivel' => 'Disponível',
  'negociando' => 'Negociando',
  'agendada' => 'Agendada',
  'em_transito' => 'Em trânsito',
  'finalizada' => 'Finalizada',
  'cancelada' => 'Cancelada',
  final outro? => outro,
  null => 'Sem estado',
};

/// O motivo de uma falha para a tela: a mensagem do servidor, que já é clara (a
/// de quem não tem o perfil de transportadora diz quais perfis a rota exige), ou
/// [padrao] quando o erro não veio dele.
String mensagemDeTransporte(Object erro, String padrao) =>
    erro is ApiException ? erro.message : padrao;

/// Os filtros de Minhas propostas.
enum FiltroDePropostas {
  todas('Todas'),
  aguardando('Aguardando'),
  aceitas('Aceitas'),
  encerradas('Encerradas');

  const FiltroDePropostas(this.rotulo);

  final String rotulo;

  bool aceita(FreteDaTransportadora f) => switch (this) {
    todas => true,
    aguardando => f.status == StatusDoFrete.pendente,
    aceitas => f.status == StatusDoFrete.aceita,
    encerradas =>
      f.status == StatusDoFrete.recusada || f.status == StatusDoFrete.expirada,
  };
}

/// O ícone do modelo, para os quadrinhos dos cards.
IconData iconeDoModelo(ModeloDoFrete m) => switch (m) {
  ModeloDoFrete.fixo => Icons.local_shipping_rounded,
  ModeloDoFrete.leilao => Icons.gavel_rounded,
};
