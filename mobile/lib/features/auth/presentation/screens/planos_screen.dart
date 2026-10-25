import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/nav.dart';
import '../controllers/auth_controller.dart';
import 'register_screen.dart';

/// Planos (tela 1.2): os dois da página inicial da web. Na web os dois botões
/// levam ao cadastro e **não existe cobrança de assinatura**; o aplicativo não
/// finge que existe.
class PlanosScreen extends StatelessWidget {
  const PlanosScreen({super.key, required this.controller});

  final AuthController controller;

  void _cadastrar(BuildContext context) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(controller: controller),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const JNavBar(back: 'Voltar'),
            const JLargeTitle(
              'Escolha seu plano',
              subtitle:
                  'Para apoiar o meio ambiente, seja você cidadão ou uma '
                  'grande empresa.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  _Plano(
                    titulo: 'Cidadão',
                    subtitulo: 'Pessoa física',
                    selo: const JPill('Grátis', tone: JTone.neutral),
                    itens: const [
                      'Cadastro ilimitado de resíduos',
                      'Acompanhamento de coletas',
                      'Chat direto com as cooperativas',
                    ],
                    botao: JButton(
                      'Criar conta grátis',
                      kind: JButtonKind.alt,
                      size: JButtonSize.capsule,
                      onPressed: () => _cadastrar(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Plano(
                    destaque: true,
                    titulo: 'Empresas e geradoras',
                    subtitulo:
                        'Estabelecimentos, grandes geradores e condomínios',
                    selo: const JPill('Mais popular'),
                    preco: 'R\$ 99',
                    itens: const [
                      'Gestão de múltiplas rotas',
                      'Relatórios avançados ESG',
                      'Suporte prioritário',
                      'Selo Empresa Sustentável',
                    ],
                    botao: JButton(
                      'Assinar plano Empresa',
                      size: JButtonSize.capsule,
                      onPressed: () => _cadastrar(context),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const JBanner(
                    tone: JTone.info,
                    text:
                        'Hoje não existe cobrança de assinatura: os dois '
                        'botões levam ao cadastro.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Plano extends StatelessWidget {
  const _Plano({
    required this.titulo,
    required this.subtitulo,
    required this.selo,
    required this.itens,
    required this.botao,
    this.preco,
    this.destaque = false,
  });

  final String titulo;
  final String subtitulo;
  final Widget selo;
  final List<String> itens;
  final Widget botao;
  final String? preco;
  final bool destaque;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: destaque ? Border.all(color: p.tint, width: 2) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: AppTypography.titleMedium.copyWith(color: p.fg),
                    ),
                    Text(
                      subtitulo,
                      style: AppTypography.footnote.copyWith(color: p.fg2),
                    ),
                  ],
                ),
              ),
              selo,
            ],
          ),
          if (preco != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  preco!,
                  style: AppTypography.displayLarge.copyWith(
                    color: p.fg,
                    fontSize: 30,
                    height: 34 / 30,
                  ),
                ),
                Text(
                  ' /mês',
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          for (final item in itens)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_rounded, size: 19, color: p.tint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: AppTypography.bodyMedium.copyWith(color: p.fg),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          botao,
        ],
      ),
    );
  }
}
