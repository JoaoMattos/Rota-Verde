import 'dados.dart';

/// Os status que a Torre desenha no mapa, na ordem da legenda.
const statusDoMapa = ['disponivel', 'negociando', 'agendada', 'em_transito'];

/// Os contadores do alto da Torre. O servidor entrega pronto; o app só mostra.
class ContadoresDaTorre {
  const ContadoresDaTorre({
    this.pedidosAtivos = 0,
    this.emTransito = 0,
    this.usuariosOnline = 0,
    this.requisicoesPorMinuto = 0,
    this.taxaErros5xx = 0,
    this.erros5xx = 0,
    this.requisicoesNaHora = 0,
    this.p95Ms,
  });

  final int pedidosAtivos;
  final int emTransito;
  final int usuariosOnline;
  final double requisicoesPorMinuto;

  /// Fração (0,02 = 2%).
  final double taxaErros5xx;
  final int erros5xx;
  final int requisicoesNaHora;
  final int? p95Ms;

  /// Acima de 2% de 5xx na hora o painel pinta o contador de âmbar.
  bool get errosAltos => taxaErros5xx > 0.02;

  factory ContadoresDaTorre.fromJson(Object? v) {
    final j = mapaDe(v);
    return ContadoresDaTorre(
      pedidosAtivos: inteiroDe(j['pedidosAtivos']) ?? 0,
      emTransito: inteiroDe(j['emTransito']) ?? 0,
      usuariosOnline: inteiroDe(j['usuariosOnline']) ?? 0,
      requisicoesPorMinuto: numeroDe(j['requisicoesPorMinuto']) ?? 0,
      taxaErros5xx: numeroDe(j['taxaErros5xx']) ?? 0,
      erros5xx: inteiroDe(j['erros5xx']) ?? 0,
      requisicoesNaHora: inteiroDe(j['requisicoesNaHora']) ?? 0,
      p95Ms: inteiroDe(j['p95Ms']),
    );
  }
}

/// Uma coleta viva no mapa.
class PontoDoMapa {
  const PontoDoMapa({
    required this.id,
    required this.status,
    this.lat,
    this.lng,
  });

  final int id;
  final String status;
  final double? lat;
  final double? lng;

  /// Coleta cadastrada sem coordenada (o preenchimento retroativo ainda está
  /// pendente) não pode derrubar a tela: simplesmente não aparece no mapa.
  bool get valido =>
      lat != null &&
      lng != null &&
      lat!.isFinite &&
      lng!.isFinite &&
      lat!.abs() <= 90 &&
      lng!.abs() <= 180;

  static PontoDoMapa? de(Map<String, dynamic> j) {
    final id = inteiroDe(j['id']);
    if (id == null) return null;
    return PontoDoMapa(
      id: id,
      status: textoDe(j['status']) ?? '',
      lat: numeroDe(j['lat']),
      lng: numeroDe(j['lng']),
    );
  }
}

/// Uma linha do feed de eventos.
class EventoDaTorre {
  const EventoDaTorre({
    required this.em,
    required this.tipo,
    required this.texto,
    this.alerta = false,
    this.coletaId,
  });

  final DateTime? em;
  final String tipo;
  final String texto;
  final bool alerta;
  final int? coletaId;

  /// O tipo como a tela o escreve.
  String get rotuloDoTipo => switch (tipo) {
    'PAGAMENTO' => 'Pagamento',
    'DOCUMENTO' => 'Documento',
    'NOVA_COLETA' => 'Nova coleta',
    'CANCELADA' => 'Cancelada',
    'CADASTRO' => 'Cadastro',
    'LOGIN_FALHO' => 'Login falho',
    _ => tipo,
  };

  factory EventoDaTorre.fromJson(Map<String, dynamic> j) => EventoDaTorre(
    em: dataDe(j['em']),
    tipo: textoDe(j['tipo']) ?? '',
    texto: textoDe(j['texto']) ?? '',
    alerta: j['severidade'] == 'alerta',
    coletaId: inteiroDe(j['coletaId']),
  );
}

class SeriesDaTorre {
  const SeriesDaTorre({
    this.requisicoesPorMinuto = const [],
    this.erros5xxPorMinuto = const [],
    this.novosPedidosPorHora = const [],
    this.pagamentosPorHora = const [],
  });

  final List<double> requisicoesPorMinuto;
  final List<double> erros5xxPorMinuto;
  final List<double> novosPedidosPorHora;
  final List<double> pagamentosPorHora;

  static double soma(List<double> v) => v.fold(0, (s, n) => s + n);

  factory SeriesDaTorre.fromJson(Object? v) {
    final j = mapaDe(v);
    return SeriesDaTorre(
      requisicoesPorMinuto: numerosDe(j['requisicoesPorMinuto']),
      erros5xxPorMinuto: numerosDe(j['erros5xxPorMinuto']),
      novosPedidosPorHora: numerosDe(j['novosPedidosPorHora']),
      pagamentosPorHora: numerosDe(j['pagamentosPorHora']),
    );
  }
}

/// `GET /admin/torre`: a visão da Torre de controle.
class TorreVisao {
  const TorreVisao({
    required this.contadores,
    required this.porStatus,
    required this.mapa,
    required this.eventos,
    required this.series,
    this.geradoEm,
  });

  final DateTime? geradoEm;
  final ContadoresDaTorre contadores;
  final Map<String, int> porStatus;
  final List<PontoDoMapa> mapa;
  final List<EventoDaTorre> eventos;
  final SeriesDaTorre series;

  int get totalAlertas => eventos.where((e) => e.alerta).length;

  /// Os pontos que dá para desenhar, de um status ou de todos.
  List<PontoDoMapa> pontos([String? status]) => [
    for (final p in mapa)
      if (p.valido && (status == null || p.status == status)) p,
  ];

  List<EventoDaTorre> eventosVisiveis({required bool soAlertas}) => [
    for (final e in eventos)
      if (!soAlertas || e.alerta) e,
  ];

  factory TorreVisao.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    return TorreVisao(
      geradoEm: dataDe(j['geradoEm']),
      contadores: ContadoresDaTorre.fromJson(j['contadores']),
      porStatus: {
        for (final e in mapaDe(j['porStatus']).entries)
          e.key: inteiroDe(e.value) ?? 0,
      },
      mapa: [for (final p in listaDe(j['mapa'])) ?PontoDoMapa.de(p)],
      eventos: [
        for (final e in listaDe(j['eventos'])) EventoDaTorre.fromJson(e),
      ],
      series: SeriesDaTorre.fromJson(j['series']),
    );
  }
}
