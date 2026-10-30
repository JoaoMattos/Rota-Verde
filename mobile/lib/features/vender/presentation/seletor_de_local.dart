import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/fundo_do_mapa.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/projecao_mercator.dart';
import '../../../core/ui/tiles.dart';

/// O ponto que a pessoa confirmou no mapa.
typedef LocalConfirmado = ({double latitude, double longitude});

/// O zoom em que o seletor abre: o suficiente para ver a rua e o quarteirão.
const double zoomDoSeletorDeLocal = 17;

/// A tela para ajustar onde o material está (a mesma ideia do pino arrastável
/// da web).
///
/// Nenhum serviço de CEP acerta o número do imóvel; o que dá é abrir o mapa no
/// melhor palpite e deixar a pessoa, que conhece o lugar, corrigir. O pino fica
/// parado no meio da tela e quem se mexe é o mapa: o ponto confirmado é o
/// centro dele. Devolve o ponto, ou `null` se a pessoa só fechou.
///
/// Só abre quando o build tem mapa de verdade ([fundoDoMapaDoBuild]); sem ele, o
/// cadastro nem mostra a opção.
Future<LocalConfirmado?> mostrarSeletorDeLocal(
  BuildContext context, {
  required double latitude,
  required double longitude,
  required ConstrutorDoFundoDoMapa fundo,
}) {
  return Navigator.of(context).push<LocalConfirmado>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _SeletorDeLocal(
        latitude: latitude,
        longitude: longitude,
        fundo: fundo,
      ),
    ),
  );
}

class _SeletorDeLocal extends StatefulWidget {
  const _SeletorDeLocal({
    required this.latitude,
    required this.longitude,
    required this.fundo,
  });

  final double latitude;
  final double longitude;
  final ConstrutorDoFundoDoMapa fundo;

  @override
  State<_SeletorDeLocal> createState() => _SeletorDeLocalState();
}

class _SeletorDeLocalState extends State<_SeletorDeLocal> {
  late final CameraDoMapa _inicial = CameraDoMapa(
    latitude: widget.latitude,
    longitude: widget.longitude,
    zoom: zoomDoSeletorDeLocal,
  );

  /// O centro do mapa agora. Só o texto das coordenadas escuta: o mapa não se
  /// refaz a cada quadro do arrasto.
  late final ValueNotifier<CameraDoMapa> _centro = ValueNotifier(_inicial);

  @override
  void dispose() {
    _centro.dispose();
    super.dispose();
  }

  void _confirmar() {
    final c = _centro.value;
    Navigator.of(
      context,
    ).pop<LocalConfirmado>((latitude: c.latitude, longitude: c.longitude));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final topo = MediaQuery.paddingOf(context).top;
    return Material(
      color: p.bg,
      child: Stack(
        children: [
          Positioned.fill(
            child: widget.fundo(context, _inicial, (c) => _centro.value = c),
          ),
          // O pino: a ponta fica no centro exato da tela, que é o ponto do mapa.
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -24),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 48,
                  color: p.tint,
                  semanticLabel: 'Pino do local',
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: topo + 8,
            child: JCircleButton(
              icon: Icons.close_rounded,
              tooltip: 'Fechar',
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: JSheetSurface(
                grabber: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 14),
                    Text(
                      'Onde está o material?',
                      style: AppTypography.displayMedium.copyWith(color: p.fg),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Mova o mapa até o ponto exato. O pino marca o local '
                      'que os compradores e a transportadora vão ver.',
                      style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                    ),
                    const SizedBox(height: 14),
                    JButton('Confirmar este local', onPressed: _confirmar),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
