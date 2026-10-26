import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/coleta.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/presentation/minhas_compras_controller.dart'
    show EstadoDaLista;
import '../../shell/models/modos.dart';
import '../../shell/widgets/navegacao_do_shell.dart';
import '../data/frete.dart';
import 'frete_sheet.dart';
import 'fretes_controller.dart';
import 'transporte_widgets.dart';

/// A aba Fretes: os cards abertos que a transportadora pode pegar (telas 7.1 a
/// 7.4) e as propostas dela (tela 7.5).
///
/// Atualiza sozinha a cada [atualizarACada], puxando para baixo e ao voltar para
/// a aba, sem trocar a lista por "carregando": carga nova aparece sem a pessoa
/// precisar pedir.
class FretesScreen extends StatefulWidget {
  const FretesScreen({
    super.key,
    required this.usuario,
    this.atualizarACada = const Duration(seconds: 20),
  });

  final User usuario;

  /// Intervalo da atualização automática; `null` desliga (testes).
  final Duration? atualizarACada;

  @override
  State<FretesScreen> createState() => _FretesScreenState();
}

class _FretesScreenState extends State<FretesScreen> {
  FretesController? _c;
  Timer? _timer;
  int _aba = 0;
  NavegacaoDoShell? _shell;
  bool _ativa = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = NavegacaoDoShell.maybeOf(context);
    final ativa = _shell?.estaAtiva(AbaId.fretes) ?? true;
    final voltou = ativa && !_ativa;
    _ativa = ativa;
    if (_c == null) {
      _c = FretesController(
        usuarioId: widget.usuario.id,
        transporte: AppScope.of(context).transporte,
      );
      unawaited(_c!.carregar());
      final intervalo = widget.atualizarACada;
      if (intervalo != null) {
        _timer = Timer.periodic(intervalo, (_) {
          // A aba escondida (outra aba da barra) não precisa buscar nada.
          if (!mounted || !_ativa) return;
          unawaited(_c!.carregar(silencioso: true));
        });
      }
      return;
    }
    // Voltou para esta aba: lê de novo, que a carga pode ter mudado.
    if (voltou) unawaited(_c!.carregar(silencioso: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.dispose();
    super.dispose();
  }

  Future<void> _atualizar() => _c!.carregar(silencioso: true);

  void _verNaRota() => _shell?.irPara(AbaId.rota);

  Future<void> _abrir(
    FreteDaTransportadora f, {
    OrigemDoFrete origem = OrigemDoFrete.disponiveis,
  }) async {
    final mudou = await mostrarFrete(
      context,
      controller: _c!,
      frete: f,
      usuarioId: widget.usuario.id,
      origem: origem,
      aoVerNaRota: _shell == null ? null : _verNaRota,
    );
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
            final n = c.disponiveis.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const JLargeTitle('Fretes'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: JSegmented(
                    labels: [
                      n > 0 ? 'Disponíveis · $n' : 'Disponíveis',
                      'Minhas propostas',
                    ],
                    index: _aba,
                    onChanged: (i) => setState(() => _aba = i),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(child: _aba == 0 ? _disponiveis(c) : _propostas(c)),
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

  Widget _disponiveis(FretesController c) {
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Carregando os fretes…');
      case EstadoDaLista.erro:
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            JEmpty(
              icon: Icons.cloud_off_rounded,
              title: 'Não foi possível carregar',
              text:
                  '${c.erro ?? 'Tente novamente.'}\nIsto não quer dizer que '
                  'não há frete: quer dizer que a consulta falhou.',
              action: 'Tentar de novo',
              onAction: () => unawaited(c.carregar()),
            ),
          ],
        );
      case EstadoDaLista.pronto:
        break;
    }
    if (c.disponiveis.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            JEmpty(
              icon: Icons.local_shipping_rounded,
              title: 'Nenhum frete disponível',
              text:
                  'Assim que um comprador pagar um transporte, ele aparece '
                  'aqui.',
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(
              'Cargas com o pagamento já em custódia, esperando quem leve. O '
              'valor é o frete cheio; a taxa de transporte da plataforma é '
              'descontada no repasse.',
              style: AppTypography.bodySmall.copyWith(color: context.j.fg2),
            ),
          ),
          for (final f in c.disponiveis)
            _CartaoDeFrete(
              frete: f,
              usuarioId: widget.usuario.id,
              aoAbrir: () => unawaited(_abrir(f)),
            ),
        ],
      ),
    );
  }

  Widget _propostas(FretesController c) {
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
    if (!c.propostasCarregadas) {
      return const JLoading(label: 'Carregando as propostas…');
    }
    if (c.propostas.isEmpty) {
      return _atualizavel(
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            JEmpty(
              icon: Icons.request_quote_rounded,
              title: 'Nenhuma proposta ainda',
              text:
                  'Você ainda não aceitou nem propôs nenhum frete. Os que '
                  'você pegar aparecem aqui, com o estado de cada um.',
            ),
          ],
        ),
      );
    }
    final visiveis = c.propostasVisiveis;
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
                for (final f in FiltroDePropostas.values) ...[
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
              title: 'Nenhuma proposta neste filtro',
              text: 'Escolha "Todas" para ver as outras propostas.',
            ),
          for (final f in visiveis)
            _CartaoDeProposta(
              frete: f,
              aoAbrir: () =>
                  unawaited(_abrir(f, origem: OrigemDoFrete.propostas)),
            ),
        ],
      ),
    );
  }
}

