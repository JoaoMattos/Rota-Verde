import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../shell/models/modos.dart';
import '../data/dados.dart';
import '../data/torre.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/corpo_de_consulta.dart';
import 'widgets/graficos.dart';

/// A cor de cada status no mapa. O texto da legenda diz o nome e a contagem: a
/// cor nunca é a única pista.
Map<String, Color> coresDoMapa(JPalette p) => {
  'disponivel': p.tint,
  'negociando': p.warn,
  'agendada': p.blue,
  'em_transito': const Color(0xFF0B7C8A),
};

/// A Torre de controle (tela 13.1): contadores, mapa e eventos ao vivo. É
/// polling de 10 s (o substituto de tempo real até a issue #13 existir), e só
/// com a aba à vista: escondida, não consulta nada.
class TorreScreen extends StatefulWidget {
  const TorreScreen({
    super.key,
    this.atualizarACada = const Duration(seconds: 10),
  });

  final Duration? atualizarACada;

  @override
  State<TorreScreen> createState() => _TorreScreenState();
}

class _TorreScreenState extends State<TorreScreen>
    with AtualizacaoAutomatica<TorreScreen> {
  ConsultaAdmin<TorreVisao>? _c;
  String _filtroDoMapa = '';
  bool _soAlertas = false;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  AbaId? get abaDaTela => AbaId.torre;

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
    _c = ConsultaAdmin<TorreVisao>(
      buscar: admin.torre,
      ler: TorreVisao.fromJson,
      mensagemDeErro: 'Não foi possível carregar a Torre. Tente novamente.',
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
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
          child: CorpoDeConsulta<TorreVisao>(
            consulta: c,
            rotuloCarregando: 'Carregando a Torre…',
            cabecalho: [
              const SizedBox(height: 8),
              const JLargeTitle(
                'Torre de controle',
                subtitle: 'Contadores, mapa e eventos ao vivo',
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
            construir: (context, d) => _conteudo(context, d),
          ),
        ),
      ),
    );
  }

  List<Widget> _conteudo(BuildContext context, TorreVisao d) {
    final p = context.j;
    final k = d.contadores;
    final cores = coresDoMapa(p);
    final pontos = d.pontos(_filtroDoMapa.isEmpty ? null : _filtroDoMapa);
    final eventos = d.eventosVisiveis(soAlertas: _soAlertas);
    return [
      GradeDeContadores(
        contadores: [
          ContadorAdmin(
            rotulo: 'Pedidos ativos',
            valor: numeroBr(k.pedidosAtivos),
            detalhe: 'disponível + negociando + agendada',
            destaque: true,
          ),
          ContadorAdmin(
            rotulo: 'Em trânsito agora',
            valor: numeroBr(k.emTransito),
          ),
          ContadorAdmin(
            rotulo: 'Usuários online',
            valor: numeroBr(k.usuariosOnline),
            detalhe: 'ativos nos últimos 5 min',
          ),
          ContadorAdmin(
            rotulo: 'Requisições / min',
            valor: k.requisicoesPorMinuto.toString().replaceFirst('.', ','),
            detalhe: 'média dos últimos 5 min',
          ),
          ContadorAdmin(
            rotulo: 'Erros 5xx (1 h)',
            valor: percentual(k.taxaErros5xx),
            detalhe:
                '${numeroBr(k.erros5xx)} de ${numeroBr(k.requisicoesNaHora)} '
                'chamadas',
            tom: k.errosAltos ? JTone.warn : JTone.neutral,
          ),
          ContadorAdmin(
            rotulo: 'Latência p95',
            valor: k.p95Ms == null ? '—' : '${k.p95Ms} ms',
            detalhe: 'zera a cada deploy',
          ),
        ],
      ),
      const TituloDeBloco('Mapa operacional', nota: 'coletas vivas'),
      FichasDeFiltro(
        fichas: [
          const FichaAdmin('', 'Todos'),
          for (final s in statusDoMapa)
            FichaAdmin(s, statusDeColeta[s]?.$1 ?? s),
        ],
        selecionada: _filtroDoMapa,
        aoEscolher: (k) => setState(() => _filtroDoMapa = k),
      ),
      const SizedBox(height: 10),
      CartaoAdmin(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DispersaoDoMapa(pontos: pontos, cores: cores),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final s in statusDoMapa)
                  _ItemDaLegenda(
                    cor: cores[s]!,
                    texto:
                        '${statusDeColeta[s]?.$1 ?? s} '
                        '${numeroBr(d.porStatus[s] ?? 0)}',
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Posição relativa das coletas, sem mapa de fundo.',
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          ],
        ),
      ),
      const TituloDeBloco('Eventos', nota: 'mais recentes primeiro'),
      FichasDeFiltro(
        fichas: [
          const FichaAdmin('todos', 'Tudo'),
          FichaAdmin('alertas', 'Alertas', d.totalAlertas),
        ],
        selecionada: _soAlertas ? 'alertas' : 'todos',
        aoEscolher: (k) => setState(() => _soAlertas = k == 'alertas'),
      ),
      const SizedBox(height: 10),
      CartaoAdmin(
        padding: EdgeInsets.zero,
        child: eventos.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Nenhum evento${_soAlertas ? ' de alerta' : ''} recente.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
              )
            : Column(
                children: [
                  for (var i = 0; i < eventos.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 14),
                        child: Container(height: 1, color: p.sep),
                      ),
                    _LinhaDeEvento(eventos[i]),
                  ],
                ],
              ),
      ),
      const TituloDeBloco('Séries recentes'),
      _CartaoDeSerie(
        rotulo: 'Requisições na última hora',
        valores: d.series.requisicoesPorMinuto,
        cor: p.tint,
      ),
      _CartaoDeSerie(
        rotulo: 'Novos pedidos nas últimas 12 h',
        valores: d.series.novosPedidosPorHora,
        cor: p.blue,
      ),
      _CartaoDeSerie(
        rotulo: 'Pagamentos em custódia nas últimas 12 h',
        valores: d.series.pagamentosPorHora,
        cor: const Color(0xFF6B3FD0),
      ),
      _CartaoDeSerie(
        rotulo: 'Erros 5xx na última hora',
        valores: d.series.erros5xxPorMinuto,
        cor: p.bad,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Text(
          'Fontes: coleta, pagamento_evento, documento_evento, usuario, '
          'log_auditoria e as medidas em memória da API (por instância; zeram '
          'a cada deploy ou quando a Render hiberna o serviço).',
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
    ];
  }
}

