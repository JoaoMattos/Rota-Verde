import 'dart:convert';

import '../../../core/format/quantidade.dart';
import '../../../core/geo/distancia.dart';
import '../../../core/ui/material_visual.dart';
import '../../compra/data/pagamento.dart';
import 'modo_de_transporte.dart';

/// Como o preço do anúncio funciona (`ModeloPreco` do servidor).
enum ModeloPreco {
  /// Preço fixo: quem compra aceita ou não.
  fixo('fixo'),

  /// Preço fixo que também aceita proposta.
  fixoNegociavel('fixo_negociavel'),

  /// Só proposta: sem preço definido.
  negociavel('negociavel');

  const ModeloPreco(this.codigo);

  final String codigo;

  static ModeloPreco doCodigo(String? codigo) => ModeloPreco.values.firstWhere(
    (m) => m.codigo == codigo,
    orElse: () => ModeloPreco.fixo,
  );

  bool get temPreco => this != ModeloPreco.negociavel;
  bool get aceitaProposta => this != ModeloPreco.fixo;
}

/// Modalidade de saída do material (`TipoLogistica`).
///
/// [label] é o rótulo neutro, que serve aos dois lados (o resumo do vendedor,
/// os relatórios). Para quem compra o texto é outro ("Você busca com
/// transporte próprio"): ver `modalidade_textos.dart`.
enum Modalidade {
  retirada('retirada', 'Comprador busca (transporte próprio)'),
  entregaGerador('entrega_gerador', 'O vendedor entrega'),
  terceirizada('terceirizada', 'Transportadora');

  const Modalidade(this.codigo, this.label);

  final String codigo;
  final String label;

  static Modalidade? doCodigo(String? codigo) {
    for (final m in values) {
      if (m.codigo == codigo) return m;
    }
    return null;
  }
}

/// Um material do lote.
class OfertaMaterial {
  const OfertaMaterial({
    required this.categoria,
    required this.descricao,
    this.pesoKg,
    this.pesoRealKg,
  });

  final MaterialCat categoria;
  final String descricao;

  /// "Peso por material", opcional, numérico.
  final double? pesoKg;

  /// O peso medido no recebimento, quando alguém o registrou.
  final double? pesoRealKg;

  factory OfertaMaterial.fromJson(Map<String, dynamic> json) => OfertaMaterial(
    categoria: MaterialCat.doCodigo(json['categoria'] as String?),
    descricao: (json['descricao'] as String?)?.trim() ?? '',
    pesoKg: _numero(json['quantidadeEstimadaKg']),
    pesoRealKg: _numero(json['quantidadeRealKg']),
  );
}

/// Uma oferta no mapa: o anúncio de um lote de resíduo (a "coleta" do
/// servidor). Valores em **centavos**, como o `MoneyCodec` entrega.
class Oferta {
  const Oferta({
    required this.id,
    required this.status,
    required this.modeloPreco,
    required this.enderecoOrigem,
    required this.latitude,
    required this.longitude,
    required this.materiais,
    required this.geradorId,
    required this.geradorNome,
    this.precoCentavos,
    this.freteCentavos,
    this.quantidade,
    this.observacoes,
    this.fotos = const [],
    this.totalDeFotos,
    this.miniaturas = const [],
    this.caminhosDasFotos = const [],
    this.modalidades = const [],
    this.modosTransporte = const [],
    this.previaFechamento,
    this.cidade,
    this.estado,
    this.avatarUrl,
    this.expiraEm,
    this.criadoEm,
    this.compradorId,
    this.transportadoraId,
    this.agendadaPara,
    this.tipoLogistica,
    this.finalizadaEm,
    this.canceladaEm,
    this.motivoCancelamento,
    this.atualizadoEm,
  });

  final int id;
  final String status;
  final ModeloPreco modeloPreco;

  /// Preço do lote: o final, se houver, senão o sugerido. `null` no modelo só
  /// proposta.
  final int? precoCentavos;

  /// Preço do frete que o vendedor informou; cobrado só com entrega.
  final int? freteCentavos;
  final String enderecoOrigem;
  final double latitude;
  final double longitude;

  /// Texto livre da quantidade aproximada ("Aprox. 1.200 kg").
  final String? quantidade;
  final String? observacoes;
  final List<String> fotos;

  /// Quantas fotos o anúncio tem de verdade. A lista do servidor
  /// (`GET /coletas`) traz só a miniatura da primeira foto e o total em
  /// `totalDeFotos`; a leitura do card traz a miniatura e o endereço de cada
  /// uma, e o total também. Sem o campo (servidor antigo), vale o que veio.
  final int? totalDeFotos;

