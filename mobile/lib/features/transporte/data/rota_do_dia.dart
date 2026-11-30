import '../../../core/format/datas.dart';
import '../../mapa/data/oferta.dart';

/// O que se faz numa parada: pegar a carga ou deixá-la.
enum TipoDeParada {
  retirada('retirada', 'Retirada'),
  entrega('entrega', 'Entrega');

  const TipoDeParada(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static TipoDeParada? doCodigo(String? codigo) {
    for (final t in values) {
      if (t.codigo == codigo) return t;
    }
    return null;
  }
}

/// O papel de alguém numa coleta da rota: o de quem pediu a rota (`papel` da
/// parada) ou o da pessoa de contato (`contato.papel`).
enum PapelNaParada {
  transportadora('transportadora', 'Transportadora'),
  comprador('comprador', 'Comprador'),
  vendedor('vendedor', 'Vendedor');

  const PapelNaParada(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static PapelNaParada? doCodigo(String? codigo) {
    for (final p in values) {
      if (p.codigo == codigo) return p;
    }
    return null;
  }
}

/// Com quem falar numa parada. O servidor só manda o contato para quem
/// participa da coleta.
class ContatoDaParada {
  const ContatoDaParada({
    this.papel,
    this.nome,
    this.empresa,
    this.telefone,
    this.email,
  });

  final PapelNaParada? papel;
  final String? nome;
  final String? empresa;
  final String? telefone;
  final String? email;

  /// Nada para mostrar (o servidor mandou o objeto vazio).
  bool get vazio =>
      nome == null && empresa == null && telefone == null && email == null;

  factory ContatoDaParada.fromJson(Map<String, dynamic> json) =>
      ContatoDaParada(
        papel: PapelNaParada.doCodigo(json['papel'] as String?),
        nome: _texto(json['nome']),
        empresa: _texto(json['empresa']),
        telefone: _texto(json['telefone']),
        email: _texto(json['email']),
      );
}

/// Uma parada da rota do dia (`GET /rota/minha`), já na ordem em que fazê-la.
class ParadaDoDia {
  const ParadaDoDia({
    required this.ordem,
    required this.chave,
    required this.coletaId,
    required this.tipo,
    this.papel,
    this.tipoLogistica,
    this.status,
    this.endereco,
    this.latitude,
    this.longitude,
    this.horaInicio,
    this.horaFim,
    this.materiais = const [],
    this.quantidade,
    this.contato,
    this.distanciaDaAnteriorKm,
  });

  /// 1, 2, 3… como o servidor ordenou.
  final int ordem;

  /// "coleta-12-retirada": única na rota.
  final String chave;
  final int coletaId;
  final TipoDeParada tipo;

  /// O papel de quem pediu a rota nesta coleta.
  final PapelNaParada? papel;
  final Modalidade? tipoLogistica;

  /// `agendada` ou `em_transito`.
  final String? status;
  final String? endereco;
  final double? latitude;
  final double? longitude;

  /// "09:00" e "11:00", como o vendedor cadastrou (sem fuso a converter).
  final String? horaInicio;
  final String? horaFim;
  final List<String> materiais;
  final String? quantidade;
  final ContatoDaParada? contato;

  /// Em linha reta, da parada anterior; `null` na primeira.
  final double? distanciaDaAnteriorKm;

  /// "09:00 às 11:00", "A partir das 09:00" ou `null` sem horário.
  String? get horario {
    final inicio = horaInicio;
    if (inicio == null) return null;
    final fim = horaFim;
    return fim == null ? 'A partir das $inicio' : '$inicio às $fim';
  }

  /// "Agendada" ou "Em trânsito".
  String get situacao => switch (status) {
    'em_transito' => 'Em trânsito',
    'agendada' => 'Agendada',
    _ => 'Marcada',
  };

  bool get emTransito => status == 'em_transito';

