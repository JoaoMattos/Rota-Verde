import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../data/anuncios.dart';
import '../data/dados.dart';
import '../data/logs.dart';
import '../data/pagina.dart';
import '../data/secao.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'exportacao_admin.dart';
import 'link_admin.dart';
import 'pedidos_screen.dart' show opcoesDeLogistica, opcoesDePeriodo;
import 'widgets/admin_widgets.dart';
import 'widgets/folha_de_filtros.dart';
import 'widgets/lista_paginada.dart';

/// Os anúncios (telas 13.5 e 13.6): todas as coletas da plataforma, com ou sem
/// compra, inclusive as excluídas, porque rastreabilidade que esconde o que foi
/// apagado não é rastreabilidade. Abre por "Mais", no painel de administração.
class AnunciosScreen extends StatefulWidget {
  const AnunciosScreen({
    super.key,
    this.atualizarACada = const Duration(seconds: 30),
    this.agora,
  });

  final Duration? atualizarACada;
  final DateTime Function()? agora;

  @override
  State<AnunciosScreen> createState() => _AnunciosScreenState();
}

class _AnunciosScreenState extends State<AnunciosScreen>
    with AtualizacaoAutomatica<AnunciosScreen> {
  ListaAdminController<AnuncioResumo>? _c;
  ExportacaoAdmin? _exportacao;
  final _busca = TextEditingController();
  String _status = '';
  Map<String, String> _extras = {'logistica': '', 'periodo': '30d'};
  String? _erroDeExportacao;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  bool get atualizacaoPausada => _c?.semAcesso ?? false;

  @override
  Future<void> aoAtualizar() => _c?.atualizarSeguro() ?? Future.value();

  DateTime get _agora => (widget.agora ?? DateTime.now)().toUtc();

  Map<String, Object?> _filtrosDaApi() => {
    'busca': _busca.text.trim(),
    'status': _status,
    'logistica': _extras['logistica'],
    'desde': periodoDeLogPorChave(
      _extras['periodo'] ?? '30d',
    ).desde(_agora)?.toIso8601String(),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final servicos = AppScope.of(context);
    _c = ListaAdminController<AnuncioResumo>(
      buscar: servicos.admin.anuncios,
      ler: (j) => PaginaAdmin.fromJson(j, AnuncioResumo.fromJson),
      filtros: _filtrosDaApi(),
    );
    _exportacao = ExportacaoAdmin(
      api: servicos.admin,
      compartilhador: servicos.compartilhador,
      recurso: 'anuncios',
      nomeBase: 'anuncios',
      agora: widget.agora,
    );
    iniciarAtualizacao();
  }

  @override
  void dispose() {
    _c?.dispose();
    _exportacao?.dispose();
    _busca.dispose();
    super.dispose();
  }

  void _aplicar() => unawaited(_c!.aplicar(_filtrosDaApi()));

  Future<void> _filtrar() async {
    final r = await mostrarFiltrosAdmin(
      context,
      titulo: 'Filtrar anúncios',
      atuais: _extras,
      itens: [
        const GrupoDeFiltro('logistica', 'Transporte', opcoesDeLogistica),
        GrupoDeFiltro('periodo', 'Criado', opcoesDePeriodo, padrao: '30d'),
      ],
    );
    if (r == null || !mounted) return;
    setState(() => _extras = r);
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
            const JNavBar(back: 'Mais'),
            Expanded(
              child: ListaPaginada<AnuncioResumo>(
                controller: c,
                vazioTitulo: 'Nenhum anúncio',
                vazioTexto: 'Nenhum anúncio com esses filtros.',
                vazioIcone: Icons.sell_rounded,
                tituloIndisponivel: 'Registro indisponível',
                cabecalho: _cabecalho(c),
                itemBuilder: (context, a) => _CartaoDoAnuncio(anuncio: a),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _cabecalho(ListaAdminController<AnuncioResumo> c) {
    final extrasLigados =
        (_extras['logistica'] ?? '').isNotEmpty ||
        (_extras['periodo'] ?? '30d') != '30d';
    return [
      const JLargeTitle(
        'Anúncios',
        subtitle: 'Todas as coletas, com ou sem compra',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => IndicadorAoVivo(
                atualizadoEm: c.atualizadoEm,
                falhou: c.erroDaAtualizacao != null,
                aCada: widget.atualizarACada,
              ),
            ),
            ListenableBuilder(
              listenable: _exportacao!,
              builder: (context, _) => JButton(
                'Exportar CSV',
                icon: Icons.ios_share_rounded,
                kind: JButtonKind.alt,
                size: JButtonSize.small,
                block: false,
                loading: _exportacao!.exportando,
                onPressed: () => unawaited(_exportar()),
              ),
            ),
          ],
        ),
      ),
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
        listenable: c,
        builder: (context, _) {
          final total = c.fichas.values.fold<int>(0, (s, n) => s + n);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FichasDeFiltro(
              fichas: [
                FichaAdmin('', 'Todos', c.fichas.isEmpty ? null : total),
                for (final e in statusDeColeta.entries)
                  FichaAdmin(
                    e.key,
                    e.value.$1,
                    c.fichas.isEmpty ? null : (c.fichas[e.key] ?? 0),
                  ),
              ],
              selecionada: _status,
              aoEscolher: (k) {
                setState(() => _status = k == _status ? '' : k);
                _aplicar();
              },
            ),
          );
        },
      ),
      CampoDeBuscaAdmin(
        controller: _busca,
        dica: 'Nº do anúncio, nome, e-mail, material ou endereço',
        aoBuscar: _aplicar,
        aoLimpar: _aplicar,
        acao: BotaoDeBarra(
          icone: Icons.tune_rounded,
          rotulo: 'Filtros',
          ligado: extrasLigados,
          aoTocar: () => unawaited(_filtrar()),
        ),
      ),
    ];
  }
}

