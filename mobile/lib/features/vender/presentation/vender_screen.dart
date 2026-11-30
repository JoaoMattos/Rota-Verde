import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/price.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/data/proposta.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../mapa/data/oferta.dart';
import '../../shell/models/modos.dart';
import '../../shell/widgets/navegacao_do_shell.dart';
import '../data/etapa_venda.dart';
import '../data/proposta_recebida.dart';
import 'cadastrar_residuo_screen.dart';
import 'coleta_vendedor_sheet.dart';
import 'minhas_coletas_controller.dart';
import 'proposta_recebida_sheet.dart';

/// A aba Vender: os anúncios do vendedor com o estado de cada um (tela 6.10) e
/// as propostas e compras que chegaram neles (tela 6.12).
///
/// Atualiza sozinha a cada [atualizarACada] e puxando para baixo, sem trocar a
/// lista por "carregando".
class VenderScreen extends StatefulWidget {
  const VenderScreen({
    super.key,
    required this.usuario,
    this.atualizarACada = const Duration(seconds: 20),
  });

  final User usuario;

  /// Intervalo da atualização automática; `null` desliga (testes).
  final Duration? atualizarACada;

  @override
  State<VenderScreen> createState() => _VenderScreenState();
}

class _VenderScreenState extends State<VenderScreen> {
  MinhasColetasController? _c;
  Timer? _timer;
  int _aba = 0;
  NavegacaoDoShell? _shell;
  int _seloPublicado = 0;
  bool _ativa = true;

