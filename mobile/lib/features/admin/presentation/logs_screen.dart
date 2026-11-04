import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../data/dados.dart';
import '../data/logs.dart';
import '../data/secao.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'exportacao_admin.dart';
import 'link_admin.dart';
import 'processos_controller.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/folha_de_detalhe.dart';
import 'widgets/folha_de_filtros.dart';
import 'widgets/graficos.dart';
import 'widgets/lista_paginada.dart';
import 'widgets/secao_view.dart';

/// As três visões dos logs (telas 13.11 a 13.13).
enum LogsAba {
  processos('Processos'),
  api('Chamadas'),
  navegador('Navegador');

  const LogsAba(this.rotulo);

  final String rotulo;
}

/// Os Logs: o que acontece no Rota Verde, em três visões.
///
/// - **Processos**: a linha do tempo de negócio de todos os usuários;
/// - **Chamadas**: o que chegou ao servidor, com quem chamou, quanto demorou e
///   o erro devolvido;
/// - **Navegador**: o que deu errado do lado de quem usa a web e nunca chegou
///   ao servidor (tela que quebrou, serviço de CEP fora, chamada que não saiu).
///
/// Cada visão fica viva enquanto a tela está aberta (os filtros não se perdem
/// ao trocar), e só a que está à frente se atualiza sozinha.
class LogsScreen extends StatefulWidget {
  const LogsScreen({
    super.key,
    this.abaInicial = LogsAba.processos,
    this.usuarioId,
    this.atualizarACada = const Duration(seconds: 30),
    this.agora,
  });

  final LogsAba abaInicial;