  /// A capa leve de cada foto, POR POSIÇÃO (a 0 é a capa do anúncio): a
  /// miniatura que o servidor manda desde 02/12/2026, ou a foto embutida dos
  /// servidores de antes. `null` onde o app não tem capa para aquela foto.
  final List<String?> miniaturas;

  /// O caminho da foto inteira de cada posição, como a leitura do card o
  /// manda (`/coletas/7/fotos/0`), relativo ao endereço da API. A lista não o
  /// manda: [caminhoDaFoto] o monta pela posição, que é a mesma regra.
  final List<String?> caminhosDasFotos;

  /// Quantas fotos o anúncio tem, pelo melhor que o app sabe.
  int get quantasFotos => totalDeFotos ?? miniaturas.length;

  /// O caminho da foto INTEIRA da posição [indice] na API (junta-se ao
  /// endereço da API, como qualquer outra rota). É uma imagem, com cache: a
  /// lista nunca traz a foto inteira, só a miniatura.
  String caminhoDaFoto(int indice) {
    final dado = indice < caminhosDasFotos.length
        ? caminhosDasFotos[indice]
        : null;
    return dado ?? '/coletas/$id/fotos/$indice';
  }

  /// A capa leve da posição [indice], quando o app a tem.
  String? miniaturaDa(int indice) =>
      indice < miniaturas.length ? miniaturas[indice] : null;
  final List<OfertaMaterial> materiais;
  final List<Modalidade> modalidades;

  /// Quem faz o transporte nas janelas do anúncio (`modosTransporte`), na
  /// ordem terceiro, comprador, vendedor. As janelas antigas entram pelo modo
  /// mais próximo, que o servidor calcula. Vazio quando o servidor não manda.
  final List<ModoDeTransporte> modosTransporte;

  /// A conta que o servidor fechou para cada modalidade (`previaFechamento`),
  /// com o preço do anúncio e o frete: é com ela que o checkout mostra o total
  /// mudando na hora, **sem conta no app**. `null` quando não há preço (só
  /// proposta, antes do aceite) ou quando o servidor não manda.
  final Map<Modalidade, ResumoFinanceiro>? previaFechamento;
  final int geradorId;
  final String geradorNome;
  final String? cidade;
  final String? estado;
  final String? avatarUrl;
  final DateTime? expiraEm;
  final DateTime? criadoEm;

  /// Quem já reservou a oferta (comprou pelo preço anunciado ou teve a
  /// proposta aceita), ou nulo enquanto ela está livre.
  final int? compradorId;

  /// Quem leva a carga, quando a modalidade é a de transportadora e alguém
  /// aceitou o frete.
  final int? transportadoraId;

  /// Data e hora da coleta que o comprador escolheu (a compra fica "aguardando
  /// o vendedor" enquanto o vendedor não aceita).
  final DateTime? agendadaPara;

  /// Como o material sai, depois de escolhido.
  final Modalidade? tipoLogistica;
  final DateTime? finalizadaEm;
  final DateTime? canceladaEm;
  final String? motivoCancelamento;
  final DateTime? atualizadoEm;

  /// Dá para comprar ou propor: ainda não tem comprador e está no mapa. Como na
  /// web, propostas em aberto não fecham negócio; só um comprador definido.
  bool get disponivelParaCompra => compradorId == null && noMapa;

  bool get negociando => status == 'negociando';

  /// A conta prévia de uma modalidade, ou `null` se o servidor não a deu.
  ResumoFinanceiro? previaDe(Modalidade? m) =>
      m == null ? null : previaFechamento?[m];

  /// O modo de transporte do anúncio quando não há dúvida: todas as janelas
  /// no mesmo modo (o servidor diz em [modosTransporte]) e a união delas
  /// ([modalidades]) é exatamente a combinação dele.
  ///
  /// Serve à escolha feita depois do aceite, quando o app não sabe qual janela
  /// ficou reservada. Combinação antiga, janelas em modos diferentes ou
  /// servidor que não manda os modos dão `null`, e a tela fica como era.
  ModoDeTransporte? get modoUnico {
    if (modosTransporte.length != 1) return null;
    final modo = modosTransporte.single;
    return ModoDeTransporte.exato(modalidades) == modo ? modo : null;
  }

  /// Status que aparecem no mapa (como na web: disponível e negociando).
  bool get noMapa => status == 'disponivel' || status == 'negociando';

  MaterialCat get categoriaPrincipal =>
      materiais.isEmpty ? MaterialCat.outro : materiais.first.categoria;