  /// Publica no ícone da aba quantas coisas esperam o vendedor.
  void _publicarSelo() {
    final n = _c!.pedemAcao;
    if (n == _seloPublicado) return;
    _seloPublicado = n;
    _shell?.definirSelo(AbaId.vender, n);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = NavegacaoDoShell.maybeOf(context);
    final ativa = _shell?.estaAtiva(AbaId.vender) ?? true;
    final voltou = ativa && !_ativa;
    _ativa = ativa;
    if (_c != null) {
      // Voltou para esta aba (alguém comprou, talvez): lê de novo.
      if (voltou) unawaited(_atualizar());
      return;
    }
    final s = AppScope.of(context);
    _c = MinhasColetasController(
      usuarioId: widget.usuario.id,
      coletas: s.coletas,
      compras: s.compras,
      pagamentos: s.pagamentos,
      fila: s.fila,
    )..addListener(_publicarSelo);
    unawaited(_c!.carregar());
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

  Future<void> _atualizar() => _c!.carregar(silencioso: true);

  void _verPropostas() => setState(() => _aba = 1);

  /// Cadastra um resíduo; se publicou, a lista de coletas aparece já com ele.
  Future<void> _cadastrar() async {
    final publicou = await mostrarCadastroDeResiduo(
      context,
      usuario: widget.usuario,
    );
    if (!publicou || !mounted) return;
    setState(() => _aba = 0);
    await _c!.carregar(silencioso: true);
  }

  Future<void> _abrirColeta(Oferta o) async {
    final mudou = await mostrarColetaDoVendedor(
      context,
      controller: _c!,
      oferta: o,
      aoVerPropostas: _verPropostas,
    );
    if (mudou && mounted) await _c!.carregar(silencioso: true);
  }

  Future<void> _abrirProposta(PropostaRecebida pr) async {
    final decidiu = await mostrarPropostaRecebida(
      context,
      controller: _c!,
      proposta: pr,
      anunciadoCentavos: _c!.coletaPorId(pr.coletaId)?.precoCentavos,
    );
    if (decidiu && mounted) await _c!.carregar(silencioso: true);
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
            final n = c.propostasEmAberto.length + c.comprasAAceitar.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(child: JLargeTitle('Vender')),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: JCircleButton(
                        icon: Icons.add_rounded,
                        tooltip: 'Cadastrar resíduo',
                        size: 38,
                        onTap: () => unawaited(_cadastrar()),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: JSegmented(
                    labels: ['Coletas', n > 0 ? 'Propostas · $n' : 'Propostas'],
                    index: _aba,
                    onChanged: (i) => setState(() => _aba = i),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(child: _aba == 0 ? _coletas(c) : _propostas(c)),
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

  Widget _coletas(MinhasColetasController c) {
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Carregando as coletas…');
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
          children: const [
            JEmpty(
              icon: Icons.sell_rounded,
              title: 'Nenhuma coleta cadastrada',
              text:
                  'Os resíduos que você anunciar aparecem aqui, com o estado '
                  'de cada um.',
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
                for (final f in FiltroDeColetas.values) ...[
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
              title: 'Nenhuma coleta neste filtro',
              text: 'Escolha "Todas" para ver as outras coletas.',
            ),
          for (final o in visiveis)
            _CartaoDeColeta(
              oferta: o,
              etapa: c.etapa(o),
              situacao: situacaoDaVenda(
                o,
                propostasPendentes: c.pendentesDe(o.id),
                pago: c.pago(o),
              ),
              aoAbrir: () => unawaited(_abrirColeta(o)),
            ),
        ],
      ),
    );
  }

  Widget _propostas(MinhasColetasController c) {
    if (c.estado == EstadoDaLista.carregando) {
      return const JLoading(label: 'Carregando as propostas…');
    }
    if (!c.propostasCarregadas && c.erroPropostas != null) {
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
    final aguardando = c.comprasAAceitar;
    final emAberto = c.propostasEmAberto;
    final comOComprador = c.propostasAguardandoComprador;
    final andamento = c.vendasEmAndamento;
    final historico = c.propostasDoHistorico;
    if (aguardando.isEmpty &&
        emAberto.isEmpty &&
        comOComprador.isEmpty &&
        andamento.isEmpty &&
        historico.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            JEmpty(
              icon: Icons.request_quote_rounded,
              title: 'Nenhuma proposta recebida',
              text:
                  'As propostas e as compras dos seus anúncios aparecem aqui.',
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
          if (aguardando.isNotEmpty || emAberto.isNotEmpty) ...[
            const _Secao('Aguardando sua resposta'),
            for (final o in aguardando)
              _CartaoDeCompraAAceitar(
                oferta: o,
                situacao: situacaoDaVenda(o),
                aoAbrir: () => unawaited(_abrirColeta(o)),
              ),
            for (final pr in emAberto)
              _CartaoDeProposta(
                proposta: pr,
                anunciadoCentavos: c.coletaPorId(pr.coletaId)?.precoCentavos,
                estado: StatusProposta.pendente,
                agora: c.agora,
                aoAbrir: () => unawaited(_abrirProposta(pr)),
              ),
          ],
          // Contrapropostas do vendedor que o comprador ainda não respondeu
          // (RF29): não pedem nada do vendedor, mas a negociação segue.
          if (comOComprador.isNotEmpty) ...[
            const _Secao('Aguardando o comprador'),
            for (final pr in comOComprador)
              _CartaoDeProposta(
                proposta: pr,
                anunciadoCentavos: c.coletaPorId(pr.coletaId)?.precoCentavos,
                estado: pr.estadoEm(c.agora),
                agora: c.agora,
                aoAbrir: () => unawaited(_abrirProposta(pr)),
              ),
          ],
          if (andamento.isNotEmpty) ...[
            const _Secao('Em andamento'),
            for (final o in andamento)
              _CartaoDeColeta(
                oferta: o,
                etapa: c.etapa(o),
                situacao: situacaoDaVenda(o, pago: c.pago(o)),
                aoAbrir: () => unawaited(_abrirColeta(o)),
              ),
          ],
          if (historico.isNotEmpty) ...[
            const _Secao('Histórico'),
            for (final pr in historico)
              _CartaoDeProposta(
                proposta: pr,
                anunciadoCentavos: c.coletaPorId(pr.coletaId)?.precoCentavos,
                estado: pr.estadoEm(c.agora),
                agora: c.agora,
                aoAbrir: () => unawaited(_abrirProposta(pr)),
              ),
          ],
        ],
      ),
    );
  }
}

class _Secao extends StatelessWidget {
  const _Secao(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
    child: Text(
      texto.toUpperCase(),
      style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
    ),
  );
}

/// O card de um anúncio: o material, a etapa, o que acontece agora e o preço do
/// lote com o valor por quilo estimado ao lado.
class _CartaoDeColeta extends StatelessWidget {
  const _CartaoDeColeta({
    required this.oferta,
    required this.etapa,
    required this.situacao,
    required this.aoAbrir,
  });

  final Oferta oferta;
  final EtapaDaVenda etapa;
  final String situacao;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final preco = oferta.precoCentavos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: '${oferta.titulo}, ${etapa.rotulo}',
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
                    icon: oferta.categoriaPrincipal.icone,
                    kind: oferta.categoriaPrincipal.tipo,
                    small: true,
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
                          [
                            if (oferta.quantidade != null) oferta.quantidade!,
                            if (oferta.regiao.isNotEmpty) oferta.regiao,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (preco != null)
                    PrecoNaLinha(
                      centavos: preco,
                      comCentavos: true,
                      porKg: oferta.textoPorKg,
                    )
                  else
                    Text(
                      'A negociar',
                      style: AppTypography.bodySmall.copyWith(color: p.fg2),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: JPill(etapa.rotulo, tone: etapa.tom),
              ),
              const SizedBox(height: 6),
              Text(
                situacao,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
              if (etapa.acao != null) ...[
                const SizedBox(height: 12),
                // O início da entrega pode estar guardado na fila (sem
                // conexão): o botão diz isso.
                ListenableBuilder(
                  listenable: AppScope.of(context).fila,
                  builder: (context, _) {
                    final naFila =
                        etapa == EtapaDaVenda.iniciarEntrega &&
                        AppScope.of(
                          context,
                        ).fila.temPendente(oferta.id, TipoDeAcao.iniciarViagem);
                    return JButton(
                      naFila ? 'Início na fila' : etapa.acao!,
                      size: JButtonSize.medium,
                      icon: naFila ? Icons.cloud_upload_rounded : null,
                      onPressed: aoAbrir,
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

/// Uma compra que escolheu data e hora e espera o aceite do vendedor (48 h).
class _CartaoDeCompraAAceitar extends StatelessWidget {
  const _CartaoDeCompraAAceitar({
    required this.oferta,
    required this.situacao,
    required this.aoAbrir,
  });

  final Oferta oferta;
  final String situacao;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cores = coresDoTom(p, EtapaDaVenda.aceitarCompra.tom);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: 'Compra a aceitar, ${oferta.titulo}',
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
                    icon: EtapaDaVenda.aceitarCompra.icone,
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
                          'Compra a aceitar',
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  if (oferta.precoCentavos != null)
                    Text(
                      brl(oferta.precoCentavos!),
                      style: AppTypography.callout.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                situacao,
                style: AppTypography.bodyMedium.copyWith(color: p.fg2),
              ),
              const SizedBox(height: 12),
              JButton(
                'Responder à compra',
                size: JButtonSize.medium,
                onPressed: aoAbrir,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uma proposta de preço recebida: quem propôs, o valor e o estado. Com a
/// contraproposta do vendedor (RF29), o valor que ele sugeriu e em que pé ela
/// está ("Você sugeriu R$ 900,00 · Aguardando o comprador").
class _CartaoDeProposta extends StatelessWidget {
  const _CartaoDeProposta({
    required this.proposta,
    required this.anunciadoCentavos,
    required this.estado,
    required this.agora,
    required this.aoAbrir,
  });

  final PropostaRecebida proposta;
  final int? anunciadoCentavos;
  final StatusProposta estado;
  final DateTime agora;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final pr = proposta;
    final aberta = estado == StatusProposta.pendente;
    final contra = pr.contraproposta;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: 'Proposta de ${pr.proponente}, ${estado.rotulo}',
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
                  JAvatar(
                    iniciais(pr.proponente),
                    size: 44,
                    kind: JAvatarKind.azul,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pr.proponente,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          [
                            pr.titulo,
                            if (pr.quantidade != null) pr.quantidade!,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  JPill(estado.rotulo, tone: estado.tom),
                ],
              ),
              const SizedBox(height: 10),
              _Linha('Proposta', brl(pr.valorCentavos), forte: true),
              if (anunciadoCentavos != null)
                _Linha('Anunciado', brl(anunciadoCentavos!)),
              if (pr.rodada > 1)
                _Linha('Rodada', '${pr.rodada} de ${pr.maxRodadas}'),
              if (contra != null) ...[
                _Linha('Você sugeriu', brl(contra.valorCentavos), forte: true),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    situacaoDaContraproposta(contra, agora),
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ),
              ],
              if (aberta) ...[
                const SizedBox(height: 12),
                JButton(
                  'Responder à proposta',
                  size: JButtonSize.medium,
                  onPressed: aoAbrir,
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