/// O card de um frete aberto: a carga, o valor, como é fechado, a retirada, a
/// data e a distância.
class _CartaoDeFrete extends StatelessWidget {
  const _CartaoDeFrete({
    required this.frete,
    required this.usuarioId,
    required this.aoAbrir,
  });

  final FreteDaTransportadora frete;
  final int usuarioId;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final f = frete;
    final jaPropus = f.jaProposto(usuarioId);
    final valor = f.leilao
        ? (jaPropus ? f.propostoCentavos : null)
        : f.freteCentavos;
    final km = f.distanciaKm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: '${f.titulo}, ${f.modelo.rotulo}',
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
                    icon: f.categoriaPrincipal.icone,
                    kind: f.categoriaPrincipal.tipo,
                    small: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        if (f.resumoDaCarga.isNotEmpty)
                          Text(
                            f.resumoDaCarga,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (valor != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          brl(valor),
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          f.leilao ? 'sua proposta' : 'frete',
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  JPill(f.modelo.rotulo, tone: f.modelo.tom),
                  if (jaPropus) const JPill('Você já propôs', tone: JTone.info),
                ],
              ),
              const SizedBox(height: 6),
              LinhaDoCartao(
                Icons.place_rounded,
                f.origem.isEmpty
                    ? 'Retirada: endereço não informado'
                    : 'Retirada: ${f.origem}',
              ),
              LinhaDoCartao(
                Icons.event_rounded,
                f.coletaMarcada == null
                    ? 'Sem data marcada'
                    : 'Coleta ${f.coletaMarcada}',
              ),
              if (km != null)
                LinhaDoCartao(
                  Icons.straighten_rounded,
                  distanciaEmLinhaReta(km),
                ),
              const SizedBox(height: 12),
              JButton(
                f.leilao
                    ? (jaPropus ? 'Atualizar proposta' : 'Enviar proposta')
                    : 'Ver e aceitar',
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

/// O card de uma proposta da transportadora: o estado dela e o da coleta.
class _CartaoDeProposta extends StatelessWidget {
  const _CartaoDeProposta({required this.frete, required this.aoAbrir});

  final FreteDaTransportadora frete;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final f = frete;
    final valor = f.valorCentavos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: JPressable(
        onTap: aoAbrir,
        semanticLabel: '${f.titulo}, ${f.status.rotulo}',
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
                    icon: f.categoriaPrincipal.icone,
                    kind: f.categoriaPrincipal.tipo,
                    small: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          f.regiao,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ),
                  if (valor != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          brl(valor),
                          style: AppTypography.callout.copyWith(
                            color: p.fg,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                        Text(
                          'frete',
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  JPill(f.status.rotulo, tone: f.status.tom),
                  if (f.coletaStatus != null)
                    JPill(
                      'Coleta: ${rotuloDaColeta(f.coletaStatus)}',
                      tone: JTone.neutral,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (f.coletaMarcada != null)
                LinhaDoCartao(Icons.event_rounded, 'Coleta ${f.coletaMarcada}'),
              if (f.prazo != null)
                LinhaDoCartao(
                  Icons.schedule_rounded,
                  'Prazo informado: ${f.prazo}',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
