import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/fundo_do_mapa.dart';
import '../../../core/ui/glass.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/mapa_simulado.dart';
import '../../../core/ui/material_visual.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/pin.dart';
import '../../../core/ui/projecao_mercator.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/compra_sheets.dart';
import '../../empresa/presentation/ficha_da_empresa_sheet.dart';
import '../data/oferta.dart';
import '../data/ofertas_repository.dart';
import 'mapa_controller.dart';
import 'mapa_sheets.dart';
import 'oferta_sheet.dart';

/// A tela inicial: o mapa de ofertas (módulo 3). O mapa é o fundo, o conteúdo
/// sobe em folhas de vidro e a barra de abas flutua por cima.
///
/// O fundo é um mapa de verdade (o OpenStreetMap, como na web, ou o Google Maps
/// quando o build pede e tem a chave: [ProvedorDoMapa] e [ChaveDoMapa]) e os
/// pinos acompanham o arrasto e o zoom pela projeção de Mercator
/// ([ProjecaoMercator]). Só quando o build pede o mapa desenhado (e nos
/// testes), o fundo é o [MapaSimulado] e os pinos são colocados pela posição
/// relativa das ofertas. Nos dois casos a distância é a real (Haversine) até o
/// endereço do cadastro.
class MapaScreen extends StatefulWidget {
  const MapaScreen({
    super.key,
    required this.usuario,
    this.repositorio,
    this.construtorDoFundo,
  });

  final User usuario;

  /// Troca a fonte das ofertas (testes).
  final OfertasRepository? repositorio;

  /// Troca o fundo do mapa real (testes). Quando informado, a tela se comporta
  /// como se a chave existisse, com o fundo que ele desenhar.
  final ConstrutorDoFundoDoMapa? construtorDoFundo;

  @override
  State<MapaScreen> createState() => _MapaScreenState();
}

/// Para onde o mapa olha quando ainda não há oferta nem endereço: o Brasil.
const CameraDoMapa _cameraDoBrasil = CameraDoMapa(
  latitude: -14.235,
  longitude: -51.925,
  zoom: 4,
);

class _MapaScreenState extends State<MapaScreen> {
  MapaController? _c;
  Object? _selecionado;

  /// O fundo do mapa real, ou `null` para usar o mapa desenhado.
  ConstrutorDoFundoDoMapa? _fundo;

  /// Para onde a câmera deve estar, e de quais pontos isso foi calculado: só
  /// muda quando as ofertas (ou a posição da pessoa) mudam, para o mapa não
  /// voltar sozinho ao enquadramento depois de a pessoa mexer nele.
  CameraDoMapa? _alvo;
  String _assinaturaDoAlvo = '';

  /// Onde a câmera está agora, avisada pelo mapa a cada quadro. Só os pinos
  /// escutam: o resto da tela não se refaz a cada quadro do arrasto.
  final ValueNotifier<CameraDoMapa?> _camera = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _fundo = widget.construtorDoFundo ?? fundoDoMapaDoBuild();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final repositorio =
        widget.repositorio ?? OfertasRepository(AppScope.of(context).coletas);
    _c = MapaController(
      repositorio,
      latitude: widget.usuario.latitude,
      longitude: widget.usuario.longitude,
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _camera.dispose();
    _c?.dispose();
    super.dispose();
  }

  String get _saudacao {
    final hora = DateTime.now().hour;
    final parte = hora < 12
        ? 'Bom dia'
        : hora < 18
        ? 'Boa tarde'
        : 'Boa noite';
    final nome = widget.usuario.nomeCompleto.trim().split(RegExp(r'\s+')).first;
    return '$parte, $nome';
  }

  Future<void> _abrirOferta(Oferta o) async {
    setState(() => _selecionado = o.id);
    await mostrarOferta(
      context,
      oferta: o,
      usuario: widget.usuario,
      distanciaKm: _c!.distanciaDe(o),
      aoComprar: (o) => unawaited(_comprar(o)),
      aoPropor: (o) => unawaited(_propor(o)),
      aoVerEmpresa: (o) => unawaited(_abrirEmpresa(o)),
    );
    if (mounted) setState(() => _selecionado = null);
  }