  factory ParadaDoDia.fromJson(Map<String, dynamic> json) {
    final janela = (json['janela'] as Map?)?.cast<String, dynamic>();
    final contato = json['contato'];
    final lido = contato is Map
        ? ContatoDaParada.fromJson(contato.cast<String, dynamic>())
        : null;
    final tipo = TipoDeParada.doCodigo(json['tipo'] as String?);
    if (tipo == null) {
      throw const FormatException('Parada sem tipo (retirada ou entrega).');
    }
    final coletaId = json['coletaId'] as int;
    return ParadaDoDia(
      ordem: (json['ordem'] as int?) ?? 0,
      chave: (json['chave'] as String?) ?? 'coleta-$coletaId-${tipo.codigo}',
      coletaId: coletaId,
      tipo: tipo,
      papel: PapelNaParada.doCodigo(json['papel'] as String?),
      tipoLogistica: Modalidade.doCodigo(json['tipoLogistica'] as String?),
      status: _texto(json['status']),
      endereco: _texto(json['endereco']),
      latitude: _numero(json['latitude']),
      longitude: _numero(json['longitude']),
      horaInicio: _texto(janela?['horaInicio']),
      horaFim: _texto(janela?['horaFim']),
      materiais: [
        for (final m in (json['materiais'] as List?) ?? const [])
          ?_texto(m is Map ? m['descricao'] : m),
      ],
      quantidade: _texto(json['quantidadeEstimada']),
      contato: lido == null || lido.vazio ? null : lido,
      distanciaDaAnteriorKm: _numero(json['distanciaDaAnteriorKm']),
    );
  }
}

/// A rota de um dia: as paradas em ordem.
class RotaDoDia {
  const RotaDoDia({required this.dia, required this.paradas, this.fusoHorario});

  /// Só a data.
  final DateTime dia;
  final String? fusoHorario;
  final List<ParadaDoDia> paradas;

  bool get vazia => paradas.isEmpty;

  /// A soma das distâncias entre as paradas, em linha reta, ou `null` sem
  /// nenhuma.
  double? get distanciaTotalKm {
    final trechos = [for (final p in paradas) ?p.distanciaDaAnteriorKm];
    if (trechos.isEmpty) return null;
    return trechos.fold<double>(0, (s, km) => s + km);
  }

  /// Lê a resposta de `GET /rota/minha`. Parada ilegível fica de fora (as
  /// outras seguem), e a ordem é a do servidor ([ParadaDoDia.ordem]).
  /// [pedido] é o dia que o app pediu, para quando a resposta não diz.
  factory RotaDoDia.fromJson(Map<String, dynamic> json, {DateTime? pedido}) {
    final paradas = <ParadaDoDia>[];
    for (final p in (json['paradas'] as List?) ?? const []) {
      if (p is! Map) continue;
      try {
        paradas.add(ParadaDoDia.fromJson(p.cast<String, dynamic>()));
      } on Object {
        // Parada ilegível: segue com as outras.
      }
    }
    paradas.sort((a, b) => a.ordem.compareTo(b.ordem));
    return RotaDoDia(
      dia:
          diaDaApi(json['dia']) ??
          soData(pedido ?? hojeEmSaoPaulo(DateTime.now())),
      fusoHorario: _texto(json['fusoHorario']),
      paradas: paradas,
    );
  }
}

/// O dia de hoje em São Paulo, que é o "hoje" do servidor. Brasília está em
/// UTC−3 o ano todo desde 2019 (sem horário de verão), então a conta não
/// depende do fuso do aparelho: um celular em outro fuso pede o mesmo dia que
/// o servidor entende por hoje.
DateTime hojeEmSaoPaulo(DateTime agora) =>
    soData(agora.toUtc().subtract(const Duration(hours: 3)));

/// "2026-11-30" lido como data, ou `null`.
DateTime? diaDaApi(Object? texto) {
  if (texto is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(texto.trim());
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// "Hoje", "Amanhã", "Ontem" ou "qui 03/12", visto de [hoje].
String rotuloDoDia(DateTime dia, DateTime hoje) {
  // Em UTC: entre duas meias-noites locais com horário de verão no meio, a
  // diferença seria de 23 h, e "amanhã" viraria "hoje".
  final dias = DateTime.utc(
    dia.year,
    dia.month,
    dia.day,
  ).difference(DateTime.utc(hoje.year, hoje.month, hoje.day)).inDays;
  return switch (dias) {
    0 => 'Hoje',
    1 => 'Amanhã',
    -1 => 'Ontem',
    _ => diaCurto(dia),
  };
}

String? _texto(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

double? _numero(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}