class _CartaoDoAnuncio extends StatelessWidget {
  const _CartaoDoAnuncio({required this.anuncio});

  final AnuncioResumo anuncio;

  @override
  Widget build(BuildContext context) {
    final a = anuncio;
    final pagamento = a.pagamento;
    return CartaoDeItem(
      rotulo: 'Anúncio ${a.id}',
      alerta: a.excluida,
      aoTocar: () =>
          abrirLinkAdmin(context, LinkAdmin(DestinoDoLink.anuncio, a.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: LinhaDeCartao(
                  'Anúncio #${a.id}${a.excluida ? ' · excluído' : ''}',
                  forte: true,
                  topo: 0,
                  tom: a.excluida ? JTone.bad : null,
                ),
              ),
              const SizedBox(width: 8),
              SeloAdmin(etiquetaDaColeta(a.status)),
            ],
          ),
          LinhaDeCartao(
            '${a.materiais ?? 'sem material'}'
            '${a.pesoKg == null ? '' : ' · ${numeroBr(a.pesoKg)} kg'}',
            forte: true,
          ),
          LinhaDeCartao(
            'Vendedor ${a.vendedor?.nome ?? '?'} · '
            '${a.comprador == null ? 'ainda sem comprador' : 'comprador ${a.comprador!.nome}'}',
          ),
          LinhaDeCartao(
            'Valor ${reais(a.valor)}'
            '${a.frete == null ? '' : ' · frete ${reais(a.frete)}'}'
            '${a.logistica == null ? '' : ' · ${modalidades[a.logistica] ?? a.logistica}'}',
          ),
          if (pagamento != null)
            LinhaDeCartao(
              'Pagamento ${rotuloDoPagamento(pagamento.situacao).toLowerCase()}'
              ' · ${rotuloDoMeio(pagamento.meio)}',
            ),
          if (a.documentos.isNotEmpty)
            LinhaDeCartao(
              a.documentos.map((d) => '${d.sigla} ${d.situacao}').join(' · '),
            ),
          LinhaDeCartao(
            '${contagemDe(a.propostas, 'proposta', 'propostas')} · '
            '${contagemDe(a.mensagens, 'mensagem', 'mensagens')} · '
            'criado ${dataHora(a.criadoEm)}',
          ),
        ],
      ),
    );
  }
}
