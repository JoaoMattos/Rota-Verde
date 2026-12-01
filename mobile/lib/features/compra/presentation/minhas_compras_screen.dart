import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../mapa/data/oferta.dart';
import '../../shell/models/modos.dart';
import '../../shell/widgets/navegacao_do_shell.dart';
import '../data/etapa_compra.dart';
import '../data/proposta.dart';
import 'compra_acoes.dart';
import 'compra_detalhe_sheet.dart';
import 'compra_sheets.dart';
import 'minhas_compras_controller.dart';
import 'negociacao_sheet.dart';

/// A aba Comprar (módulo 5): o que a pessoa comprou e propôs. Cada card diz em
/// que etapa está a compra e oferece a ação daquele momento (escolher data,
/// escolher como o material chega, pagar).
///
/// A lista se atualiza sozinha a cada [atualizarACada] (20 s, como na web) e
/// puxando para baixo; a atualização automática não troca a lista por
/// "carregando".
class MinhasComprasScreen extends StatefulWidget {
  const MinhasComprasScreen({
    super.key,
    required this.usuario,
    this.atualizarACada = const Duration(seconds: 20),
  });

  final User usuario;

  /// Intervalo da atualização automática; `null` desliga (testes).
  final Duration? atualizarACada;

  @override
  State<MinhasComprasScreen> createState() => _MinhasComprasScreenState();
}

class _MinhasComprasScreenState extends State<MinhasComprasScreen> {
  MinhasComprasController? _c;
  Timer? _timer;
  int _aba = 0;
  NavegacaoDoShell? _shell;
  int _seloPublicado = 0;
  bool _ativa = true;