  /// A ficha da empresa que anunciou [o] (tela 3.5), com as ofertas dela que
  /// estão no mapa. Se a pessoa toca numa oferta, o card dela abre.
  Future<void> _abrirEmpresa(Oferta o) async {
    final c = _c!;
    final ofertas = [
      for (final x in c.todas)
        if (x.geradorId == o.geradorId) x,
    ];
    final escolhida = await mostrarFichaDaEmpresa(
      context,
      ofertas: ofertas.isEmpty ? [o] : ofertas,
      distancia: c.distanciaDe,
    );
    if (mounted && escolhida != null) await _abrirOferta(escolhida);
  }

  /// Compra pelo preço anunciado; depois, recarrega as ofertas, porque a
  /// compra muda o estado da oferta no servidor.
  Future<void> _comprar(Oferta o) async {
    final mudou = await mostrarCompra(context, oferta: o);
    if (mudou && mounted) await _c!.carregar();
  }

  Future<void> _propor(Oferta o) async {
    final enviou = await mostrarProposta(
      context,
      oferta: o,
      usuario: widget.usuario,
    );
    if (enviou && mounted) await _c!.carregar();
  }

  Future<void> _abrirGrupo(GrupoNoMapa g) async {
    setState(() => _selecionado = g);
    final escolhida = await mostrarGrupo(
      context,
      ofertas: g.ofertas,
      distancia: _c!.distanciaDe,
    );
    if (!mounted) return;
    setState(() => _selecionado = null);
    if (escolhida != null) await _abrirOferta(escolhida);
  }

  Future<void> _filtrar() async {
    final novos = await mostrarFiltros(context, _c!);
    if (novos != null) _c!.aplicar(novos);
  }