  /// Nome do lote: a descrição do primeiro material, ou o nome da categoria.
  String get titulo {
    if (materiais.isEmpty) return 'Resíduo';
    final d = materiais.first.descricao;
    return d.isEmpty ? materiais.first.categoria.label : d;
  }

  /// Bairro ou último trecho do endereço, como a web usa para a região.
  String get regiao {
    final partes = enderecoOrigem.split(',');
    return (partes.length > 1 ? partes.last : partes.first).trim();
  }

  /// "Cambuí, Campinas" quando o servidor devolve a cidade do vendedor.
  String get lugar => [
    if (cidade != null && cidade!.isNotEmpty) cidade!,
    if (estado != null && estado!.isNotEmpty) estado!,
  ].join(', ');

  /// O peso do lote para a conta do valor por quilo: a soma dos pesos
  /// numéricos dos materiais quando **todos** têm peso; senão, o que estiver
  /// escrito na quantidade aproximada (e só se a leitura for segura).
  double? get pesoParaPrecoKg {
    if (materiais.isNotEmpty && materiais.every((m) => (m.pesoKg ?? 0) > 0)) {
      return materiais.fold<double>(0, (soma, m) => soma + m.pesoKg!);
    }
    return pesoParaPrecoPorKg(quantidade);
  }

  /// `≈ R$ 1,85/kg`, ou `null` quando não há como estimar.
  String? get textoPorKg {
    final preco = precoCentavos;
    if (preco == null) return null;
    final peso = pesoParaPrecoKg;
    if (peso == null || peso <= 0 || preco <= 0) return null;
    return textoPorKgComPeso(preco, peso);
  }

  /// Peso em kg para filtrar por faixa de quantidade (maior leitura possível).
  double? get pesoParaFiltroKg {
    if (materiais.isNotEmpty && materiais.every((m) => (m.pesoKg ?? 0) > 0)) {
      return materiais.fold<double>(0, (soma, m) => soma + m.pesoKg!);
    }
    return pesoDaQuantidade(quantidade);
  }

  /// Distância em km até um ponto (fórmula de Haversine), ou `null` sem ponto.
  double? distanciaKm(double? lat, double? lng) {
    if (lat == null || lng == null) return null;
    return kmEntre(lat, lng, latitude, longitude);
  }

  factory Oferta.fromJson(Map<String, dynamic> json) {
    final gerador = (json['gerador'] as Map?)?.cast<String, dynamic>();
    final precoFinal = json['precoFinal'] as int?;
    final precoSugerido = json['precoSugerido'] as int?;
    final entradas = _entradasDasFotos(json['materiais']);
    return Oferta(
      id: json['id'] as int,
      status: (json['status'] as String?) ?? 'disponivel',
      modeloPreco: ModeloPreco.doCodigo(json['modeloPreco'] as String?),
      precoCentavos: precoFinal ?? precoSugerido,
      freteCentavos: json['precoFrete'] as int?,
      enderecoOrigem: (json['enderecoOrigem'] as String?) ?? '',
      latitude: _numero(json['latOrigem']) ?? 0,
      longitude: _numero(json['lngOrigem']) ?? 0,
      quantidade: json['quantidadeEstimada'] as String?,
      observacoes: json['observacoes'] as String?,
      fotos: [
        for (final e in entradas)
          if (e.capa case final capa?) capa,
      ],
      totalDeFotos: json['totalDeFotos'] as int?,
      miniaturas: [for (final e in entradas) e.capa],
      caminhosDasFotos: [for (final e in entradas) e.caminho],
      materiais: [
        for (final m in (json['materiais'] as List?) ?? const [])
          OfertaMaterial.fromJson((m as Map).cast<String, dynamic>()),
      ],
      modalidades: [
        for (final m in (json['modalidadesEntrega'] as List?) ?? const [])
          ?Modalidade.doCodigo(m as String?),
      ],
      modosTransporte: _modos(json['modosTransporte']),
      previaFechamento: _previa(json['previaFechamento']),
      geradorId: (json['geradorId'] as int?) ?? (gerador?['id'] as int?) ?? 0,
      geradorNome: (gerador?['nomeCompleto'] as String?) ?? 'Vendedor',
      cidade: gerador?['cidade'] as String?,
      estado: gerador?['estado'] as String?,
      avatarUrl: gerador?['avatarUrl'] as String?,
      expiraEm: _data(json['expiraEm']),
      criadoEm: _data(json['criadoEm']),
      compradorId: json['compradorId'] as int?,
      transportadoraId: json['transportadoraId'] as int?,
      agendadaPara: _data(json['agendadaPara']),
      tipoLogistica: Modalidade.doCodigo(json['tipoLogistica'] as String?),
      finalizadaEm: _data(json['finalizadaEm']),
      canceladaEm: _data(json['canceladaEm']),
      motivoCancelamento: json['motivoCancelamento'] as String?,
      atualizadoEm: _data(json['atualizadoEm']),
    );
  }
}

