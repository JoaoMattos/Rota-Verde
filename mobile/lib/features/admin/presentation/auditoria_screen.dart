import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../data/auditoria.dart';
import '../data/dados.dart';
import '../data/secao.dart';
import 'consulta_admin.dart';
import 'exportacao_admin.dart';
import 'link_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/diff_view.dart';
import 'widgets/folha_de_detalhe.dart';
import 'widgets/folha_de_filtros.dart';
import 'widgets/graficos.dart';
import 'widgets/lista_paginada.dart';
import 'widgets/secao_view.dart';

/// A Auditoria (telas 13.14 e 13.15): a trilha de quem fez o quê, de onde e
/// quando, com filtro, o antes e o depois de cada evento e a exportação em CSV.
/// A própria exportação entra na trilha, e a lista é lida de novo depois dela.
class AuditoriaScreen extends StatefulWidget {
  const AuditoriaScreen({super.key, this.agora});

  final DateTime Function()? agora;

  @override
  State<AuditoriaScreen> createState() => _AuditoriaScreenState();
}

class _AuditoriaScreenState extends State<AuditoriaScreen> {
  ListaAdminController<EventoDeAuditoria>? _lista;
  ConsultaAdmin<ResumoDaAuditoria>? _resumo;
  ExportacaoAdmin? _exportacao;
  Map<String, String> _f = {
    'periodo': '24h',
    'acoes': '',
    'entidade': '',
    'ator': '',
    'ip': '',
    'apenasAdmin': '',
    'apenasFalhas': '',
  };
  String? _erroDeExportacao;

  DateTime get _agora => (widget.agora ?? DateTime.now)().toUtc();

  /// Os filtros como a API os espera. O `desde` é calculado **ao aplicar** e
  /// fica congelado: se mudasse a cada leitura, a lista pularia sozinha e a
  /// paginação perderia o fio.
  Map<String, Object?> _filtrosDaApi() {
    final periodo = periodosDeAuditoria.firstWhere(
      (p) => p.$1 == (_f['periodo'] ?? '24h'),
      orElse: () => periodosDeAuditoria.first,
    );
    return {
      'acoes': _f['acoes'],
      'entidade': _f['entidade'],
      'ator': _f['ator'],
      'ip': _f['ip'],
      'desde': _agora.subtract(Duration(hours: periodo.$3)).toIso8601String(),
      'apenasAdmin': _f['apenasAdmin'] == 'sim',
      'apenasFalhas': _f['apenasFalhas'] == 'sim',
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lista != null) return;
    final s = AppScope.of(context);
    _lista = ListaAdminController<EventoDeAuditoria>(
      buscar: s.admin.auditoria,
      ler: paginaDeAuditoria,
      filtros: _filtrosDaApi(),
    );
    _resumo = ConsultaAdmin<ResumoDaAuditoria>(
      buscar: s.admin.auditoriaResumo,
      ler: ResumoDaAuditoria.fromJson,
      mensagemDeErro: 'Não foi possível ler o resumo da auditoria.',
    );
    _exportacao = ExportacaoAdmin(
      api: s.admin,
      compartilhador: s.compartilhador,
      recurso: 'auditoria',
      nomeBase: 'auditoria',
      agora: widget.agora,
    );
    unawaited(_lista!.carregar());
    unawaited(_resumo!.carregar());
  }

  @override
  void dispose() {
    _lista?.dispose();
    _resumo?.dispose();
    _exportacao?.dispose();
    super.dispose();
  }

  void _aplicar() => unawaited(_lista!.aplicar(_filtrosDaApi()));

  Future<void> _filtrar() async {
    final r = await mostrarFiltrosAdmin(
      context,
      titulo: 'Filtrar a trilha',
      atuais: _f,
      itens: [
        GrupoDeFiltro('periodo', 'Período', [
          for (final p in periodosDeAuditoria) (p.$1, p.$2),
        ], padrao: '24h'),
        EscolhasDeFiltro('acoes', 'Ação', [
          for (final a in acoesDeAuditoria) (a, a),
        ]),
        const CampoDeFiltro(
          'entidade',
          'Entidade',
          dica: 'usuario, pagamento…',
        ),
        const CampoDeFiltro('ator', 'Ator', dica: 'nome ou e-mail'),
        const CampoDeFiltro('ip', 'IP', dica: '177.1'),
        const InterruptorDeFiltro('apenasAdmin', 'Só ações de administrador'),
        const InterruptorDeFiltro('apenasFalhas', 'Só falhas de segurança'),
      ],
    );
    if (r == null || !mounted) return;
    setState(() => _f = r);
    _aplicar();
  }