  /// Publica no ícone da aba quantas compras pedem uma ação da pessoa.
  void _publicarSelo() {
    final n = _c!.pedemAcao;
    if (n == _seloPublicado) return;
    _seloPublicado = n;
    _shell?.definirSelo(AbaId.comprar, n);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = NavegacaoDoShell.maybeOf(context);
    final ativa = _shell?.estaAtiva(AbaId.comprar) ?? true;
    final voltou = ativa && !_ativa;
    _ativa = ativa;
    if (_c != null) {
      // Voltou para esta aba (comprou no Mapa, talvez): lê de novo.
      if (voltou) unawaited(_atualizar());
      return;
    }
    final s = AppScope.of(context);
    _c = MinhasComprasController(
      usuarioId: widget.usuario.id,
      coletas: s.coletas,
      compras: s.compras,
      pagamentos: s.pagamentos,
    )..addListener(_publicarSelo);
    unawaited(_c!.carregar());
    unawaited(_c!.carregarPropostas());
    final intervalo = widget.atualizarACada;
    if (intervalo != null) {
      _timer = Timer.periodic(intervalo, (_) {
        // A aba escondida (outra aba da barra) não precisa buscar nada.
        if (!mounted || !_ativa) return;
        unawaited(_c!.carregar(silencioso: true));
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.dispose();
    super.dispose();
  }

  void _verOMapa() => NavegacaoDoShell.maybeOf(context)?.irPara(AbaId.mapa);

  Future<void> _atualizar() async {
    await Future.wait([
      _c!.carregar(silencioso: true),
      _c!.carregarPropostas(),
    ]);
  }

  Future<void> _abrir(Oferta o) async {
    final mudou = await mostrarDetalheDaCompra(
      context,
      oferta: o,
      cobranca: _c!.cobrancaDe(o.id),
      aoVerOMapa: NavegacaoDoShell.maybeOf(context) == null ? null : _verOMapa,
      usuarioId: widget.usuario.id,
      ondeEstou: _ondeEstou(widget.usuario),
    );
    if (mudou && mounted) await _c!.carregar(silencioso: true);
  }

  /// O endereço do cadastro do comprador, que é o destino do frete.
  ({double latitude, double longitude})? _ondeEstou(User u) {
    final lat = u.latitude;
    final lng = u.longitude;
    if (lat == null || lng == null) return null;
    return (latitude: lat, longitude: lng);
  }

  Future<void> _novaRodada(Proposta p) async {
    final enviou = await mostrarNovaRodada(
      context,
      coletaId: p.coletaId,
      titulo: p.titulo,
      negociacaoPaiId: p.id,
      anunciadoCentavos: p.anunciadoCentavos,
    );
    if (enviou && mounted) await _c!.carregarPropostas();
  }

  /// A negociação de uma proposta (RF23). Aceitar a contraproposta leva à
  /// etapa seguinte, como quando o vendedor aceita uma proposta: a lista de
  /// compras volta e a escolha da data abre sozinha.
  Future<void> _abrirNegociacao(Proposta p) async {
    final c = _c!;
    final r = await mostrarNegociacao(context, controller: c, proposta: p);
    if (!mounted) return;
    switch (r) {
      case RespostaDaNegociacao.aceitou:
        showJToast(
          context,
          title: 'Contraproposta aceita',
          text: 'Agora escolha a data da coleta.',
        );
        setState(() => _aba = 0);
        final compra = c.compraDa(p.coletaId);
        if (compra != null &&
            etapaDaCompra(compra) == EtapaCompra.escolherData) {
          await _agir(compra);
        }
      case RespostaDaNegociacao.respondeu:
        await c.carregarPropostas();
      case RespostaDaNegociacao.nada:
        break;
    }
  }

  Future<void> _agir(Oferta o) async {
    final mudou = await agirNaEtapa(context, o);
    if (mudou && mounted) await _c!.carregar(silencioso: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = _c!;
    return ColoredBox(
      color: p.bg,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final emAberto = c.propostasEmAberto;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const JLargeTitle('Comprar'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: JSegmented(
                    labels: [
                      'Compras',
                      emAberto > 0
                          ? 'Propostas enviadas · $emAberto'
                          : 'Propostas enviadas',
                    ],
                    index: _aba,
                    onChanged: (i) => setState(() => _aba = i),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(child: _aba == 0 ? _compras(c) : _propostas(c)),
              ],
            );
          },
        ),
      ),
    );
  }

  EdgeInsets get _margemDaLista => EdgeInsets.only(
    top: 8,
    bottom: MediaQuery.paddingOf(context).bottom + 16,
  );

  Widget _atualizavel(Widget lista) {
    final p = context.j;
    return RefreshIndicator(
      color: p.tint,
      backgroundColor: p.card,
      onRefresh: _atualizar,
      child: lista,
    );
  }

  Widget _compras(MinhasComprasController c) {
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Carregando as compras…');
      case EstadoDaLista.erro:
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            JEmpty(
              icon: Icons.cloud_off_rounded,
              title: 'Não foi possível carregar',
              text: c.erro ?? 'Tente novamente.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
          ],
        );
      case EstadoDaLista.pronto:
        break;
    }
    if (c.todas.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            JEmpty(
              icon: Icons.shopping_bag_rounded,
              title: 'Nenhuma compra encontrada',
              text: 'Acesse o mapa para comprar resíduos disponíveis.',
              action: NavegacaoDoShell.maybeOf(context) == null
                  ? null
                  : 'Ver o mapa',
              onAction: _verOMapa,
            ),
          ],
        ),
      );
    }
    final visiveis = c.visiveis;
    return _atualizavel(
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _margemDaLista,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final f in FiltroDeCompras.values) ...[
                  JChip(
                    f.rotulo,
                    selected: c.filtro == f,
                    onTap: () => c.escolherFiltro(f),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (visiveis.isEmpty)
            const JEmpty(
              icon: Icons.filter_list_off_rounded,
              title: 'Nenhuma compra neste filtro',
              text: 'Escolha "Todas" para ver as outras compras.',
            ),
          for (final o in visiveis)
            _CartaoDeCompra(
              oferta: o,
              pago: c.pago(o),
              pedeAcao: c.pedeAcao(o),
              aoAbrir: () => unawaited(_abrir(o)),
              aoAgir: () => unawaited(_agir(o)),
            ),
        ],
      ),
    );
  }

  Widget _propostas(MinhasComprasController c) {
    if (!c.propostasCarregadas && c.erroPropostas == null) {
      return const JLoading(label: 'Carregando as propostas…');
    }
    if (!c.propostasCarregadas) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          JEmpty(
            icon: Icons.cloud_off_rounded,
            title: 'Não foi possível carregar',
            text: c.erroPropostas!,
            action: 'Tentar de novo',
            onAction: () => unawaited(c.carregarPropostas()),
          ),
        ],
      );
    }
    if (c.propostas.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            JEmpty(
              icon: Icons.request_quote_rounded,
              title: 'Nenhuma proposta enviada',
              text: 'As propostas que você fizer no mapa aparecem aqui.',
            ),
          ],
        ),
      );
    }
    return _atualizavel(
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _margemDaLista,
        children: [
          for (final pr in c.propostas)
            _CartaoDeProposta(
              pr,
              agora: c.agora,
              aoAbrir: () => unawaited(_abrirNegociacao(pr)),
              aoNovaRodada: () => unawaited(_novaRodada(pr)),
            ),
        ],
      ),
    );
  }
}

/// O card de uma compra: etapa, vendedor, o que acontece agora e o preço do
/// lote. Pedindo ação, traz o botão daquele momento.
class _CartaoDeCompra extends StatelessWidget {
  const _CartaoDeCompra({
    required this.oferta,
    required this.pago,
    required this.pedeAcao,
    required this.aoAbrir,
    required this.aoAgir,
  });

