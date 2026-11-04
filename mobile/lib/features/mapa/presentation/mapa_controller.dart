import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/ui/material_visual.dart';
import '../data/oferta.dart';
import '../data/ofertas_repository.dart';

/// Os filtros do mapa, como na web (região, materiais, faixa de quantidade) e
/// a modalidade, que é nova no app.
@immutable
class FiltrosDoMapa {
  const FiltrosDoMapa({
    this.regiao,
    this.materiais = const {},
    this.modalidades = const {},
    this.quantidadeMinKg,
    this.quantidadeMaxKg,
  });

  final String? regiao;
  final Set<MaterialCat> materiais;
  final Set<Modalidade> modalidades;
  final double? quantidadeMinKg;
  final double? quantidadeMaxKg;

  /// Quantos grupos de filtro estão ligados (o número do selo do botão).
  int get ativos =>
      (regiao != null ? 1 : 0) +
      (materiais.isNotEmpty ? 1 : 0) +
      (modalidades.isNotEmpty ? 1 : 0) +
      (quantidadeMinKg != null || quantidadeMaxKg != null ? 1 : 0);

  bool get vazio => ativos == 0;

  FiltrosDoMapa copyWith({
    String? regiao,
    bool limparRegiao = false,
    Set<MaterialCat>? materiais,
    Set<Modalidade>? modalidades,
    double? quantidadeMinKg,
    double? quantidadeMaxKg,
    bool limparQuantidade = false,
  }) => FiltrosDoMapa(
    regiao: limparRegiao ? null : (regiao ?? this.regiao),
    materiais: materiais ?? this.materiais,
    modalidades: modalidades ?? this.modalidades,
    quantidadeMinKg: limparQuantidade
        ? null
        : (quantidadeMinKg ?? this.quantidadeMinKg),
    quantidadeMaxKg: limparQuantidade
        ? null
        : (quantidadeMaxKg ?? this.quantidadeMaxKg),
  );

  /// `true` quando a oferta passa em todos os filtros ligados.
  bool aceita(Oferta o) {
    if (regiao != null &&
        !o.enderecoOrigem.toLowerCase().contains(regiao!.toLowerCase())) {
      return false;
    }
    if (materiais.isNotEmpty &&
        !o.materiais.any((m) => materiais.contains(m.categoria))) {
      return false;
    }
    if (modalidades.isNotEmpty &&
        !o.modalidades.any((m) => modalidades.contains(m))) {
      return false;
    }
    if (quantidadeMinKg != null || quantidadeMaxKg != null) {
      final kg = o.pesoParaFiltroKg;
      // Sem peso legível, a oferta não some: filtrar por peso que ninguém
      // sabe esconderia anúncio válido.
      if (kg != null) {
        if (quantidadeMinKg != null && kg < quantidadeMinKg!) return false;
        if (quantidadeMaxKg != null && kg > quantidadeMaxKg!) return false;
      }
    }
    return true;
  }
}

/// Um pino do mapa: uma ou mais ofertas no mesmo lugar (a "bolha").
class GrupoNoMapa {
  const GrupoNoMapa(this.ofertas);

  final List<Oferta> ofertas;

  Oferta get primeira => ofertas.first;
  bool get unica => ofertas.length == 1;
  double get latitude => primeira.latitude;
  double get longitude => primeira.longitude;
}

enum EstadoDoMapa { carregando, pronto, erro }

/// Estado da tela de mapa: as ofertas, os filtros, a busca e o ponto de
/// referência da pessoa (o endereço do cadastro, até o GPS entrar).
class MapaController extends ChangeNotifier {
  MapaController(this._repositorio, {this.latitude, this.longitude});

  final OfertasRepository _repositorio;

  /// Ponto de referência para a distância, em graus.
  final double? latitude;
  final double? longitude;

  EstadoDoMapa _estado = EstadoDoMapa.carregando;
  String? _erro;
  List<Oferta> _todas = const [];
  FiltrosDoMapa _filtros = const FiltrosDoMapa();
  String _busca = '';
  bool _descartado = false;

  EstadoDoMapa get estado => _estado;
  String? get erro => _erro;
  List<Oferta> get todas => _todas;
  FiltrosDoMapa get filtros => _filtros;
  String get busca => _busca;

