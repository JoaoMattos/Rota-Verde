import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../shell/models/modos.dart';
import '../data/dados.dart';
import '../data/logs.dart';
import '../data/pagina.dart';
import '../data/pedidos.dart';
import '../data/secao.dart';
import 'atualizacao_automatica.dart';
import 'consulta_admin.dart';
import 'exportacao_admin.dart';
import 'link_admin.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/folha_de_filtros.dart';
import 'widgets/lista_paginada.dart';

/// As modalidades de transporte, para o filtro.
const opcoesDeLogistica = [
  ('', 'Qualquer'),
  ('retirada', 'Retirada pelo comprador'),
  ('entrega_gerador', 'Vendedor entrega'),
  ('terceirizada', 'Transportadora'),
];

/// Os períodos de início, para o filtro de pedidos e anúncios.
List<(String, String)> get opcoesDePeriodo => [
  for (final p in periodosDeLog) (p.chave, p.rotulo),
];

/// A aba Pedidos (tela 13.2): cada compra da plataforma, numerada, com status,
/// partes, valores, pagamento e documentos. Filtra por status, transporte,
/// período e texto, sincroniza com o servidor e exporta o CSV pela folha de
/// compartilhamento. Atualiza sozinha a cada 30 s com a aba à vista.
class PedidosScreen extends StatefulWidget {
  const PedidosScreen({
    super.key,
    this.atualizarACada = const Duration(seconds: 30),
    this.agora,
  });

  /// De quanto em quanto tempo a aba lê de novo; `null` desliga (testes).
  final Duration? atualizarACada;

  /// O relógio, para o período do filtro; os testes fixam um.
  final DateTime Function()? agora;

  @override
  State<PedidosScreen> createState() => _PedidosScreenState();
}