  /// Abre já filtrada pelas chamadas de uma conta ("Ver todas na tela Logs").
  final int? usuarioId;
  final Duration? atualizarACada;
  final DateTime Function()? agora;

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  late LogsAba _aba = widget.abaInicial;
  late final Set<LogsAba> _visitadas = {widget.abaInicial};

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
            const JNavBar(back: 'Mais'),
            const JLargeTitle(
              'Logs',
              subtitle: 'Processos, chamadas à API e erros do navegador',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: JSegmented(
                labels: [for (final a in LogsAba.values) a.rotulo],
                index: _aba.index,
                onChanged: (i) => setState(() {
                  _aba = LogsAba.values[i];
                  _visitadas.add(_aba);
                }),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _aba.index,
                children: [
                  for (final a in LogsAba.values)
                    if (_visitadas.contains(a))
                      switch (a) {
                        LogsAba.processos => _LogsProcessos(
                          ativa: _aba == a,
                          atualizarACada: widget.atualizarACada,
                          agora: widget.agora,
                        ),
                        LogsAba.api => _LogsApi(
                          ativa: _aba == a,
                          atualizarACada: widget.atualizarACada,
                          agora: widget.agora,
                          usuarioId: widget.usuarioId,
                        ),
                        LogsAba.navegador => _LogsNavegador(
                          ativa: _aba == a,
                          atualizarACada: widget.atualizarACada,
                          agora: widget.agora,
                        ),
                      }
                    else
                      const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O `desde` que a API recebe, em UTC, para um período; `tudo` não manda nada.
String? _desdeDoPeriodo(String chave, DateTime agora) =>
    periodoDeLogPorChave(chave).desde(agora.toUtc())?.toIso8601String();

List<(String, String)> get _periodosDoRegistro => [
  for (final p in periodosDoRegistro) (p.chave, p.rotulo),
];

// ===================== chamadas à API =====================

class _LogsApi extends StatefulWidget {
  const _LogsApi({
    required this.ativa,
    required this.atualizarACada,
    required this.agora,
    required this.usuarioId,
  });

  final bool ativa;
  final Duration? atualizarACada;
  final DateTime Function()? agora;
  final int? usuarioId;

  @override
  State<_LogsApi> createState() => _LogsApiState();
}

class _LogsApiState extends State<_LogsApi>
    with AtualizacaoAutomatica<_LogsApi> {
  ConsultaAdmin<ResumoDasChamadas>? _resumo;
  ListaAdminController<ChamadaDaApi>? _lista;
  ExportacaoAdmin? _exportacao;
  late Map<String, String> _f = {
    'periodo': '24h',
    'metodo': '',
    'status': '',
    'rota': '',
    'usuarioId': widget.usuarioId?.toString() ?? '',
    'entidade': '',
    'entidadeId': '',
  };
  String? _erroDeExportacao;
  int _ciclos = 0;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  bool get aVista => super.aVista && widget.ativa;

  @override
  bool get atualizacaoPausada => _lista?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() async {
    _ciclos++;
    // O resumo é a leitura mais pesada: a cada dois ciclos basta.
    if (_ciclos.isEven) unawaited(_resumo?.carregar(silencioso: true));
    await _lista?.atualizarSeguro();
  }

  DateTime get _agora => (widget.agora ?? DateTime.now)();

  Map<String, Object?> _filtrosDaApi() => {
    'desde': _desdeDoPeriodo(_f['periodo'] ?? '24h', _agora),
    'metodo': _f['metodo'],
    'status': _f['status'],
    'rota': _f['rota'],
    'usuarioId': _f['usuarioId'],
    'entidade': _f['entidade'],
    'entidadeId': _f['entidadeId'],
  };

  @override
  void didUpdateWidget(covariant _LogsApi old) {
    super.didUpdateWidget(old);
    // Voltou para a aba: lê de novo, que muita coisa pode ter acontecido.
    if (widget.ativa && !old.ativa && _lista != null) {
      unawaited(_lista!.carregar(silencioso: true));
      unawaited(_resumo!.carregar(silencioso: true));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lista != null) return;
    final s = AppScope.of(context);
    _resumo = ConsultaAdmin<ResumoDasChamadas>(
      buscar: s.admin.logsApiResumo,
      ler: ResumoDasChamadas.fromJson,
      mensagemDeErro: 'Não foi possível ler o resumo das chamadas.',
    );
    _lista = ListaAdminController<ChamadaDaApi>(
      buscar: s.admin.logsApi,
      ler: paginaDeChamadas,
      filtros: _filtrosDaApi(),
      tamanho: 50,
    );
    _exportacao = ExportacaoAdmin(
      api: s.admin,
      compartilhador: s.compartilhador,
      recurso: 'logs/api',
      nomeBase: 'logs-api',
      agora: widget.agora,
    );
    unawaited(_resumo!.carregar());
    unawaited(_lista!.carregar());
    iniciarAtualizacao(primeiraLeitura: false);
  }

  @override
  void dispose() {
    _resumo?.dispose();
    _lista?.dispose();
    _exportacao?.dispose();
    super.dispose();
  }

  void _aplicar() => unawaited(_lista!.aplicar(_filtrosDaApi()));

  Future<void> _filtrar() async {
    final r = await mostrarFiltrosAdmin(
      context,
      titulo: 'Filtrar chamadas',
      atuais: _f,
      itens: [
        GrupoDeFiltro('periodo', 'Período', _periodosDoRegistro, padrao: '24h'),
        GrupoDeFiltro('metodo', 'Método', [
          ('', 'Qualquer'),
          for (final m in metodosDeChamada) (m, m),
        ]),
        const GrupoDeFiltro('status', 'Situação', situacoesDeChamada),
        const CampoDeFiltro(
          'rota',
          'Trecho do caminho',
          dica: '/api/pagamentos, /confirmar…',
        ),
        GrupoDeFiltro('entidade', 'Sobre o quê', [
          ('', 'Qualquer coisa'),
          for (final e in entidadesDeChamada.entries) (e.key, e.value),
        ]),
        const CampoDeFiltro(
          'entidadeId',
          'Nº do item',
          dica: 'Ex.: 42',
          numerico: true,
        ),
        const CampoDeFiltro(
          'usuarioId',
          'Nº da conta',
          dica: 'Ex.: 7',
          numerico: true,
        ),
      ],
    );
    if (r == null || !mounted) return;
    setState(() => _f = r);
    _aplicar();
  }

  void _filtrarPorRota(String rotaComMetodo) {
    final f = filtroDaRota(rotaComMetodo);
    setState(
      () => _f = {..._f, 'metodo': f.metodo, 'rota': f.rota, 'status': 'erro'},
    );
    _aplicar();
  }

  Future<void> _exportar() async {
    setState(() => _erroDeExportacao = null);
    final deu = await _exportacao!.exportar(_filtrosDaApi());
    if (!mounted || deu) return;
    setState(
      () =>
          _erroDeExportacao = _exportacao!.erro ?? 'Não foi possível exportar.',
    );
  }

  bool get _filtrosLigados =>
      _f['periodo'] != '24h' ||
      [
        'metodo',
        'status',
        'rota',
        'usuarioId',
        'entidade',
        'entidadeId',
      ].any((k) => (_f[k] ?? '').isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final l = _lista!;
    return ListaPaginada<ChamadaDaApi>(
      controller: l,
      vazioTitulo: 'Nenhuma chamada',
      vazioTexto: 'Nenhuma chamada registrada com esses filtros.',
      vazioIcone: Icons.swap_vert_rounded,
      tituloIndisponivel: 'Registro de chamadas ainda não ativo',
      cabecalho: _cabecalho(l),
      itemBuilder: (context, q) => _CartaoDaChamada(
        chamada: q,
        aoTocar: () => unawaited(_detalhar(context, q)),
      ),
    );
  }

  List<Widget> _cabecalho(ListaAdminController<ChamadaDaApi> l) {
    return [
      ListenableBuilder(
        listenable: Listenable.merge([_resumo, l]),
        builder: (context, _) {
          final r = _resumo!.dados;
          final registro = r?.registro;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: IndicadorAoVivo(
                  atualizadoEm: l.atualizadoEm,
                  falhou: l.erroDaAtualizacao != null,
                  aCada: widget.atualizarACada,
                ),
              ),
              if (registro != null &&
                  !registro.ativo &&
                  (r?.disponivel ?? true))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: JBanner(
                    tone: JTone.bad,
                    title: 'Registro pausado',
                    text:
                        registro.ultimoErro ??
                        'A última gravação falhou; nova tentativa em instantes.',
                  ),
                ),
            ],
          );
        },
      ),
      _barraDeAcoes(),
      if (_erroDeExportacao != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: JBanner(
            tone: JTone.bad,
            title: 'Exportação falhou',
            text: _erroDeExportacao!,
          ),
        ),
      ListenableBuilder(
        listenable: Listenable.merge([_resumo, l]),
        builder: (context, _) {
          // Sem acesso, nenhum número do painel fica na tela.
          if (l.semAcesso) return const SizedBox.shrink();
          final r = _resumo!.dados;
          final registro = r?.registro;
          final p = context.j;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (r != null && r.disponivel) ...[
                const TituloDeBloco(
                  'Chamadas por hora',
                  nota: 'últimas 24 h · em destaque, erros',
                ),
                CartaoAdmin(
                  child: HistogramaPorHora(
                    total: r.porHora,
                    destaque: r.errosPorHora,
                    horas: r.horas,
                    cor: p.blue,
                    rotulo:
                        'Chamadas registradas por hora nas últimas 24 horas; '
                        'em destaque, as que deram erro',
                  ),
                ),
                GradeDeContadores(
                  contadores: [
                    ContadorAdmin(
                      rotulo: 'Registradas em 24 h',
                      valor: numeroBr(r.registradas),
                    ),
                    ContadorAdmin(
                      rotulo: 'Recusadas (4xx)',
                      valor: numeroBr(r.erros4xx),
                      tom: r.erros4xx > 0 ? JTone.warn : JTone.neutral,
                    ),
                    ContadorAdmin(
                      rotulo: 'Falhas do servidor (5xx)',
                      valor: numeroBr(r.erros5xx),
                      tom: r.erros5xx > 0 ? JTone.bad : JTone.neutral,
                    ),
                  ],
                ),
                _RotasComMaisErros(
                  rotas: r.rotasComMaisErros,
                  aoEscolher: _filtrarPorRota,
                ),
              ],
              if (registro != null)
                SecaoView(
                  SecaoAdmin(
                    'O que é registrado',
                    campos: [
                      campo('Política', registro.politica),
                      campo(
                        'Guardado por',
                        registro.retencaoDias == null
                            ? null
                            : '${registro.retencaoDias} dias',
                      ),
                      campo(
                        'Gravadas desde a última partida da API',
                        numeroBr(registro.gravados),
                      ),
                      campo(
                        'Falhas de gravação',
                        numeroBr(registro.falhas),
                        tom: registro.falhas > 0 ? JTone.warn : null,
                      ),
                      campo(
                        'Última gravação',
                        dataHora(registro.ultimaGravacao),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ];
  }

  /// Filtros e exportação, logo no alto: o histograma e os totais ficam abaixo.
  Widget _barraDeAcoes() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Row(
      children: [
        Expanded(
          child: JButton(
            'Filtros',
            icon: Icons.tune_rounded,
            kind: _filtrosLigados ? JButtonKind.tonal : JButtonKind.alt,
            size: JButtonSize.small,
            onPressed: () => unawaited(_filtrar()),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ListenableBuilder(
            listenable: _exportacao!,
            builder: (context, _) => JButton(
              'Exportar CSV',
              icon: Icons.ios_share_rounded,
              kind: JButtonKind.alt,
              size: JButtonSize.small,
              loading: _exportacao!.exportando,
              onPressed: () => unawaited(_exportar()),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _detalhar(BuildContext context, ChamadaDaApi q) {
    final sobre = q.entidade == null
        ? null
        : '${entidadesDeChamada[q.entidade] ?? q.entidade}'
              '${q.entidadeId == null ? '' : ' #${q.entidadeId}'}';
    final linkDoItem = q.entidadeId == null
        ? null
        : switch (q.entidade) {
            'coleta' => LinkAdmin(DestinoDoLink.anuncio, q.entidadeId!),
            'usuario' => LinkAdmin(DestinoDoLink.conta, q.entidadeId!),
            _ => null,
          };
    return mostrarDetalheEmFolha(
      context,
      titulo: '${q.metodo} ${q.status}',
      subtitulo: dataHora(q.em),
      corpo: [
        SecaoView(
          SecaoAdmin(
            q.caminho,
            etiqueta: EtiquetaAdmin('${q.status}', tomDoStatusHttp(q.status)),
            campos: [
              campo('Rota (modelo)', q.rota),
              campo(
                'Duração',
                q.duracaoMs == null ? null : '${q.duracaoMs} ms',
              ),
              campoConta('Quem', q.usuario, vazio: 'sem login'),
              campo('Sobre', sobre, link: linkDoItem),
              campo('IP de origem', q.ip),
              campo('Navegador', q.navegador),
              campo('Registro', '#${q.id}'),
              if (q.erro != null)
                campo('Erro devolvido', q.erro, tom: JTone.bad),
            ],
          ),
          aoAbrirLink: (l) {
            Navigator.of(context).pop();
            abrirLinkAdmin(context, l);
          },
        ),
      ],
    );
  }
}

class _RotasComMaisErros extends StatelessWidget {
  const _RotasComMaisErros({required this.rotas, required this.aoEscolher});

  final List<({String rota, int erros})> rotas;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloDeBloco('Rotas com mais erros', nota: '24 h'),
        CartaoAdmin(
          padding: EdgeInsets.zero,
          child: rotas.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Nenhum erro nas últimas 24 horas.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < rotas.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: Container(height: 1, color: p.sep),
                        ),
                      JPressable(
                        onTap: () => aoEscolher(rotas[i].rota),
                        semanticLabel:
                            'Filtrar por ${rotas[i].rota}, ${rotas[i].erros} erros',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  rotas[i].rota,
                                  style: AppTypography.bodySmall.copyWith(
                                    color: p.tint,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                numeroBr(rotas[i].erros),
                                style: AppTypography.bodyMedium.copyWith(
                                  color: p.bad,
                                  fontVariations: const [
                                    FontVariation('wght', 600),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _CartaoDaChamada extends StatelessWidget {
  const _CartaoDaChamada({required this.chamada, required this.aoTocar});

  final ChamadaDaApi chamada;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final q = chamada;
    final sobre = q.entidade == null
        ? null
        : '${entidadesDeChamada[q.entidade] ?? q.entidade}'
              '${q.entidadeId == null ? '' : ' #${q.entidadeId}'}';
    return CartaoDeItem(
      rotulo: '${q.metodo} ${q.caminho}',
      alerta: q.falhou,
      aoTocar: aoTocar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LinhaDeCartao(
                  '${q.metodo} ${q.caminho}',
                  forte: true,
                  topo: 0,
                  maxLinhas: 2,
                ),
              ),
              const SizedBox(width: 8),
              SeloAdmin(
                EtiquetaAdmin('${q.status}', tomDoStatusHttp(q.status)),
              ),
            ],
          ),
          LinhaDeCartao(
            '${dataHora(q.em)} · '
            '${q.duracaoMs == null ? '—' : '${numeroBr(q.duracaoMs)} ms'} · '
            '${q.usuario?.nome ?? 'sem login'}',
            tom: q.lenta ? JTone.warn : null,
          ),
          if (sobre != null) LinhaDeCartao('Sobre: $sobre'),
          if (q.erro != null)
            LinhaDeCartao(q.erro!, tom: JTone.bad, maxLinhas: 2),
        ],
      ),
    );
  }
}

// ===================== erros do navegador =====================

class _LogsNavegador extends StatefulWidget {
  const _LogsNavegador({
    required this.ativa,
    required this.atualizarACada,
    required this.agora,
  });

  final bool ativa;
  final Duration? atualizarACada;
  final DateTime Function()? agora;

  @override
  State<_LogsNavegador> createState() => _LogsNavegadorState();
}

class _LogsNavegadorState extends State<_LogsNavegador>
    with AtualizacaoAutomatica<_LogsNavegador> {
  ListaAdminController<ErroDoNavegador>? _lista;
  ExportacaoAdmin? _exportacao;
  Map<String, String> _f = {
    'periodo': '24h',
    'tipo': '',
    'texto': '',
    'tela': '',
    'usuarioId': '',
  };
  String? _erroDeExportacao;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  bool get aVista => super.aVista && widget.ativa;

  @override
  bool get atualizacaoPausada => _lista?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() => _lista?.atualizarSeguro() ?? Future.value();

  DateTime get _agora => (widget.agora ?? DateTime.now)();

  Map<String, Object?> _filtrosDaApi() => {
    'desde': _desdeDoPeriodo(_f['periodo'] ?? '24h', _agora),
    'tipo': _f['tipo'],
    'texto': _f['texto'],
    'tela': _f['tela'],
    'usuarioId': _f['usuarioId'],
  };

  @override
  void didUpdateWidget(covariant _LogsNavegador old) {
    super.didUpdateWidget(old);
    if (widget.ativa && !old.ativa && _lista != null) {
      unawaited(_lista!.carregar(silencioso: true));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lista != null) return;
    final s = AppScope.of(context);
    _lista = ListaAdminController<ErroDoNavegador>(
      buscar: s.admin.logsNavegador,
      ler: paginaDeErros,
      filtros: _filtrosDaApi(),
      tamanho: 50,
    );
    _exportacao = ExportacaoAdmin(
      api: s.admin,
      compartilhador: s.compartilhador,
      recurso: 'logs/navegador',
      nomeBase: 'logs-navegador',
      agora: widget.agora,
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _lista?.dispose();
    _exportacao?.dispose();
    super.dispose();
  }

  void _aplicar() => unawaited(_lista!.aplicar(_filtrosDaApi()));

  Future<void> _filtrar() async {
    final r = await mostrarFiltrosAdmin(
      context,
      titulo: 'Filtrar erros',
      atuais: _f,
      itens: [
        GrupoDeFiltro('periodo', 'Período', _periodosDoRegistro, padrao: '24h'),
        const CampoDeFiltro(
          'texto',
          'Trecho da mensagem ou do endereço',
          dica: 'toFixed, awesomeapi…',
        ),
        const CampoDeFiltro('tela', 'Tela', dica: 'cadastrar…'),
        const CampoDeFiltro(
          'usuarioId',
          'Nº da conta',
          dica: 'Ex.: 7',
          numerico: true,
        ),
      ],
    );
    if (r == null || !mounted) return;
    setState(() => _f = {...r, 'tipo': _f['tipo'] ?? ''});
    _aplicar();
  }

  Future<void> _exportar() async {
    setState(() => _erroDeExportacao = null);
    final deu = await _exportacao!.exportar(_filtrosDaApi());
    if (!mounted || deu) return;
    setState(
      () =>
          _erroDeExportacao = _exportacao!.erro ?? 'Não foi possível exportar.',
    );
  }

  bool get _filtrosLigados =>
      _f['periodo'] != '24h' ||
      ['texto', 'tela', 'usuarioId'].any((k) => (_f[k] ?? '').isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final l = _lista!;
    return ListaPaginada<ErroDoNavegador>(
      controller: l,
      vazioTitulo: 'Nenhum erro',
      vazioTexto: 'Nenhum erro no navegador com esses filtros.',
      vazioIcone: Icons.bug_report_rounded,
      tituloIndisponivel: 'Registro do navegador ainda não ativo',
      cabecalho: _cabecalho(l),
      itemBuilder: (context, e) => _CartaoDoErro(
        erro: e,
        aoTocar: () => unawaited(_detalhar(context, e)),
      ),
    );
  }

  List<Widget> _cabecalho(ListaAdminController<ErroDoNavegador> l) {
    return [
      ListenableBuilder(
        listenable: l,
        builder: (context, _) {
          final registro = RegistroDeLog.de(l.bruto['registro']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: IndicadorAoVivo(
                  atualizadoEm: l.atualizadoEm,
                  falhou: l.erroDaAtualizacao != null,
                  aCada: widget.atualizarACada,
                ),
              ),
              if (registro != null && !registro.ativo && l.disponivel)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: JBanner(
                    tone: JTone.bad,
                    title: 'Registro pausado',
                    text:
                        registro.ultimoErro ??
                        'A última gravação falhou; nova tentativa em instantes.',
                  ),
                ),
            ],
          );
        },
      ),
      _barraDeAcoes(),
      if (_erroDeExportacao != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: JBanner(
            tone: JTone.bad,
            title: 'Exportação falhou',
            text: _erroDeExportacao!,
          ),
        ),
      ListenableBuilder(
        listenable: l,
        builder: (context, _) {
          // Sem acesso, nenhum número do painel fica na tela.
          if (l.semAcesso) return const SizedBox.shrink();
          final porTipo = contagemPorTipo(l.bruto);
          final registro = RegistroDeLog.de(l.bruto['registro']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TituloDeBloco('O que deu errado', nota: 'toque num tipo'),
              FichasDeFiltro(
                fichas: [
                  FichaAdmin(
                    '',
                    'Todos',
                    porTipo.isEmpty
                        ? null
                        : porTipo.values.fold<int>(
                            0,
                            (s, v) => s + v.registros,
                          ),
                  ),
                  for (final t in tiposDeErroDoNavegador.entries)
                    FichaAdmin(
                      t.key,
                      t.value.rotulo,
                      porTipo.isEmpty ? null : (porTipo[t.key]?.registros ?? 0),
                    ),
                ],
                selecionada: _f['tipo'] ?? '',
                aoEscolher: (k) {
                  setState(
                    () => _f = {..._f, 'tipo': k == _f['tipo'] ? '' : k},
                  );
                  _aplicar();
                },
              ),
              const SizedBox(height: 12),
              if (registro != null)
                SecaoView(
                  SecaoAdmin(
                    'O que é registrado',
                    campos: [
                      campo('Política', registro.politica),
                      campo(
                        'Guardado por',
                        registro.retencaoDias == null
                            ? null
                            : '${registro.retencaoDias} dias',
                      ),
                      campo(
                        'Gravados desde a última partida da API',
                        numeroBr(registro.gravados),
                      ),
                      campo(
                        'Descartados (cota por minuto ou envio inválido)',
                        numeroBr(registro.descartados ?? 0),
                        tom: (registro.descartados ?? 0) > 0
                            ? JTone.warn
                            : null,
                      ),
                      campo(
                        'Falhas de gravação',
                        numeroBr(registro.falhas),
                        tom: registro.falhas > 0 ? JTone.warn : null,
                      ),
                      campo(
                        'Última gravação',
                        dataHora(registro.ultimaGravacao),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ];
  }

  /// Filtros e exportação, logo no alto.
  Widget _barraDeAcoes() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Row(
      children: [
        Expanded(
          child: JButton(
            'Filtros',
            icon: Icons.tune_rounded,
            kind: _filtrosLigados ? JButtonKind.tonal : JButtonKind.alt,
            size: JButtonSize.small,
            onPressed: () => unawaited(_filtrar()),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ListenableBuilder(
            listenable: _exportacao!,
            builder: (context, _) => JButton(
              'Exportar CSV',
              icon: Icons.ios_share_rounded,
              kind: JButtonKind.alt,
              size: JButtonSize.small,
              loading: _exportacao!.exportando,
              onPressed: () => unawaited(_exportar()),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _detalhar(BuildContext context, ErroDoNavegador e) {
    final p = context.j;
    final tipo = tipoDeErro(e.tipo);
    return mostrarDetalheEmFolha(
      context,
      titulo: tipo.rotulo,
      subtitulo: dataHora(e.em),
      corpo: [
        SecaoView(
          SecaoAdmin(
            'O que aconteceu',
            etiqueta: EtiquetaAdmin(
              e.ocorrencias > 1 ? '${e.ocorrencias} vezes' : '1 vez',
              tipo.tom,
            ),
            campos: [
              campo('Mensagem', e.mensagem),
              if (e.url != null)
                campo(
                  'Endereço',
                  '${e.metodo == null ? '' : '${e.metodo} '}${e.url}'
                      '${e.status == null ? '' : ' → ${e.status}'}',
                ),
              campo('Tela', e.tela),
              campo('Página', e.pagina),
              campo('Versão do front', e.versao),
              campoConta('Quem', e.usuario, vazio: 'sem login'),
              campo('No relógio do aparelho', dataHora(e.em)),
              campo('Recebido pelo servidor', dataHora(e.recebidoEm)),
              campo('IP de origem', e.ip),
              campo('Navegador', e.navegador),
              campo('Registro', '#${e.id}'),
            ],
          ),
          aoAbrirLink: (l) {
            Navigator.of(context).pop();
            abrirLinkAdmin(context, l);
          },
        ),
        if (e.detalhe != null)
          CartaoAdmin(
            child: SelectableText(
              e.detalhe!,
              style: AppTypography.mono.copyWith(color: p.fg),
            ),
          ),
      ],
    );
  }
}

class _CartaoDoErro extends StatelessWidget {
  const _CartaoDoErro({required this.erro, required this.aoTocar});

  final ErroDoNavegador erro;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final e = erro;
    final tipo = tipoDeErro(e.tipo);
    return CartaoDeItem(
      rotulo: '${tipo.rotulo}: ${e.mensagem}',
      alerta: tipo.tom == JTone.bad,
      aoTocar: aoTocar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: LinhaDeCartao(dataHora(e.em), topo: 0)),
              const SizedBox(width: 8),
              SeloAdmin(EtiquetaAdmin(tipo.rotulo, tipo.tom)),
            ],
          ),
          LinhaDeCartao(e.mensagem, forte: true, maxLinhas: 3),
          if (e.url != null)
            LinhaDeCartao(
              '${e.metodo == null ? '' : '${e.metodo} '}${e.url}',
              maxLinhas: 2,
            ),
          LinhaDeCartao(
            [
              if (e.tela != null) 'tela ${e.tela}',
              '${e.ocorrencias} ${e.ocorrencias == 1 ? 'vez' : 'vezes'}',
              e.usuario?.nome ?? 'sem login',
            ].join(' · '),
          ),
        ],
      ),
    );
  }
}

// ===================== processos =====================

class _LogsProcessos extends StatefulWidget {
  const _LogsProcessos({
    required this.ativa,
    required this.atualizarACada,
    required this.agora,
  });

  final bool ativa;
  final Duration? atualizarACada;
  final DateTime Function()? agora;

  @override
  State<_LogsProcessos> createState() => _LogsProcessosState();
}

class _LogsProcessosState extends State<_LogsProcessos>
    with AtualizacaoAutomatica<_LogsProcessos> {
  ProcessosController? _c;
  final Set<String> _processos = {};
  Map<String, String> _f = {'periodo': '7d', 'coletaId': '', 'usuarioId': ''};

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  bool get aVista => super.aVista && widget.ativa;

  @override
  bool get atualizacaoPausada => _c?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() => _c?.atualizarSeguro() ?? Future.value();

  DateTime get _agora => (widget.agora ?? DateTime.now)();

  Map<String, Object?> _filtrosDaApi() => {
    'processos': [
      for (final p in processosDoPainel.keys)
        if (_processos.contains(p)) p,
    ].join(','),
    // "Desde o início" precisa ir explícito: sem `desde`, a API usa 30 dias.
    'desde':
        _desdeDoPeriodo(_f['periodo'] ?? '7d', _agora) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toIso8601String(),
    'coletaId': _f['coletaId'],
    'usuarioId': _f['usuarioId'],
  };

  @override
  void didUpdateWidget(covariant _LogsProcessos old) {
    super.didUpdateWidget(old);
    if (widget.ativa && !old.ativa && _c != null) {
      unawaited(_c!.carregar(silencioso: true));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = ProcessosController(
      buscar: AppScope.of(context).admin.processos,
      filtros: _filtrosDaApi(),
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _aplicar() => unawaited(_c!.aplicar(_filtrosDaApi()));

  Future<void> _filtrar() async {
    final r = await mostrarFiltrosAdmin(
      context,
      titulo: 'Filtrar processos',
      atuais: _f,
      itens: [
        GrupoDeFiltro('periodo', 'Período', [
          for (final p in periodosDeLog) (p.chave, p.rotulo),
        ], padrao: '7d'),
        const CampoDeFiltro(
          'coletaId',
          'Nº do anúncio',
          dica: 'Ex.: 42',
          numerico: true,
        ),
        const CampoDeFiltro(
          'usuarioId',
          'Nº da conta',
          dica: 'Ex.: 7',
          numerico: true,
        ),
      ],
    );
    if (r == null || !mounted) return;
    setState(() => _f = r);
    _aplicar();
  }

  bool get _filtrosLigados =>
      _f['periodo'] != '7d' ||
      ['coletaId', 'usuarioId'].any((k) => (_f[k] ?? '').isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    final p = context.j;
    return RefreshIndicator(
      onRefresh: () => c.carregar(silencioso: true),
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final itens = c.itens;
          final contagem = <String, int>{};
          for (final e in itens) {
            contagem[e.processo] = (contagem[e.processo] ?? 0) + 1;
          }
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: IndicadorAoVivo(
                  atualizadoEm: c.atualizadoEm,
                  falhou: c.erroDaAtualizacao != null,
                  aCada: widget.atualizarACada,
                ),
              ),
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: processosDoPainel.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final chave = processosDoPainel.keys.elementAt(i);
                    final n = contagem[chave];
                    return JChip(
                      '${processoDoPainel(chave).rotulo}'
                      '${n == null ? '' : ' · $n'}',
                      selected: _processos.contains(chave),
                      onTap: () {
                        setState(() {
                          if (!_processos.remove(chave)) _processos.add(chave);
                        });
                        _aplicar();
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: JButton(
                  'Filtros',
                  icon: Icons.tune_rounded,
                  kind: _filtrosLigados ? JButtonKind.tonal : JButtonKind.alt,
                  size: JButtonSize.small,
                  block: false,
                  onPressed: () => unawaited(_filtrar()),
                ),
              ),
              ..._corpo(context, c, itens),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'Fontes: usuário, coleta, negociação, disponibilidade, '
                  'mensagens do sistema, pagamento_evento, '
                  'proposta_transporte, documento_evento, avaliação e '
                  'log_auditoria. Vale também para o que aconteceu antes do '
                  'registro de chamadas existir.',
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _corpo(
    BuildContext context,
    ProcessosController c,
    List<EventoDeProcesso> itens,
  ) {
    switch (c.estado) {
      case EstadoDaConsulta.carregando:
        return const [
          SizedBox(height: 220, child: JLoading(label: 'Carregando…')),
        ];
      case EstadoDaConsulta.erro:
        return [
          ErroAdmin(
            mensagem: c.erro ?? 'Tente novamente.',
            aoTentar: () => unawaited(c.carregar()),
          ),
        ];
      case EstadoDaConsulta.semAcesso:
        return [
          SemAcessoAdmin(
            aoSair: () => unawaited(AppScope.of(context).auth.logout()),
          ),
        ];
      case EstadoDaConsulta.pronto:
        break;
    }
    return [
      if (c.erroDaAtualizacao != null) AvisoDeAtualizacao(c.erroDaAtualizacao!),
      SecaoView(
        SecaoAdmin(
          'Linha do tempo',
          subtitulo:
              '${contagemDe(itens.length, 'evento', 'eventos')} · do mais recente para o mais antigo'
              '${_processos.isEmpty ? ' · todos os processos' : ''}',
          vazio: 'Nenhum evento com esses filtros.',
          itens: [
            for (final e in itens)
              ItemAdmin(
                e.titulo,
                detalhe: [
                  e.ator == null ? 'pelo sistema' : 'por ${e.ator!.nome}',
                  if (e.coletaId != null) 'anúncio #${e.coletaId}',
                  ?e.detalhe,
                ].join(' · '),
                quando: dataHora(e.em),
                etiqueta: EtiquetaAdmin(
                  processoDoPainel(e.processo).rotulo,
                  processoDoPainel(e.processo).tom,
                ),
                alerta: e.alerta,
                link: e.coletaId != null
                    ? LinkAdmin(DestinoDoLink.anuncio, e.coletaId!)
                    : (e.ator == null
                          ? null
                          : LinkAdmin(DestinoDoLink.conta, e.ator!.id)),
              ),
          ],
        ),
        aoAbrirLink: (l) => abrirLinkAdmin(context, l),
      ),
      if (c.temMais)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            children: [
              if (c.erroAoCarregarMais != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    c.erroAoCarregarMais!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      color: context.j.bad,
                    ),
                  ),
                ),
              JButton(
                'Carregar mais antigos',
                kind: JButtonKind.tonal,
                size: JButtonSize.medium,
                block: false,
                loading: c.carregandoMais,
                onPressed: () => unawaited(c.carregarMais()),
              ),
            ],
          ),
        ),
    ];
  }
}