  Future<void> _buscar() async {
    final acao = await mostrarBusca(context, _c!);
    if (!mounted || acao == null) return;
    switch (acao) {
      case FiltrarPorMaterial(:final categoria):
        _c!.aplicar(FiltrosDoMapa(materiais: {categoria}));
      case AbrirOferta(:final oferta):
        await _abrirOferta(oferta);
      case AbrirEmpresa(:final ofertas):
        await _abrirEmpresa(ofertas.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final topo = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: p.bg,
      child: ListenableBuilder(
        listenable: _c!,
        builder: (context, _) {
          final c = _c!;
          final grupos = c.grupos;
          return LayoutBuilder(
            builder: (context, caixa) {
              final tamanho = Size(caixa.maxWidth, caixa.maxHeight);
              final fundo = _fundo;
              final alvo = fundo == null
                  ? null
                  : _alvoDaCamera(tamanho, topo, grupos);
              return Stack(
                children: [
                  Positioned.fill(
                    child: fundo == null
                        ? const MapaSimulado()
                        : fundo(context, alvo!, (cam) => _camera.value = cam),
                  ),
                  if (c.estado == EstadoDoMapa.pronto)
                    if (fundo == null)
                      ..._pinos(grupos, _projetar(tamanho, topo, grupos))
                    else
                      // O mapa real se mexe sem a tela se refazer: só esta
                      // camada escuta a câmera e reposiciona os pinos.
                      Positioned.fill(
                        child: ValueListenableBuilder<CameraDoMapa?>(
                          valueListenable: _camera,
                          builder: (context, camera, _) {
                            final projecao = ProjecaoMercator(
                              camera ?? alvo!,
                              tamanho,
                            );
                            return Stack(
                              children: _pinos(grupos, (
                                dos: {
                                  for (final g in grupos)
                                    g: projecao.paraTela(
                                      g.latitude,
                                      g.longitude,
                                    ),
                                },
                                eu: c.latitude != null && c.longitude != null
                                    ? projecao.paraTela(
                                        c.latitude!,
                                        c.longitude!,
                                      )
                                    : null,
                              )),
                            );
                          },
                        ),
                      ),
                  Positioned(
                    left: 16,
                    right: 78,
                    top: topo + 8,
                    child: _Contexto(
                      saudacao: _saudacao,
                      usuario: widget.usuario,
                      detalhe: switch (c.estado) {
                        EstadoDoMapa.carregando => 'Carregando as ofertas…',
                        EstadoDoMapa.erro => 'Sem conexão com as ofertas',
                        EstadoDoMapa.pronto =>
                          c.todas.length == 1
                              ? '1 oferta no mapa'
                              : '${c.todas.length} ofertas no mapa',
                      },
                    ),
                  ),
                  Positioned(
                    right: 16,
                    top: topo + 8,
                    child: _Controles(
                      ativos: c.filtros.ativos,
                      aoFiltrar: () => unawaited(_filtrar()),
                    ),
                  ),
                  // Com o card de uma oferta (ou a bolha) aberto, a folha da
                  // lista sai de cena: o card ocupa o lugar dela, e o mapa
                  // com o pino selecionado continua visível no alto.
                  // `Positioned.fill`: sem ele, a folha escondida (tamanho zero)
                  // seria o único filho solto da pilha e encolheria o mapa
                  // inteiro a zero.
                  Positioned.fill(
                    child: Visibility(
                      visible: _selecionado == null,
                      maintainState: true,
                      child: DraggableScrollableSheet(
                        initialChildSize: 0.36,
                        minChildSize: 0.16,
                        maxChildSize: 0.9,
                        snap: true,
                        snapSizes: const [0.16, 0.36, 0.9],
                        builder: (context, rolagem) => JSheetSurface(
                          fillHeight: true,
                          child: _ConteudoDaFolha(
                            controller: c,
                            rolagem: rolagem,
                            aoBuscar: () => unawaited(_buscar()),
                            aoAbrir: (o) => unawaited(_abrirOferta(o)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Os pinos (e a bolinha da pessoa) nas posições da tela já calculadas.
  List<Widget> _pinos(
    List<GrupoNoMapa> grupos,
    ({Map<GrupoNoMapa, Offset> dos, Offset? eu}) posicoes,
  ) => [
    if (posicoes.eu != null)
      Positioned(
        left: posicoes.eu!.dx - 10,
        top: posicoes.eu!.dy - 10,
        child: const _MeuPonto(),
      ),
    for (final g in grupos)
      Positioned(
        left: posicoes.dos[g]!.dx - (_selecionado == g ? 24 : 19),
        top: posicoes.dos[g]!.dy - (_selecionado == g ? 24 : 19),
        child: JPin(
          count: g.unica ? null : g.ofertas.length,
          icon: g.unica ? g.primeira.categoriaPrincipal.icone : null,
          selected:
              _selecionado == g || (g.unica && _selecionado == g.primeira.id),
          semanticLabel: g.unica
              ? g.primeira.titulo
              : '${g.ofertas.length} ofertas neste ponto',
          onTap: () =>
              unawaited(g.unica ? _abrirOferta(g.primeira) : _abrirGrupo(g)),
        ),
      ),
  ];

  /// A faixa livre acima da folha de ofertas: é onde os pinos têm de caber.
  Rect _faixaLivre(Size tela, double topo) => Rect.fromLTRB(
    52,
    topo + 130,
    tela.width - 52,
    math.max(topo + 200, tela.height * 0.46),
  );

  /// Para onde o mapa real deve olhar: o enquadramento das ofertas e da pessoa
  /// dentro da faixa livre. Só é recalculado quando esses pontos mudam; assim,
  /// a pessoa que arrastou o mapa não o vê voltar sozinho a cada atualização
  /// de 20 s das ofertas.
  CameraDoMapa _alvoDaCamera(Size tela, double topo, List<GrupoNoMapa> grupos) {
    final c = _c!;
    final pontos = <(double, double)>[
      for (final g in grupos) (g.latitude, g.longitude),
      if (c.latitude != null && c.longitude != null)
        (c.latitude!, c.longitude!),
    ];
    final assinatura = [
      for (final (la, lo) in pontos)
        '${la.toStringAsFixed(5)},${lo.toStringAsFixed(5)}',
    ].join(';');
    if (_alvo == null || assinatura != _assinaturaDoAlvo) {
      _assinaturaDoAlvo = assinatura;
      _alvo = pontos.isEmpty
          ? _cameraDoBrasil
          : ProjecaoMercator.enquadrar(
              pontos: pontos,
              tamanho: tela,
              area: _faixaLivre(tela, topo),
            );
    }
    return _alvo!;
  }

  /// Onde cada pino fica na tela: as ofertas (e a pessoa) ocupam a faixa livre
  /// acima da folha, na proporção das coordenadas.
  ({Map<GrupoNoMapa, Offset> dos, Offset? eu}) _projetar(
    Size tela,
    double topo,
    List<GrupoNoMapa> grupos,
  ) {
    final c = _c!;
    final pontos = <(double, double)>[
      for (final g in grupos) (g.latitude, g.longitude),
      if (c.latitude != null && c.longitude != null)
        (c.latitude!, c.longitude!),
    ];
    final area = _faixaLivre(tela, topo);
    if (pontos.isEmpty) return (dos: const {}, eu: null);
    var minLat = pontos.first.$1, maxLat = pontos.first.$1;
    var minLng = pontos.first.$2, maxLng = pontos.first.$2;
    for (final (la, lo) in pontos) {
      minLat = math.min(minLat, la);
      maxLat = math.max(maxLat, la);
      minLng = math.min(minLng, lo);
      maxLng = math.max(maxLng, lo);
    }
    Offset ponto(double lat, double lng) {
      final fx = maxLng - minLng < 1e-6
          ? 0.5
          : (lng - minLng) / (maxLng - minLng);
      final fy = maxLat - minLat < 1e-6
          ? 0.5
          : 1 - (lat - minLat) / (maxLat - minLat);
      return Offset(area.left + fx * area.width, area.top + fy * area.height);
    }

    return (
      dos: {for (final g in grupos) g: ponto(g.latitude, g.longitude)},
      eu: c.latitude != null && c.longitude != null
          ? ponto(c.latitude!, c.longitude!)
          : null,
    );
  }
}

/// A posição da pessoa: bolinha azul com halo, como no Apple Mapas.
class _MeuPonto extends StatelessWidget {
  const _MeuPonto();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      color: const Color(0xFF0A6CFF),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: const [
        BoxShadow(color: Color(0x2E0A6CFF), spreadRadius: 14),
        BoxShadow(
          color: Color(0x4D000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
    ),
  );
}

class _Contexto extends StatelessWidget {
  const _Contexto({
    required this.saudacao,
    required this.detalhe,
    required this.usuario,
  });

  final String saudacao;
  final String detalhe;
  final User usuario;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return GlassPanel(
      radius: BorderRadius.circular(20),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          JAvatar(iniciais(usuario.nomeCompleto), size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  saudacao,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium.copyWith(
                    color: p.fg,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
                Text(
                  detalhe,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Controles extends StatelessWidget {
  const _Controles({required this.ativos, required this.aoFiltrar});

  final int ativos;
  final VoidCallback aoFiltrar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final rotulo = ativos == 0 ? 'Filtros' : 'Filtros, $ativos ligados';
    return GlassPanel(
      radius: BorderRadius.circular(25),
      child: Tooltip(
        message: rotulo,
        child: JPressable(
          onTap: aoFiltrar,
          semanticLabel: rotulo,
          child: SizedBox(
            width: 50,
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.tune_rounded, size: 23, color: p.fg),
                if (ativos > 0)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 17),
                      height: 17,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '$ativos',
                        style: AppTypography.pill.copyWith(
                          color: p.tintInk,
                          fontSize: 11,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConteudoDaFolha extends StatelessWidget {
  const _ConteudoDaFolha({
    required this.controller,
    required this.rolagem,
    required this.aoBuscar,
    required this.aoAbrir,
  });

  final MapaController controller;
  final ScrollController rolagem;
  final VoidCallback aoBuscar;
  final ValueChanged<Oferta> aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final visiveis = c.visiveis;
    final temPonto = c.latitude != null && c.longitude != null;

    // As categorias mais comuns viram cápsulas de atalho.
    final contagem = <MaterialCat, int>{};
    for (final o in c.todas) {
      for (final m in o.materiais) {
        contagem.update(m.categoria, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final atalhos =
        (contagem.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .take(4)
            .map((e) => e.key)
            .toList();

    return ListView(
      controller: rolagem,
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 12,
      ),
      children: [
        JPressable(
          onTap: aoBuscar,
          semanticLabel: 'Buscar material ou empresa',
          // Altura mínima, não fixa: com a letra do aparelho maior, o campo
          // cresce em vez de cortar o texto.
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: p.fill,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 20, color: p.fg2),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Buscar material ou empresa',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLarge.copyWith(color: p.fg2),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              JChip('Todos', selected: c.filtros.vazio, onTap: c.limparFiltros),
              for (final cat in atalhos) ...[
                const SizedBox(width: 8),
                JChip(
                  cat.label,
                  selected:
                      c.filtros.materiais.length == 1 &&
                      c.filtros.materiais.contains(cat),
                  onTap: () => c.aplicar(
                    c.filtros.materiais.contains(cat) &&
                            c.filtros.materiais.length == 1
                        ? c.filtros.copyWith(materiais: const {})
                        : c.filtros.copyWith(materiais: {cat}),
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  temPonto ? 'Perto de você' : 'Ofertas no mapa',
                  style: AppTypography.titleLarge.copyWith(color: p.fg),
                ),
              ),
              if (c.estado == EstadoDoMapa.pronto)
                Text(
                  visiveis.length == 1
                      ? '1 oferta'
                      : '${visiveis.length} ofertas',
                  style: AppTypography.footnote.copyWith(color: p.fg2),
                ),
            ],
          ),
        ),
        ..._corpo(context, c, visiveis),
      ],
    );
  }

  List<Widget> _corpo(
    BuildContext context,
    MapaController c,
    List<Oferta> visiveis,
  ) {
    switch (c.estado) {
      case EstadoDoMapa.carregando:
        return const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: JLoading(label: 'Carregando as ofertas…'),
          ),
        ];
      case EstadoDoMapa.erro:
        return [
          JBanner(
            tone: JTone.bad,
            title: 'Não deu para carregar as ofertas',
            text: c.erro ?? 'Tente novamente.',
            action: 'Tentar de novo',
            onAction: () => unawaited(c.carregar()),
          ),
        ];
      case EstadoDoMapa.pronto:
        if (visiveis.isEmpty) {
          final filtrando = !c.filtros.vazio;
          return [
            JEmpty(
              icon: Icons.search_off_rounded,
              title: filtrando
                  ? 'Nenhuma oferta com esses filtros'
                  : 'Nenhuma oferta no mapa agora',
              text: filtrando
                  ? 'Tire um filtro para ver mais resultados.'
                  : 'Quando alguém anunciar um resíduo, ele aparece aqui.',
              action: filtrando ? 'Limpar filtros' : null,
              onAction: c.limparFiltros,
            ),
          ];
        }
        return [
          JCells(
            dividerInset: 70,
            children: [
              for (final o in visiveis)
                OfertaRow(
                  oferta: o,
                  distanciaKm: c.distanciaDe(o),
                  onTap: () => aoAbrir(o),
                ),
            ],
          ),
        ];
    }
  }
}