  Future<void> _exportar() async {
    setState(() => _erroDeExportacao = null);
    final deu = await _exportacao!.exportar(_filtrosDaApi());
    if (!mounted) return;
    if (deu) {
      // A exportação entrou na trilha: lê de novo para ela aparecer.
      unawaited(_lista!.carregar(silencioso: true));
      return;
    }
    setState(
      () =>
          _erroDeExportacao = _exportacao!.erro ?? 'Não foi possível exportar.',
    );
  }

  bool get _filtrosLigados =>
      _f['periodo'] != '24h' ||
      [
        'acoes',
        'entidade',
        'ator',
        'ip',
        'apenasAdmin',
        'apenasFalhas',
      ].any((k) => (_f[k] ?? '').isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final l = _lista!;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JNavBar(back: 'Mais'),
            Expanded(
              child: ListaPaginada<EventoDeAuditoria>(
                controller: l,
                vazioTitulo: 'Nenhum evento',
                vazioTexto: 'Nenhum evento com esses filtros.',
                vazioIcone: Icons.fact_check_rounded,
                cabecalho: _cabecalho(l),
                itemBuilder: (context, e) => _CartaoDoEvento(
                  evento: e,
                  aoTocar: () => unawaited(_detalhar(context, e)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _cabecalho(ListaAdminController<EventoDeAuditoria> l) {
    return [
      const JLargeTitle(
        'Auditoria',
        subtitle: 'Quem fez o quê, de onde e quando',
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
          final r = _resumo!.dados;
          // Sem acesso, nenhum número do painel fica na tela.
          if (r == null || l.semAcesso) return const SizedBox.shrink();
          final p = context.j;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TituloDeBloco(
                'Eventos por hora',
                nota: 'últimas 24 h · em destaque, falhas',
              ),
              CartaoAdmin(
                child: HistogramaPorHora(
                  total: r.eventosPorHora,
                  destaque: r.falhasPorHora,
                  horas: r.horas,
                  cor: p.tint,
                  rotulo:
                      'Eventos de auditoria por hora nas últimas 24 horas; em '
                      'destaque, as falhas de segurança',
                ),
              ),
              GradeDeContadores(
                contadores: [
                  ContadorAdmin(
                    rotulo: 'Eventos nas últimas 24 h',
                    valor: numeroBr(r.eventos),
                  ),
                  ContadorAdmin(
                    rotulo: 'Falhas de segurança (login)',
                    valor: numeroBr(r.falhasDeSeguranca),
                    tom: r.falhasDeSeguranca > 0 ? JTone.bad : JTone.neutral,
                  ),
                  ContadorAdmin(
                    rotulo: 'Ações de administrador',
                    valor: numeroBr(r.acoesDeAdministrador),
                  ),
                ],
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

  Future<void> _detalhar(BuildContext context, EventoDeAuditoria e) {
    return mostrarDetalheEmFolha(
      context,
      titulo: '${e.acao} · ${e.entidade}',
      subtitulo: dataHora(e.em),
      corpo: [
        SecaoView(
          SecaoAdmin(
            'Evento selecionado',
            subtitulo: e.alvo,
            etiqueta: EtiquetaAdmin(e.acao, tomDaAcao(e.acao, falha: e.falha)),
            campos: [
              CampoAdmin(
                'Ator',
                e.usuario == null
                    ? 'anônimo'
                    : '${e.usuario!.nome}'
                          '${e.usuarioEmail == null ? '' : ' (${e.usuarioEmail})'}',
                link: e.usuario == null
                    ? null
                    : LinkAdmin(DestinoDoLink.conta, e.usuario!.id),
              ),
              campo('IP', e.ip),
              campo('Navegador', e.navegador),
              campo('Registro', 'log_auditoria #${e.id}'),
            ],
          ),
          aoAbrirLink: (l) {
            Navigator.of(context).pop();
            abrirLinkAdmin(context, l);
          },
        ),
        const TituloDeBloco('O que mudou'),
        CartaoAdmin(child: DiffView(e.diff)),
      ],
    );
  }
}

class _CartaoDoEvento extends StatelessWidget {
  const _CartaoDoEvento({required this.evento, required this.aoTocar});

  final EventoDeAuditoria evento;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final e = evento;
    return CartaoDeItem(
      rotulo: '${e.acao} ${e.alvo}',
      alerta: e.falha,
      aoTocar: aoTocar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: LinhaDeCartao(dataHora(e.em), topo: 0)),
              const SizedBox(width: 8),
              SeloAdmin(
                EtiquetaAdmin(e.acao, tomDaAcao(e.acao, falha: e.falha)),
              ),
            ],
          ),
          LinhaDeCartao(e.usuario?.nome ?? 'anônimo', forte: true),
          LinhaDeCartao(e.alvo),
          LinhaDeCartao(e.resumo, maxLinhas: 2),
          if (e.ip != null) LinhaDeCartao('IP ${e.ip}'),
        ],
      ),
    );
  }
}
