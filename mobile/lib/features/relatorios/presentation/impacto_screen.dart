import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../data/resumo.dart';
import 'botao_de_compartilhar.dart';
import 'relatorios_controller.dart';

/// O impacto ambiental (tela 9.4): **previsto**, ainda não calculado.
///
/// O relatório que o gestor ambiental espera (toneladas desviadas, emissão
/// evitada, selo) depende de fatores de emissão por material que a plataforma
/// não tem; o `RelatorioEsg` só existe no schema. Por isso esta tela mostra o
/// que é verdade, o material recolhido no período, e diz com todas as letras o
/// que ainda não existe. **Não há número de exemplo**: um valor inventado numa
/// tela de impacto vira, tirado de contexto, um dado que ninguém conferiu.
class ImpactoScreen extends StatelessWidget {
  const ImpactoScreen({super.key, required this.controller});

  final RelatoriosController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JNavBar(
              back: 'Relatórios',
              actions: [BotaoDeCompartilhar(controller: controller)],
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  final r = controller.resumo;
                  return ListView(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    children: [
                      JLargeTitle(
                        'Impacto',
                        subtitle: controller.periodo.rotulo,
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: JBanner(
                          tone: JTone.info,
                          icon: Icons.science_rounded,
                          title: 'Previsto, ainda não calculado',
                          text:
                              'O cálculo de impacto depende de fatores de '
                              'emissão por material, que a plataforma ainda '
                              'não tem. Por isso não há CO₂ evitado aqui, e '
                              'nenhum número desta tela é estimativa.',
                        ),
                      ),
                      _Recolhido(resumo: r),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                        // A lista não limita a altura: sem o IntrinsicHeight os
                        // dois cartões não teriam como igualar.
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _Pendente(
                                  rotulo: 'CO₂ evitado',
                                  texto: 'Ainda não calculado',
                                ),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: _Pendente(
                                  rotulo: 'Selo',
                                  texto: 'Ainda não existe',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const JSectionFooter(
                        'O peso vem do que foi informado no anúncio ou medido '
                        'no recebimento. Recolhas sem peso seguro ficam de '
                        'fora da soma.',
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Recolhido extends StatelessWidget {
  const _Recolhido({required this.resumo});

  final ResumoDoPeriodo resumo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final r = resumo;
    const texto = Colors.white;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.tint, Color.lerp(p.tint, Colors.black, 0.4)!],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MATERIAL RECOLHIDO',
            style: AppTypography.labelSmall.copyWith(
              color: texto.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            r.temPeso ? pesoBr(r.recolhidoKg) : 'Sem peso informado',
            style: AppTypography.moneyMedium.copyWith(
              color: texto,
              fontSize: r.temPeso ? null : 24,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            r.realizadas == 0
                ? 'Nenhuma recolha realizada no período'
                : 'Em ${r.realizadas == 1 ? '1 recolha realizada' : '${r.realizadas} recolhas realizadas'}',
            style: AppTypography.bodyMedium.copyWith(
              color: texto.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pendente extends StatelessWidget {
  const _Pendente({required this.rotulo, required this.texto});

  final String rotulo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rotulo.toUpperCase(),
            style: AppTypography.labelSmall.copyWith(color: p.fg2),
          ),
          const SizedBox(height: 4),
          Text('—', style: AppTypography.kpi.copyWith(color: p.fg3)),
          Text(texto, style: AppTypography.bodySmall.copyWith(color: p.fg2)),
        ],
      ),
    );
  }
}