class _PedidosScreenState extends State<PedidosScreen>
    with AtualizacaoAutomatica<PedidosScreen> {
  ListaAdminController<PedidoResumo>? _c;
  ExportacaoAdmin? _exportacao;
  final _busca = TextEditingController();
  String _status = '';
  Map<String, String> _extras = {'logistica': '', 'periodo': '90d'};
  bool _sincronizando = false;
  ({bool erro, String texto})? _aviso;

  @override
  Duration? get intervaloDeAtualizacao => widget.atualizarACada;

  @override
  AbaId? get abaDaTela => AbaId.pedidos;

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
      _extras['periodo'] ?? '90d',
    ).desde(_agora)?.toIso8601String(),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final servicos = AppScope.of(context);
    _c = ListaAdminController<PedidoResumo>(
      buscar: servicos.admin.pedidos,
      ler: (j) => PaginaAdmin.fromJson(j, PedidoResumo.fromJson),
      filtros: _filtrosDaApi(),
    );
    _exportacao = ExportacaoAdmin(
      api: servicos.admin,
      compartilhador: servicos.compartilhador,
      recurso: 'pedidos',
      nomeBase: 'pedidos',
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
      titulo: 'Filtrar pedidos',
      atuais: _extras,
      itens: [
        const GrupoDeFiltro('logistica', 'Transporte', opcoesDeLogistica),
        GrupoDeFiltro(
          'periodo',
          'Início do pedido',
          opcoesDePeriodo,
          padrao: '90d',
        ),
      ],
    );
    if (r == null || !mounted) return;
    setState(() => _extras = r);
    _aplicar();
  }

  Future<void> _sincronizar() async {
    if (_sincronizando) return;
    setState(() {
      _sincronizando = true;
      _aviso = null;
    });
    try {
      final r = ResultadoDaSincronizacao.fromJson(
        await AppScope.of(context).admin.sincronizarPedidos(),
      );
      if (!mounted) return;
      setState(() => _aviso = (erro: !r.ativo, texto: r.mensagem));
      unawaited(_c!.carregar(silencioso: true));
    } on Object catch (e) {
      if (!mounted) return;
      setState(
        () => _aviso = (
          erro: true,
          texto: e is ApiException && e.message.isNotEmpty
              ? e.message
              : 'Não foi possível sincronizar.',
        ),
      );
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  Future<void> _exportar() async {
    setState(() => _aviso = null);
    final deu = await _exportacao!.exportar(_filtrosDaApi());
    if (!mounted || deu) return;
    setState(() {
      _aviso = (
        erro: true,
        texto: _exportacao!.erro ?? 'Não foi possível exportar.',
      );
    });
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
          child: ListaPaginada<PedidoResumo>(
            controller: c,
            vazioTitulo: 'Nenhum pedido',
            vazioTexto: 'Nenhum pedido com esses filtros.',
            vazioIcone: Icons.receipt_long_rounded,
            tituloIndisponivel: 'Rastreio de pedidos ainda não ativo',
            cabecalho: _cabecalho(c),
            itemBuilder: (context, p) => _CartaoDoPedido(pedido: p),
          ),
        ),
      ),
    );
  }

  List<Widget> _cabecalho(ListaAdminController<PedidoResumo> c) {
    final extrasLigados =
        (_extras['logistica'] ?? '').isNotEmpty ||
        (_extras['periodo'] ?? '90d') != '90d';
    return [
      const SizedBox(height: 8),
      const JLargeTitle(
        'Pedidos',
        subtitle: 'Cada compra, numerada e rastreável',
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
            JButton(
              'Sincronizar',
              icon: Icons.sync_rounded,
              kind: JButtonKind.alt,
              size: JButtonSize.small,
              block: false,
              loading: _sincronizando,
              onPressed: () => unawaited(_sincronizar()),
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
      if (_aviso != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: JBanner(
            tone: _aviso!.erro ? JTone.bad : JTone.ok,
            title: _aviso!.erro ? 'Não deu certo' : 'Pronto',
            text: _aviso!.texto,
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
                for (final e in statusDoPedido.entries)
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
        dica: 'Nº PED, nome, e-mail, material ou endereço',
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

class _CartaoDoPedido extends StatelessWidget {
  const _CartaoDoPedido({required this.pedido});

  final PedidoResumo pedido;

  @override
  Widget build(BuildContext context) {
    final p = pedido;
    final pagamento = p.pagamento;
    return CartaoDeItem(
      rotulo: 'Pedido ${p.numero}',
      aoTocar: () =>
          abrirLinkAdmin(context, LinkAdmin(DestinoDoLink.pedido, p.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: LinhaDeCartao(p.numero, forte: true, topo: 0)),
              const SizedBox(width: 8),
              SeloAdmin(etiquetaDoPedido(p.status)),
            ],
          ),
          LinhaDeCartao(p.materiais ?? 'sem material', forte: true),
          LinhaDeCartao(
            '${p.comprador?.nome ?? '?'} compra de ${p.vendedor?.nome ?? '?'}',
          ),
          LinhaDeCartao(
            'Material ${reais(p.valorMaterial)}'
            '${p.frete == null ? '' : ' · frete ${reais(p.frete)}'}'
            '${p.logistica == null ? '' : ' · ${modalidades[p.logistica] ?? p.logistica}'}',
          ),
          if (pagamento != null)
            LinhaDeCartao(
              'Pagamento ${rotuloDoPagamento(pagamento.situacao).toLowerCase()}'
              ' · ${rotuloDoMeio(pagamento.meio)} · ${reais(pagamento.valor)}',
              tom:
                  pagamento.situacao == 'recusado' ||
                      pagamento.situacao == 'estornado'
                  ? JTone.bad
                  : null,
            ),
          if (p.documentos.isNotEmpty)
            LinhaDeCartao(
              p.documentos.map((d) => '${d.sigla} ${d.situacao}').join(' · '),
            ),
          LinhaDeCartao(
            'Iniciado ${dataHora(p.iniciadoEm)}'
            '${p.motivoEncerramento == null ? '' : ' · ${p.motivoEncerramento}'}',
          ),
        ],
      ),
    );
  }
}
