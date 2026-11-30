import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../data/periodo.dart';
import '../data/resumo.dart';
import 'botao_de_compartilhar.dart';
import 'folha_de_periodo.dart';
import 'graficos_do_relatorio.dart';
import 'historico_screen.dart';
import 'impacto_screen.dart';
import 'relatorios_controller.dart';

/// Relatórios (tela 9.1): o resumo do mês com os três números da web (recolhido,
/// realizadas, pendentes), as semanas em colunas e o volume por material. Daqui
/// se chega ao histórico de recolhas (9.2) e ao impacto (9.4), e a barra
/// compartilha o relatório (9.5).
///
/// Sem rota de relatório no servidor, tudo sai de `GET /coletas` (ver
/// [RelatoriosController]). Só entram as recolhas de que a pessoa participa.
class RelatoriosScreen extends StatefulWidget {
  const RelatoriosScreen({super.key, required this.usuario, this.agora});

  final User usuario;

  /// O relógio do relatório (para o mês de abertura); testes fixam um.
  final DateTime Function()? agora;

  @override
  State<RelatoriosScreen> createState() => _RelatoriosScreenState();
}

class _RelatoriosScreenState extends State<RelatoriosScreen> {
  RelatoriosController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = RelatoriosController(
      usuarioId: widget.usuario.id,
      coletas: AppScope.of(context).coletas,
      agora: widget.agora,
    );
    unawaited(_c!.carregar());
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _escolherPeriodo() async {
    final c = _c!;
    final escolhido = await mostrarPeriodos(
      context,
      periodos: c.periodosDisponiveis,
      atual: c.periodo,
    );
    if (escolhido != null) c.escolherPeriodo(escolhido);
  }

  void _abrir(Widget tela) => unawaited(
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => tela)),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JNavBar(
              back: 'Mais',
              actions: [BotaoDeCompartilhar(controller: c)],
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => RefreshIndicator(
                  color: p.tint,
                  backgroundColor: p.card,
                  onRefresh: () => c.carregar(silencioso: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    children: _filhos(context, c),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _filhos(BuildContext context, RelatoriosController c) {
    const titulo = JLargeTitle('Relatórios');
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return [titulo, const JLoading(label: 'Montando o relatório…')];
      case EstadoDaLista.erro:
        return [
          titulo,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: JBanner(
              tone: JTone.bad,
              title: 'Não foi possível carregar',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
          ),
        ];
      case EstadoDaLista.pronto:
        break;
    }
    final r = c.resumo;
    return [
      titulo,
      _SeletorDePeriodo(periodo: c.periodo, aoTocar: _escolherPeriodo),
      if (c.truncado)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: JBanner(
            tone: JTone.warn,
            title: 'Relatório parcial',
            text:
                'A plataforma tem mais coletas do que o aplicativo lê de uma '
                'vez. As suas vendas estão completas; compras e fretes mais '
                'antigos podem não aparecer.',
          ),
        ),
      if (r.vazio)
        JEmpty(
          icon: Icons.bar_chart_rounded,
          title: 'Nenhuma recolha',
          text: c.periodo.ehTudo
              ? 'Quando você vender, comprar ou transportar, o resumo aparece aqui.'
              : 'Não há recolhas em ${c.periodo.rotuloEmFrase}.',
          action: c.periodo.ehTudo ? null : 'Ver todo o período',
          onAction: () => c.escolherPeriodo(const PeriodoDoRelatorio.tudo()),
        )
      else ...[
        _Numeros(resumo: r),
        if (r.semPeso > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: JBanner(
              tone: JTone.info,
              text:
                  '${r.semPeso == 1 ? '1 recolha realizada não tem' : '${r.semPeso} recolhas realizadas não têm'}'
                  ' peso informado com segurança e ficou fora da soma de quilos.',
            ),
          ),
        _Cartao(
          titulo: r.periodo.ehTudo ? 'Por mês' : 'Por semana',
          filho: r.temPeso
              ? ColunasDeQuilos(
                  barras: r.barras,
                  rotulo: r.periodo.ehTudo
                      ? 'Quilos recolhidos por mês'
                      : 'Quilos recolhidos por semana em ${r.periodo.rotuloEmFrase}',
                )
              : const _SemPeso(),
        ),
        _Cartao(
          titulo: 'Por material',
          filho: r.materiais.isEmpty
              ? const _SemPeso()
              : BarrasPorMaterial(materiais: r.materiais),
        ),
        const SizedBox(height: 18),
        JGroup(
          children: [
            JRow(
              title: 'Histórico de recolhas',
              value: '${r.recolhas.length}',
              chevron: true,
              onTap: () => _abrir(
                HistoricoScreen(controller: c, usuarioId: widget.usuario.id),
              ),
            ),
            JRow(
              title: 'Impacto ambiental',
              trailing: const JPill('PREVISTO', tone: JTone.warn),
              chevron: true,
              onTap: () => _abrir(ImpactoScreen(controller: c)),
            ),
          ],
        ),
      ],
      if (c.atualizadoEm != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
          child: Text(
            'Atualizado às ${_hora(c.atualizadoEm!)}',
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
          ),
        ),
    ];
  }

  static String _hora(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

class _SeletorDePeriodo extends StatelessWidget {
  const _SeletorDePeriodo({required this.periodo, required this.aoTocar});

  final PeriodoDoRelatorio periodo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: JPressable(
          onTap: aoTocar,
          semanticLabel: 'Período: ${periodo.rotulo}. Tocar para trocar',
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
            decoration: BoxDecoration(
              color: p.fill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PERÍODO',
                      style: AppTypography.labelSmall.copyWith(color: p.fg2),
                    ),
                    Text(
                      periodo.rotulo,
                      style: AppTypography.bodyLarge.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(Icons.unfold_more_rounded, size: 20, color: p.fg2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Numeros extends StatelessWidget {
  const _Numeros({required this.resumo});

  final ResumoDoPeriodo resumo;

  @override
  Widget build(BuildContext context) {
    final r = resumo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: JKpiStrip(
        items: [
          JKpi('Recolhido', r.temPeso ? pesoBr(r.recolhidoKg) : '—'),
          JKpi('Realizadas', '${r.realizadas}'),
          JKpi('Pendentes', '${r.pendentes}'),
        ],
      ),
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.titulo, required this.filho});

  final String titulo;
  final Widget filho;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(titulo, style: AppTypography.titleMedium.copyWith(color: p.fg)),
          const SizedBox(height: 12),
          filho,
        ],
      ),
    );
  }
}

class _SemPeso extends StatelessWidget {
  const _SemPeso();

  @override
  Widget build(BuildContext context) => Text(
    'Nenhuma recolha realizada com peso informado neste período.',
    style: AppTypography.bodyMedium.copyWith(color: context.j.fg2),
  );
}
