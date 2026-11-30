import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/config/env.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/glass.dart';
import '../../../../core/ui/lists.dart';
import '../../../../core/ui/mapa_simulado.dart';
import '../../../../core/ui/nav.dart';
import '../../../../core/ui/pin.dart';
import '../../../../core/ui/tiles.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_widgets.dart';
import 'login_screen.dart';
import 'planos_screen.dart';
import 'register_screen.dart';

/// Primeira tela do aplicativo (1.1): o mapa de fundo, a marca com o selo do
/// ambiente e a folha de vidro que explica o produto em três passos e leva a
/// Entrar, Criar conta ou Ver planos.
class BoasVindasScreen extends StatelessWidget {
  const BoasVindasScreen({super.key, required this.controller});

  final AuthController controller;

  void _ir(BuildContext context, Widget tela) => unawaited(
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => tela)),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final topo = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: MapaSimulado()),
          const Positioned(left: 90, top: 170, child: JPin(count: 3)),
          const Positioned(right: 70, top: 150, child: JPin(count: 5)),
          const Positioned(left: 230, top: 236, child: JPin(count: 2)),
          Positioned(
            left: 16,
            right: 16,
            top: topo + 8,
            child: GlassPanel(
              radius: BorderRadius.circular(20),
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              child: Row(
                children: [
                  JTile(
                    icon: Icons.eco_rounded,
                    size: 34,
                    radius: 10,
                    background: p.tint,
                    foreground: p.tintInk,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rota Verde',
                          style: AppTypography.bodyMedium.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          'Marketplace de resíduos',
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  if (!AppConfig.isPrd)
                    JPill(AppConfig.environmentTag, tone: JTone.warn),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: JSheetSurface(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                MediaQuery.paddingOf(context).bottom + 12,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (controller.state.sessaoExpirada) ...[
                      const AvisoDeSessaoExpirada(),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      'Resíduo vira negócio',
                      style: AppTypography.displayMedium.copyWith(
                        color: p.fg,
                        fontSize: 30,
                        height: 35 / 30,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Quem gera, quem compra e quem transporta no mesmo '
                      'lugar, com a documentação da operação junto do pedido.',
                      style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                    ),
                    const SizedBox(height: 14),
                    const JCells(
                      dividerInset: 70,
                      children: [
                        JRow(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          leading: JTile(
                            icon: Icons.add_photo_alternate_rounded,
                          ),
                          title: 'Cadastre o resíduo',
                          subtitle: 'Com endereço, material e preço do lote',
                        ),
                        JRow(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          leading: JTile(icon: Icons.handshake_rounded),
                          title: 'Negocie e agende',
                          subtitle: 'Preço fixo ou proposta',
                        ),
                        JRow(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          leading: JTile(icon: Icons.local_shipping_rounded),
                          title: 'Acompanhe até a entrega',
                          subtitle: 'Pagamento em custódia',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    JButton(
                      'Entrar',
                      size: JButtonSize.capsule,
                      onPressed: () =>
                          _ir(context, LoginScreen(controller: controller)),
                    ),
                    const SizedBox(height: 8),
                    JButton(
                      'Criar conta',
                      kind: JButtonKind.alt,
                      size: JButtonSize.capsule,
                      onPressed: () =>
                          _ir(context, RegisterScreen(controller: controller)),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: JPressable(
                        onTap: () =>
                            _ir(context, PlanosScreen(controller: controller)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            'Ver planos',
                            style: AppTypography.bodyMedium.copyWith(
                              color: p.tint,
                            ),
                          ),
                        ),
                      ),
                    ),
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