class _ItemDaLegenda extends StatelessWidget {
  const _ItemDaLegenda({required this.cor, required this.texto});

  final Color cor;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(texto, style: AppTypography.bodySmall.copyWith(color: context.j.fg)),
    ],
  );
}

class _LinhaDeEvento extends StatelessWidget {
  const _LinhaDeEvento(this.evento);

  final EventoDaTorre evento;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final e = evento;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              horaCurta(e.em),
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (e.alerta) ...[
                      Icon(Icons.error_rounded, size: 15, color: p.bad),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      e.rotuloDoTipo.toUpperCase(),
                      style: AppTypography.labelSmall.copyWith(
                        color: e.alerta ? p.bad : p.fg2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  e.texto,
                  style: AppTypography.bodyMedium.copyWith(
                    color: e.alerta ? p.bad : p.fg,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartaoDeSerie extends StatelessWidget {
  const _CartaoDeSerie({
    required this.rotulo,
    required this.valores,
    required this.cor,
  });

  final String rotulo;
  final List<double> valores;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return CartaoAdmin(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rotulo,
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ),
              Text(
                numeroBr(SeriesDaTorre.soma(valores)),
                style: AppTypography.kpi.copyWith(color: p.fg),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Sparkline(valores: valores, cor: cor, rotulo: rotulo),
        ],
      ),
    );
  }
}