  /// As ofertas que passam nos filtros, da mais próxima para a mais longe
  /// (sem ponto de referência, da mais nova para a mais antiga).
  List<Oferta> get visiveis {
    final lista = _todas.where(_filtros.aceita).toList();
    if (latitude != null && longitude != null) {
      lista.sort(
        (a, b) => (a.distanciaKm(latitude, longitude) ?? double.infinity)
            .compareTo(b.distanciaKm(latitude, longitude) ?? double.infinity),
      );
    }
    return lista;
  }

  /// Regiões que existem nas ofertas, para o seletor do filtro.
  List<String> get regioes {
    final todas = _todas.map((o) => o.regiao).where((r) => r.isNotEmpty);
    return todas.toSet().toList()..sort();
  }

  /// Quantas ofertas sobrariam com [filtros] (o texto "Ver 9 ofertas").
  int quantasCom(FiltrosDoMapa filtros) => _todas.where(filtros.aceita).length;

  /// Agrupa as ofertas visíveis que estão praticamente no mesmo lugar (mesma
  /// célula de ~100 m) num pino só.
  List<GrupoNoMapa> get grupos {
    final porCelula = <String, List<Oferta>>{};
    for (final o in visiveis) {
      final chave =
          '${(o.latitude * 1000).round()}:${(o.longitude * 1000).round()}';
      porCelula.putIfAbsent(chave, () => []).add(o);
    }
    return [for (final g in porCelula.values) GrupoNoMapa(g)];
  }

  double? distanciaDe(Oferta o) => o.distanciaKm(latitude, longitude);

  Future<void> carregar() async {
    _estado = EstadoDoMapa.carregando;
    _erro = null;
    notifyListeners();
    try {
      final ofertas = await _repositorio.listar();
      if (_descartado) return;
      _todas = ofertas;
      _estado = EstadoDoMapa.pronto;
    } on ApiException catch (e) {
      if (_descartado) return;
      _erro = e.message;
      _estado = EstadoDoMapa.erro;
    } on Object {
      if (_descartado) return;
      _erro = 'Não foi possível carregar as ofertas. Tente novamente.';
      _estado = EstadoDoMapa.erro;
    }
    notifyListeners();
  }

  void aplicar(FiltrosDoMapa filtros) {
    _filtros = filtros;
    notifyListeners();
  }

  void limparFiltros() => aplicar(const FiltrosDoMapa());

  void buscar(String texto) {
    _busca = texto;
    notifyListeners();
  }

  /// Resultado da busca por texto: materiais, empresas e ofertas.
  ResultadoDaBusca resultadoDaBusca(String texto) {
    final t = _semAcento(texto.trim().toLowerCase());
    if (t.isEmpty) {
      return const ResultadoDaBusca(materiais: [], empresas: [], ofertas: []);
    }
    bool bate(String s) => _semAcento(s.toLowerCase()).contains(t);

    final materiais = <MaterialCat, int>{};
    final empresas = <int, List<Oferta>>{};
    final ofertas = <Oferta>[];
    for (final o in _todas) {
      for (final m in o.materiais) {
        if (bate(m.categoria.label) || bate(m.descricao)) {
          materiais.update(m.categoria, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      if (bate(o.geradorNome)) {
        empresas.putIfAbsent(o.geradorId, () => []).add(o);
      }
      if (bate(o.titulo) ||
          o.materiais.any((m) => bate(m.categoria.label)) ||
          bate(o.geradorNome)) {
        ofertas.add(o);
      }
    }
    return ResultadoDaBusca(
      materiais: [for (final e in materiais.entries) (e.key, e.value)],
      empresas: [for (final e in empresas.values) e],
      ofertas: ofertas,
    );
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}

class ResultadoDaBusca {
  const ResultadoDaBusca({
    required this.materiais,
    required this.empresas,
    required this.ofertas,
  });

  /// Categoria e quantas ofertas têm.
  final List<(MaterialCat, int)> materiais;

  /// Uma lista de ofertas por empresa.
  final List<List<Oferta>> empresas;
  final List<Oferta> ofertas;

  bool get vazio => materiais.isEmpty && empresas.isEmpty && ofertas.isEmpty;
}

String _semAcento(String texto) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final r in texto.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i >= 0 ? para[i] : c);
  }
  return b.toString();
}
