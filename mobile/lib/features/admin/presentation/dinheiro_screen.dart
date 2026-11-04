import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../../shell/models/modos.dart';
import '../data/dados.dart';
import '../data/financeiro.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'link_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/corpo_de_consulta.dart';
import 'widgets/graficos.dart';
import 'widgets/secao_view.dart';

/// A aba Dinheiro (tela 13.10): receita da plataforma, o que está em custódia,
/// o funil dos pagamentos, os meios e o livro-razão. **Só leitura**: nenhuma
/// conta de comissão é refeita aqui, tudo vem do que a transação e o
/// pagamento já gravaram. Atualiza a cada 30 s com a aba à vista.
class DinheiroScreen extends StatefulWidget {
  const DinheiroScreen({
    super.key,
    this.atualizarACada = const Duration(seconds: 30),
  });

  final Duration? atualizarACada;

  @override
  State<DinheiroScreen> createState() => _DinheiroScreenState();
}

class _DinheiroScreenState extends State<DinheiroScreen>
    with AtualizacaoAutomatica<DinheiroScreen> {
  ConsultaAdmin<FinanceiroVisao>? _c;
  PeriodoDoDinheiro _periodo = PeriodoDoDinheiro.mes;
  bool _soExcecoes = false;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  AbaId? get abaDaTela => AbaId.dinheiro;

  @override
  bool get atualizacaoPausada => _c?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() =>
      _c?.carregar(silencioso: true) ?? Future.value();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final admin = AppScope.of(context).admin;
    _c = ConsultaAdmin<FinanceiroVisao>(
      buscar: () => admin.financeiro(_periodo.chave),
      ler: FinanceiroVisao.fromJson,
      mensagemDeErro:
          'Não foi possível carregar o painel de dinheiro. Tente novamente.',
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _trocarPeriodo(int i) {
    final novo = PeriodoDoDinheiro.values[i];
    if (novo == _periodo) return;
    setState(() => _periodo = novo);
    unawaited(_c!.carregar());
  }

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    return TickerMode(
      enabled: aVista,
      child: ColoredBox(
        color: context.j.bg,
        child: SafeArea(
          bottom: false,
          child: CorpoDeConsulta<FinanceiroVisao>(
            consulta: c,
            rotuloCarregando: 'Carregando o dinheiro…',
            cabecalho: [
              const SizedBox(height: 8),
              const JLargeTitle(
                'Dinheiro',
                subtitle: 'Só leitura: o que já foi gravado',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: JSegmented(
                  labels: [for (final p in PeriodoDoDinheiro.values) p.rotulo],
                  index: _periodo.index,
                  onChanged: _trocarPeriodo,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: ListenableBuilder(
                  listenable: c,
                  builder: (context, _) => IndicadorAoVivo(
                    atualizadoEm: c.atualizadoEm,
                    falhou: c.erroDaAtualizacao != null,
                    aCada: widget.atualizarACada,
                  ),
                ),
              ),
            ],
            construir: _conteudo,
          ),
        ),
      ),
    );
  }

  List<Widget> _conteudo(BuildContext context, FinanceiroVisao v) {
    final p = context.j;
    final cores = ReceitaEmpilhada.coresDe(p);
    final totalDeMeios = v.totalDeMeios;
    final maiorFunil = v.maiorDoFunil;
    double f(int n) => n / maiorFunil;
    String pct(int n) => '${((n / totalDeMeios) * 100).round()}%';
    return [
      if (v.simulado)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: JBanner(
            tone: JTone.warn,
            title: 'PAGAMENTOS SIMULADOS',
            text:
                'O provedor é um adaptador interno: nenhum valor abaixo move '
                'dinheiro real. Com um provedor real, o livro-razão passa a '
                'conciliar com o extrato dele.',
          ),
        ),
      GradeDeContadores(
        contadores: [
          ContadorAdmin(
            rotulo: 'Receita da plataforma',
            valor: reaisInteiros(v.receita.valor),
            detalhe:
                '${v.receita.textoDaVariacao}'
                '${v.taxa == null ? '' : ' · ${v.taxa.toString().replaceFirst('.', ',')}% do volume'}',
            destaque: true,
          ),
          ContadorAdmin(
            rotulo: 'Volume negociado',
            valor: reaisInteiros(v.volume.valor),
            detalhe: v.volume.textoDaVariacao,
          ),
          ContadorAdmin(
            rotulo: 'Em custódia agora',
            valor: reaisInteiros(v.emCustodia.valor),
            detalhe: contagemDe(
              v.emCustodia.quantidade,
              'pagamento',
              'pagamentos',
            ),
          ),
          ContadorAdmin(
            rotulo: 'Liberado a vendedores',
            valor: reaisInteiros(v.liberado.valor),
            detalhe: contagemDe(
              v.liberado.quantidade,
              'pagamento',
              'pagamentos',
            ),
          ),
          ContadorAdmin(
            rotulo: 'Estornado',
            valor: reaisInteiros(v.estornado.valor),
            detalhe: contagemDe(v.estornado.quantidade, 'estorno', 'estornos'),
            tom: (v.estornado.quantidade ?? 0) > 0 ? JTone.bad : JTone.neutral,
          ),
          ContadorAdmin(
            rotulo: 'Pix a expirar (1 h)',
            valor: numeroBr(v.pixAExpirar.quantidade),
            detalhe: '${reaisInteiros(v.pixAExpirar.valor)} aguardando',
            tom: (v.pixAExpirar.quantidade ?? 0) > 0
                ? JTone.warn
                : JTone.neutral,
          ),
        ],
      ),
      const TituloDeBloco('Receita por faixa', nota: 'origem da comissão'),
      CartaoAdmin(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _Legenda(cor: cores[0], texto: 'Comprador'),
                _Legenda(cor: cores[1], texto: 'Vendedor'),
                _Legenda(cor: cores[2], texto: 'Transporte'),
              ],
            ),
            const SizedBox(height: 10),
            ReceitaEmpilhada(
              serie: v.serie,
              periodo: v.periodo,
              maior: v.maiorFaixa,
            ),
          ],
        ),
      ),
      const TituloDeBloco('Funil do pagamento', nota: 'criados no período'),
      CartaoAdmin(
        child: Column(
          children: [
            BarraAdmin(
              rotulo: 'Aguardando',
              valor: numeroBr(v.funil['aguardando'] ?? 0),
              fracao: f(v.funil['aguardando'] ?? 0),
              cor: p.warn,
            ),
            BarraAdmin(
              rotulo: 'Em custódia',
              valor: numeroBr(v.funil['em_custodia'] ?? 0),
              fracao: f(v.funil['em_custodia'] ?? 0),
              cor: p.blue,
            ),
            BarraAdmin(
              rotulo: 'Liberado',
              valor: numeroBr(v.funil['liberado'] ?? 0),
              fracao: f(v.funil['liberado'] ?? 0),
              cor: p.tint,
            ),
            BarraAdmin(
              rotulo: 'Expirado',
              valor: numeroBr(v.funil['expirado'] ?? 0),
              fracao: f(v.funil['expirado'] ?? 0),
              cor: p.warn,
              recuada: true,
            ),
            BarraAdmin(
              rotulo: 'Recusado',
              valor: numeroBr(v.funil['recusado'] ?? 0),
              fracao: f(v.funil['recusado'] ?? 0),
              cor: p.bad,
              recuada: true,
            ),
            BarraAdmin(
              rotulo: 'Estornado',
              valor: numeroBr(v.funil['estornado'] ?? 0),
              fracao: f(v.funil['estornado'] ?? 0),
              cor: const Color(0xFF6B3FD0),
              recuada: true,
            ),
            BarraAdmin(
              rotulo: 'Cancelado',
              valor: numeroBr(v.funil['cancelado'] ?? 0),
              fracao: f(v.funil['cancelado'] ?? 0),
              cor: p.fg2,
              recuada: true,
            ),
          ],
        ),
      ),
      const TituloDeBloco('Meio de pagamento'),
      CartaoAdmin(
        child: Column(
          children: [
            BarraAdmin(
              rotulo: 'Pix',
              valor: pct(v.meios['pix'] ?? 0),
              fracao: (v.meios['pix'] ?? 0) / totalDeMeios,
              cor: p.tint,
            ),
            BarraAdmin(
              rotulo: 'Crédito',
              valor: pct(v.meios['credito'] ?? 0),
              fracao: (v.meios['credito'] ?? 0) / totalDeMeios,
              cor: p.blue,
            ),
            BarraAdmin(
              rotulo: 'Débito',
              valor: pct(v.meios['debito'] ?? 0),
              fracao: (v.meios['debito'] ?? 0) / totalDeMeios,
              cor: const Color(0xFF6B3FD0),
            ),
          ],
        ),
      ),
      TituloDeBloco('Quem paga a receita', nota: reais(v.receita.valor)),
      CartaoAdmin(
        child: Column(
          children: [
            _LinhaDeValor('Comissão do comprador', reais(v.origemComprador)),
            _LinhaDeValor('Comissão do vendedor', reais(v.origemVendedor)),
            _LinhaDeValor('Comissão do transporte', reais(v.origemTransporte)),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Só exceções',
                style: AppTypography.bodyLarge.copyWith(color: p.fg),
              ),
            ),
            JSwitch(
              value: _soExcecoes,
              onChanged: (v) => setState(() => _soExcecoes = v),
            ),
          ],
        ),
      ),
      SecaoView(
        secaoDoLivro(v, soExcecoes: _soExcecoes),
        aoAbrirLink: (l) => abrirLinkAdmin(context, l),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Text(
          'Fontes: transação (comissões registradas no fechamento), pagamento e '
          'pagamento_evento. Custódia e Pix a expirar são o estoque de agora e '
          'não mudam com o período.',
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
    ];
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.cor, required this.texto});

  final Color cor;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: cor,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(texto, style: AppTypography.bodySmall.copyWith(color: context.j.fg)),
    ],
  );
}

class _LinhaDeValor extends StatelessWidget {
  const _LinhaDeValor(this.rotulo, this.valor);

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            ),
          ),
          Text(
            valor,
            style: AppTypography.bodyMedium.copyWith(
              color: p.fg,
              fontVariations: const [FontVariation('wght', 600)],
            ),
          ),
        ],
      ),
    );
  }
}