  final Oferta oferta;
  final bool pago;
  final bool pedeAcao;
  final VoidCallback aoAbrir;
  final VoidCallback aoAgir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final etapa = etapaDaCompra(oferta);
    final emCustodia = etapa == EtapaCompra.pagamento && pago;
    final tom = emCustodia ? JTone.ok : etapa.tom;
    final cores = coresDoTom(p, tom);
    final acao = pedeAcao ? etapa.acao : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel:
            '${oferta.titulo}, ${emCustodia ? 'Em custódia' : etapa.rotulo}',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  JTile(
                    icon: iconeDaEtapa(etapa, pago: emCustodia),
                    background: cores.fundo,
                    foreground: cores.texto,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          oferta.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          oferta.geradorNome +
                              (oferta.lugar.isEmpty
                                  ? ''
                                  : ' · ${oferta.lugar}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  if (oferta.precoCentavos != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          brl(oferta.precoCentavos!),
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          'valor do lote',
                          style: AppTypography.pill.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: JPill(
                  emCustodia ? 'Em custódia' : etapa.rotulo,
                  tone: tom,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                emCustodia
                    ? 'Pago e em custódia. Aguardando o transporte.'
                    : situacaoDaCompra(oferta),
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
              if (acao != null) ...[
                const SizedBox(height: 12),
                // A confirmação do recebimento pode estar guardada na fila
                // (o botão diz isso e abre o detalhe), e pagar precisa do
                // servidor: sem conexão, o botão fica desligado e diz por quê.
                ListenableBuilder(
                  listenable: Listenable.merge([
                    AppScope.of(context).fila,
                    AppScope.of(context).conexao,
                  ]),
                  builder: (context, _) {
                    final servicos = AppScope.of(context);
                    final naFila =
                        etapa == EtapaCompra.aCaminho &&
                        servicos.fila.temPendente(
                          oferta.id,
                          TipoDeAcao.confirmarRecebimento,
                        );
                    final semConexao =
                        etapa == EtapaCompra.pagamento &&
                        servicos.conexao.semConexao;
                    return JButton(
                      semConexao
                          ? 'Pagar precisa de conexão'
                          : naFila
                          ? 'Confirmação na fila'
                          : acao,
                      size: JButtonSize.medium,
                      icon: semConexao
                          ? Icons.cloud_off_rounded
                          : naFila
                          ? Icons.cloud_upload_rounded
                          : null,
                      onPressed: semConexao
                          ? null
                          : (naFila ? aoAbrir : aoAgir),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// O card de uma proposta enviada (tela 5.3). Com a contraproposta do vendedor
/// (RF23), mostra o valor dele e, se ainda espera a pessoa, o botão de
/// responder; tocar no card abre a negociação, com o histórico das rodadas.
class _CartaoDeProposta extends StatelessWidget {
  const _CartaoDeProposta(
    this.proposta, {
    required this.agora,
    required this.aoAbrir,
    required this.aoNovaRodada,
  });

  final Proposta proposta;
  final DateTime agora;
  final VoidCallback aoAbrir;
  final VoidCallback aoNovaRodada;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final pr = proposta;
    final contra = pr.contraproposta;
    final responder = pr.contrapropostaAberta(agora);
    final prazo = contra?.expiraEm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: 'Proposta para ${pr.titulo}, ${pr.status.rotulo}',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  JThumb(
                    icon: pr.categoria.icone,
                    kind: pr.categoria.tipo,
                    small: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pr.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          pr.vendedor +
                              (pr.quantidade == null
                                  ? ''
                                  : ' · ${pr.quantidade}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  JPill(pr.status.rotulo, tone: pr.status.tom),
                ],
              ),
              const SizedBox(height: 10),
              _Linha('Você propôs', brl(pr.valorCentavos), forte: true),
              if (pr.anunciadoCentavos != null)
                _Linha('Anunciado', brl(pr.anunciadoCentavos!)),
              if (pr.rodada > 1)
                _Linha('Rodada', '${pr.rodada} de ${pr.maxRodadas}'),
              if (contra != null) ...[
                _Linha(
                  'O vendedor sugeriu',
                  brl(contra.valorCentavos),
                  forte: true,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    responder && prazo != null
                        ? 'O vendedor sugeriu outro valor. Responda até '
                              '${diaCurto(prazo)} às '
                              '${hora(prazo.hour, prazo.minute)}.'
                        : situacaoDaProposta(pr, agora),
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ),
                if (responder) ...[
                  const SizedBox(height: 10),
                  JButton(
                    'Responder ao vendedor',
                    size: JButtonSize.medium,
                    onPressed: aoAbrir,
                  ),
                ],
              ] else if (pr.status == StatusProposta.contraProposta)
                // A lista de antes, sem a contraproposta dentro: só o aviso.
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'O vendedor sugeriu outro valor.',
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ),
              if (pr.podeNovaRodada) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'O vendedor recusou este valor. Você pode propor outro.',
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ),
                const SizedBox(height: 10),
                JButton(
                  'Enviar nova proposta',
                  kind: JButtonKind.tonal,
                  size: JButtonSize.medium,
                  onPressed: aoNovaRodada,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha(this.rotulo, this.valor, {this.forte = false});

  final String rotulo;
  final String valor;
  final bool forte;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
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
            style: AppTypography.bodyLarge.copyWith(
              color: p.fg,
              fontVariations: [FontVariation('wght', forte ? 600 : 400)],
            ),
          ),
        ],
      ),
    );
  }
}