/// Os modos de transporte que o servidor mandou, sem repetir e na ordem
/// terceiro, comprador, vendedor. Código desconhecido é ignorado.
List<ModoDeTransporte> _modos(Object? bruto) {
  if (bruto is! List) return const [];
  final achados = {
    for (final c in bruto) ?ModoDeTransporte.doCodigo(c is String ? c : null),
  };
  return [
    for (final m in ModoDeTransporte.values)
      if (achados.contains(m)) m,
  ];
}

/// A prévia por modalidade. Modalidade desconhecida ou conta ilegível fica de
/// fora (as outras seguem); nada legível dá `null`, como a ausência.
Map<Modalidade, ResumoFinanceiro>? _previa(Object? bruto) {
  if (bruto is! Map) return null;
  final previa = <Modalidade, ResumoFinanceiro>{};
  for (final MapEntry(:key, :value) in bruto.entries) {
    final m = Modalidade.doCodigo(key is String ? key : null);
    if (m == null || value is! Map) continue;
    try {
      previa[m] = ResumoFinanceiro.fromJson(value.cast<String, dynamic>());
    } on Object {
      // Valor que não chegou em centavos (o codec não conhecia o campo): a
      // conta fica de fora, e o checkout mostra só a frase de quem transporta.
    }
  }
  return previa.isEmpty ? null : previa;
}

/// Uma foto do anúncio como o servidor a descreveu: a capa leve que dá para
/// mostrar já (miniatura, foto embutida ou endereço `http(s)`) e o caminho da
/// foto inteira na API, quando veio.
typedef _EntradaDeFoto = ({String? capa, String? caminho});

final _imagemMostravel = RegExp(
  r'^(https?://|data:image/)',
  caseSensitive: false,
);

String? _seMostravel(Object? valor) =>
    valor is String && _imagemMostravel.hasMatch(valor) ? valor : null;

/// As fotos de um anúncio, na ordem: as de `materiais[].fotos`, como a web as
/// lê.
///
/// **Não** vêm de `coleta.fotos`: esse campo guarda a prova de recebimento que o
/// comprador anexa ao concluir a compra, não a foto do anúncio. Cada coluna é
/// JSON e volta como lista ou como texto com a lista. Cada item é:
///   - o texto da imagem (a miniatura, na lista; a foto inteira, nos
///     servidores de antes de 02/12/2026);
///   - `{miniatura, url}`, como a leitura do card manda desde 02/12/2026 — a
///     `url` é o caminho da foto inteira, relativo ao endereço da API;
///   - um objeto com `url`/`src` absolutos.
/// Só vale como capa endereço `http(s)` ou imagem embutida (`data:image/`); o
/// item sem capa nem caminho é ignorado, e o card mostra o ícone do material.
List<_EntradaDeFoto> _entradasDasFotos(Object? materiais) {
  final entradas = <_EntradaDeFoto>[];
  if (materiais is! List) return entradas;
  for (final material in materiais) {
    if (material is! Map) continue;
    var itens = material['fotos'];
    if (itens is String) {
      try {
        itens = jsonDecode(itens);
      } on FormatException {
        continue;
      }
    }
    if (itens is! List) continue;
    for (final item in itens) {
      switch (item) {
        case final String texto:
          if (_seMostravel(texto) case final capa?) {
            entradas.add((capa: capa, caminho: null));
          }
        case final Map objeto:
          final endereco = objeto['url'] ?? objeto['src'];
          final caminho = endereco is String && endereco.startsWith('/')
              ? endereco
              : null;
          final capa =
              _seMostravel(objeto['miniatura']) ?? _seMostravel(endereco);
          if (capa != null || caminho != null) {
            entradas.add((capa: capa, caminho: caminho));
          }
      }
    }
  }
  return entradas;
}

/// As capas que dá para mostrar já, na ordem e sem as posições vazias (ver
/// [_entradasDasFotos]).
List<String> fotosDosMateriais(Object? materiais) => [
  for (final e in _entradasDasFotos(materiais))
    if (e.capa case final capa?) capa,
];

double? _numero(Object? valor) {
  if (valor is num) return valor.toDouble();
  if (valor is String) return double.tryParse(valor);
  return null;
}

DateTime? _data(Object? valor) =>
    valor is String ? DateTime.tryParse(valor) : null;
