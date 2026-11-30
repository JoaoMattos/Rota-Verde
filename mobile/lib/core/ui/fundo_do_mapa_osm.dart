import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../device/abridor_de_links.dart';
import '../theme/app_typography.dart';
import '../theme/j_palette.dart';
import 'projecao_mercator.dart';

/// De onde vêm os blocos do mapa: o mesmo OpenStreetMap que a web usa.
const String enderecoDosBlocosOsm =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// A página que explica de quem são os dados do mapa (a licença ODbL).
final Uri enderecoDosDireitosDoOsm = Uri.parse(
  'https://www.openstreetmap.org/copyright',
);

/// O pacote que a política de uso do OpenStreetMap manda identificar em cada
/// pedido de bloco (o mesmo `applicationId` do Android).
const String pacoteDoAplicativo = 'br.com.rotaverde.rota_verde';

/// Cor de fundo enquanto os blocos chegam: a terra do mapa desenhado.
const Color _fundoClaro = Color(0xFFF0EDE6);
const Color _fundoEscuro = Color(0xFF26262A);

/// O OpenStreetMap como fundo do mapa de ofertas, no lugar do Google Maps.
///
/// Mesmo contrato do [FundoDoMapaGoogle] ([ConstrutorDoFundoDoMapa]): [alvo] é
/// para onde a câmera deve estar (muda quando as ofertas mudam, e o fundo
/// desliza até lá); [aoMover] recebe a câmera a cada quadro do arrasto, do zoom
/// e do deslize, para os pinos (que são *widgets* do aplicativo, posicionados
/// pela [ProjecaoMercator]) acompanharem. O OpenStreetMap usa a mesma conta de
/// Mercator e o mesmo zoom do Google (zoom 0 = 256 pontos), então a projeção
/// dos pinos vale sem mudança.
///
/// Sem giro (os pinos só sabem a conta sem rotação), com os gestos de arrastar,
/// pinça e toque duplo. No tema escuro, os blocos são invertidos, como o painel
/// de administração da web faz.
///
/// A obrigação de crédito da licença fica à vista, no alto à esquerda (a parte
/// de baixo é da folha de ofertas): toca e abre a página dos direitos.
class FundoDoMapaOsm extends StatefulWidget {
  const FundoDoMapaOsm({
    super.key,
    required this.alvo,
    this.aoMover,
    @visibleForTesting this.provedorDeBlocos,
    this.abridorDeLinks = const AbridorDeLinksDoAparelho(),
  });

  final CameraDoMapa alvo;
  final ValueChanged<CameraDoMapa>? aoMover;

  /// Troca de onde vêm os blocos (testes: um provedor que não usa a rede).
  final TileProvider? provedorDeBlocos;

  /// Abre a página dos direitos.
  final AbridorDeLinks abridorDeLinks;

  @override
  State<FundoDoMapaOsm> createState() => _FundoDoMapaOsmState();
}

class _FundoDoMapaOsmState extends State<FundoDoMapaOsm>
    with SingleTickerProviderStateMixin {
  final MapController _controller = MapController();
  late final AnimationController _deslize = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final Animation<double> _curva = CurvedAnimation(
    parent: _deslize,
    curve: Curves.easeInOutCubic,
  );

  /// Quem busca os blocos. Um só por mapa: um provedor novo a cada desenho
  /// refaria a camada de blocos e o mapa piscaria. A camada o fecha quando o
  /// mapa sai da tela.
  late final TileProvider _blocos =
      widget.provedorDeBlocos ?? NetworkTileProvider();

  /// Para onde o mapa abriu (a câmera de quando o widget nasceu). Atribuído em
  /// [initState]: um `late` com valor inicial só leria `widget.alvo` no primeiro
  /// uso, que pode ser depois de o alvo já ter mudado.
  late final CameraDoMapa _inicial;

  /// Onde a câmera está agora, como o mapa avisou.
  late CameraDoMapa _atual;

  CameraDoMapa? _de;
  CameraDoMapa? _para;
  bool _pronto = false;

  @override
  void initState() {
    super.initState();
    _inicial = widget.alvo;
    _atual = widget.alvo;
    _deslize.addListener(_passoDoDeslize);
  }

  @override
  void didUpdateWidget(FundoDoMapaOsm antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.alvo != widget.alvo) _deslizarPara(widget.alvo);
  }

  @override
  void dispose() {
    _deslize.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _aoFicarPronto() {
    _pronto = true;
    // O alvo pode ter mudado entre o primeiro quadro e o mapa ficar pronto
    // (as ofertas chegaram): vai direto, sem deslize.
    if (widget.alvo != _inicial) {
      _controller.move(
        LatLng(widget.alvo.latitude, widget.alvo.longitude),
        widget.alvo.zoom,
      );
    }
  }

  void _deslizarPara(CameraDoMapa destino) {
    if (!_pronto) return;
    _de = _atual;
    _para = destino;
    unawaited(_deslize.forward(from: 0));
  }

  void _passoDoDeslize() {
    final de = _de, para = _para;
    if (de == null || para == null) return;
    final t = _curva.value;
    double entre(double a, double b) => a + (b - a) * t;
    _controller.move(
      LatLng(
        entre(de.latitude, para.latitude),
        entre(de.longitude, para.longitude),
      ),
      entre(de.zoom, para.zoom),
    );
  }

  void _aoMudarDePosicao(MapCamera camera, bool porGesto) {
    // Se a pessoa pôs o dedo no mapa, ela manda: o deslize para.
    if (porGesto && _deslize.isAnimating) _deslize.stop();
    _atual = CameraDoMapa(
      latitude: camera.center.latitude,
      longitude: camera.center.longitude,
      zoom: camera.zoom,
    );
    _avisar(_atual);
  }

  /// Avisa quem escuta a câmera. Se o mapa mexeu durante o desenho de um
  /// quadro (ajuste de tamanho, por exemplo), avisar na hora derrubaria a tela
  /// ("setState durante o build"): então o aviso espera o quadro acabar.
  void _avisar(CameraDoMapa camera) {
    final aoMover = widget.aoMover;
    if (aoMover == null) return;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (mounted) aoMover(camera);
      });
    } else {
      aoMover(camera);
    }
  }

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: LatLng(_inicial.latitude, _inicial.longitude),
            initialZoom: _inicial.zoom,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: escuro ? _fundoEscuro : _fundoClaro,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: _aoFicarPronto,
            onPositionChanged: _aoMudarDePosicao,
          ),
          children: [
            TileLayer(
              urlTemplate: enderecoDosBlocosOsm,
              userAgentPackageName: pacoteDoAplicativo,
              maxNativeZoom: 19,
              tileProvider: _blocos,
              // Por bloco, e não em volta da camada: trocar o tema com o mapa
              // aberto não refaz a camada (o que fecharia o provedor de blocos).
              tileBuilder: escuro ? darkModeTileBuilder : null,
            ),
          ],
        ),
        Positioned(
          left: 16,
          top: MediaQuery.paddingOf(context).top + 68,
          child: _Credito(abridor: widget.abridorDeLinks),
        ),
      ],
    );
  }
}

/// "© colaboradores do OpenStreetMap": o crédito que a licença exige.
class _Credito extends StatelessWidget {
  const _Credito({required this.abridor});

  final AbridorDeLinks abridor;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Semantics(
      button: true,
      label: 'Dados do mapa: colaboradores do OpenStreetMap. Abrir a licença.',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(abridor.abrir(enderecoDosDireitosDoOsm)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.bg.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              '© colaboradores do OpenStreetMap',
              style: AppTypography.labelSmall.copyWith(color: p.fg2),
            ),
          ),
        ),
      ),
    );
  }
}
