import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/price.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/data/etapa_compra.dart' show coletaAgendadaTexto;
import '../../mapa/data/oferta.dart';
import '../../mensagens/data/conversa.dart';
import '../../mensagens/presentation/conversa_screen.dart';
import '../data/detalhe_da_coleta.dart';
import '../data/etapa_venda.dart';
import 'minhas_coletas_controller.dart';

/// O anúncio como o vendedor o vê (telas 6.11, 6.15 e 6.16): o estado, o preço,
/// o comprador, os horários publicados e a ação do momento: aceitar ou recusar
/// a compra (48 h), iniciar a entrega (só com o valor em custódia) ou cancelar
/// um anúncio sem comprador.
///
/// Devolve `true` se algo mudou no servidor, para a lista recarregar.
Future<bool> mostrarColetaDoVendedor(
  BuildContext context, {
  required MinhasColetasController controller,
  required Oferta oferta,
  VoidCallback? aoVerPropostas,
}) async {
  final mudou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _ColetaFolha(
      controller: controller,
      oferta: oferta,
      aoVerPropostas: aoVerPropostas,
    ),
  );
  return mudou ?? false;
}

class _ColetaFolha extends StatefulWidget {
  const _ColetaFolha({
    required this.controller,
    required this.oferta,
    required this.aoVerPropostas,
  });

  final MinhasColetasController controller;
  final Oferta oferta;
  final VoidCallback? aoVerPropostas;

  @override
  State<_ColetaFolha> createState() => _ColetaFolhaState();
}

class _ColetaFolhaState extends State<_ColetaFolha> {
  DetalheDaColeta? _detalhe;
  bool _carregando = true;
  bool _iniciou = false;

  MinhasColetasController get c => widget.controller;
  Oferta get o => widget.oferta;

  /// O escopo só pode ser lido depois do `initState`: a busca do detalhe começa
  /// na primeira vez que as dependências ficam prontas.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciou) return;
    _iniciou = true;
    unawaited(_carregar(AppScope.of(context)));
  }

  Future<void> _carregar(AppServices servicos) async {
    try {
      final r = await servicos.coletas.getColetaById(o.id);
      if (!mounted) return;
      if (r is Map) {
        setState(() => _detalhe = DetalheDaColeta.fromJson(r.cast()));
      }
    } on Object {
      // O detalhe é um complemento: sem ele a folha mostra o que a lista deu.
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _fechar({bool mudou = false}) => Navigator.of(context).pop(mudou);

  Future<void> _responder({required bool aceitar}) async {
    final sim = await confirmarEmFolha(
      context,
      titulo: aceitar ? 'Aceitar a compra?' : 'Recusar a compra?',
      texto: aceitar
          ? 'O comprador é avisado e escolhe como o material chega. Depois ele '
                'paga, e o valor fica em custódia até ele confirmar o '
                'recebimento.'
          : 'O anúncio volta ao mapa para outros compradores. Se houver valor '
                'em custódia, ele é devolvido ao comprador.',
      confirmar: aceitar ? 'Aceitar a compra' : 'Recusar a compra',
      continuar: 'Voltar',
      destrutiva: !aceitar,
    );
    if (!sim || !mounted) return;
    final ok = await c.responderCompra(o, aceitar: aceitar);
    if (!mounted || !ok) return;
    showJToast(
      context,
      title: aceitar ? 'Compra aceita' : 'Compra recusada',
      text: aceitar
          ? 'O comprador foi avisado e vai escolher o transporte.'
          : 'O anúncio voltou ao mapa.',
      tone: aceitar ? JTone.ok : JTone.info,
    );
    _fechar(mudou: true);
  }

  Future<void> _iniciarEntrega() async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Iniciar a entrega?',
      texto:
          'O material sai e o comprador já pode confirmar o recebimento, com a '
          'foto, que libera o valor da custódia para você.',
      confirmar: 'Iniciar entrega',
      continuar: 'Voltar',
      destrutiva: false,
    );
    if (!sim || !mounted) return;
    final ok = await c.iniciarEntrega(o);
    if (!mounted) return;
    if (c.guardadaNaFila) {
      // Nada começou de fato: o início só foi guardado. O aviso não diz o
      // contrário.
      showJToast(
        context,
        title: 'Início guardado na fila',
        text: 'A entrega só começa quando ele chegar ao servidor.',
        tone: JTone.warn,
      );
      return;
    }
    if (!ok) return;
    showJToast(
      context,
      title: 'Entrega iniciada',
      text: 'O comprador já pode confirmar o recebimento.',
    );
    _fechar(mudou: true);
  }

  Future<void> _cancelar() async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Cancelar o anúncio?',
      texto:
          'O anúncio sai do mapa e as propostas em aberto ficam sem resposta. '
          'Isso não pode ser desfeito.',
      confirmar: 'Cancelar anúncio',
      continuar: 'Manter anúncio',
    );
    if (!sim || !mounted) return;
    final ok = await c.cancelarAnuncio(o);
    if (!mounted || !ok) return;
    showJToast(
      context,
      title: 'Anúncio cancelado',
      text: 'Ele saiu do mapa.',
      tone: JTone.info,
    );
    _fechar(mudou: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final etapa = c.etapa(o);
        final pago = c.pago(o);
        final cores = coresDoTom(p, etapa.tom);
        final pendentes = c.pendentesDe(o.id);
        final agindo = c.agindoEm == o.id;
        final d = _detalhe;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.94,
          ),
          child: JSheetSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JSheetHeader(
                  title: o.titulo,
                  subtitle: [
                    if (o.quantidade != null) o.quantidade!,
                    if (o.regiao.isNotEmpty) o.regiao,
                  ].join(' · '),
                  onClose: _fechar,
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 14, bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: p.cell,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              JTile(
                                icon: etapa.icone,
                                background: cores.fundo,
                                foreground: cores.texto,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      etapa.rotulo,
                                      style: AppTypography.titleMedium.copyWith(
                                        color: p.fg,
                                      ),
                                    ),
                                    Text(
                                      situacaoDaVenda(
                                        o,
                                        propostasPendentes: pendentes,
                                        pago: pago,
                                      ),
                                      style: AppTypography.bodyMedium.copyWith(
                                        color: p.fg2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (c.erroDeAcao != null) ...[
                          const SizedBox(height: 10),
                          JBanner(tone: JTone.bad, text: c.erroDeAcao!),
                        ],
                        const SizedBox(height: 14),
                        _Preco(oferta: o),
                        const JSheetHeading('Resumo'),
                        JCells(
                          solid: true,
                          children: [
                            JRow(
                              title: 'Preço',
                              value: switch (o.modeloPreco) {
                                ModeloPreco.fixo => 'Fixo',
                                ModeloPreco.fixoNegociavel =>
                                  'Fixo, aceita proposta',
                                ModeloPreco.negociavel => 'Só proposta',
                              },
                            ),
                            if (o.compradorId != null)
                              JRow(
                                title: 'Comprador',
                                value:
                                    d?.compradorNome ??
                                    (_carregando ? '…' : 'Comprador'),
                                valueSub: d?.compradorLugar,
                              ),
                            if (coletaAgendadaTexto(o) != null)
                              JRow(
                                title: 'Coleta',
                                value: coletaAgendadaTexto(o),
                              ),
                            if (o.tipoLogistica != null)
                              JRow(
                                title: 'Como sai',
                                value: o.tipoLogistica!.label,
                              ),
                            if (o.tipoLogistica != null &&
                                o.tipoLogistica != Modalidade.retirada &&
                                o.freteCentavos != null)
                              JRow(
                                title: 'Frete',
                                value: brl(o.freteCentavos!),
                              ),
                            if (d?.transportadoraNome != null)
                              JRow(
                                title: 'Transportadora',
                                value: d!.transportadoraNome,
                              ),
                          ],
                        ),
                        // A conversa é da coleta: só existe com um comprador, e
                        // deixa de valer se a compra for desfeita.
                        if (o.compradorId != null &&
                            etapa != EtapaDaVenda.cancelada) ...[
                          const SizedBox(height: 10),
                          JCells(
                            solid: true,
                            children: [
                              JRow(
                                title: 'Conversar com o comprador',
                                subtitle: 'Combine a retirada e a entrega',
                                chevron: true,
                                onTap: () => unawaited(
                                  mostrarConversa(
                                    context,
                                    coletaId: o.id,
                                    usuarioId: c.usuarioId,
                                    papel: PapelNaConversa.gerador,
                                    nome: d?.compradorNome,
                                    detalhe: o.titulo,
                                    statusColeta: o.status,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (d != null && d.janelas.isNotEmpty) ...[
                          const JSheetHeading('Horários publicados'),
                          JCells(
                            solid: true,
                            children: [
                              for (final j in d.janelas)
                                JRow(
                                  title:
                                      '${diaCurto(j.janela.dia)} · ${j.janela.faixa}',
                                  // Nos modos novos, quem transporta; numa
                                  // janela antiga, as modalidades dela.
                                  subtitle: j.janela.modalidades.isEmpty
                                      ? 'Sem forma de entrega'
                                      : j.janela.modo != null
                                      ? 'Transporte: ${j.janela.modo!.rotulo}'
                                      : j.janela.modalidades
                                            .map((m) => m.label)
                                            .join(', '),
                                  trailing: JPill(
                                    j.reservada ? 'Reservado' : 'Livre',
                                    tone: j.reservada
                                        ? JTone.ok
                                        : JTone.neutral,
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (etapa == EtapaDaVenda.iniciarEntrega &&
                            c.inicioNaFila(o)) ...[
                          const SizedBox(height: 10),
                          const JBanner(
                            tone: JTone.warn,
                            icon: Icons.cloud_upload_rounded,
                            title: 'Início na fila',
                            text:
                                'O início da entrega está guardado neste '
                                'aparelho e é enviado quando a conexão '
                                'voltar. A entrega só começa quando ele '
                                'chegar ao servidor.',
                          ),
                        ] else if (etapa == EtapaDaVenda.iniciarEntrega &&
                            c.recusaDaFila(o) != null) ...[
                          const SizedBox(height: 10),
                          JBanner(
                            tone: JTone.bad,
                            title: 'O início guardado foi recusado',
                            text: c.recusaDaFila(o)!,
                          ),
                        ],
                        if (etapa == EtapaDaVenda.aguardandoPagamento) ...[
                          const SizedBox(height: 10),
                          const JBanner(
                            tone: JTone.neutral,
                            text:
                                'Sem pagamento em custódia, a entrega fica '
                                'desligada: ela libera assim que o valor '
                                'entrar.',
                          ),
                        ],
                        if (etapa == EtapaDaVenda.emTransito ||
                            (o.compradorId != null &&
                                o.status == 'finalizada')) ...[
                          const SizedBox(height: 10),
                          const JBanner(
                            tone: JTone.info,
                            text:
                                'Quem encerra a venda é o comprador, em '
                                'Comprar, anexando a foto do material '
                                'recebido.',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _Acoes(
                  etapa: etapa,
                  agindo: agindo,
                  ocupado: c.agindoEm != null,
                  inicioNaFila: c.inicioNaFila(o),
                  temComprador: o.compradorId != null,
                  pendentes: pendentes,
                  aoAceitar: () => unawaited(_responder(aceitar: true)),
                  aoRecusar: () => unawaited(_responder(aceitar: false)),
                  aoIniciar: () => unawaited(_iniciarEntrega()),
                  aoCancelar: () => unawaited(_cancelar()),
                  aoVerPropostas: widget.aoVerPropostas == null
                      ? null
                      : () {
                          _fechar();
                          widget.aoVerPropostas!();
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Preco extends StatelessWidget {
  const _Preco({required this.oferta});

  final Oferta oferta;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final preco = oferta.precoCentavos;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: preco == null
          ? Text(
              'Preço a negociar: o anúncio recebe só propostas.',
              style: AppTypography.bodyMedium.copyWith(color: p.fg2),
            )
          : PrecoDoLote(
              centavos: preco,
              porKg: oferta.textoPorKg,
              size: PrecoSize.medium,
              legenda: 'o lote',
            ),
    );
  }
}

class _Acoes extends StatelessWidget {
  const _Acoes({
    required this.etapa,
    required this.agindo,
    required this.ocupado,
    required this.inicioNaFila,
    required this.temComprador,
    required this.pendentes,
    required this.aoAceitar,
    required this.aoRecusar,
    required this.aoIniciar,
    required this.aoCancelar,
    required this.aoVerPropostas,
  });

  final EtapaDaVenda etapa;
  final bool agindo;
  final bool ocupado;

  /// O início da entrega está guardado na fila, esperando a conexão.
  final bool inicioNaFila;
  final bool temComprador;
  final int pendentes;
  final VoidCallback aoAceitar;
  final VoidCallback aoRecusar;
  final VoidCallback aoIniciar;
  final VoidCallback aoCancelar;
  final VoidCallback? aoVerPropostas;

  @override
  Widget build(BuildContext context) {
    final botoes = <Widget>[];
    switch (etapa) {
      case EtapaDaVenda.aceitarCompra:
        botoes.addAll([
          JButton(
            'Aceitar a compra',
            size: JButtonSize.capsule,
            loading: agindo,
            onPressed: ocupado ? null : aoAceitar,
          ),
          JButton(
            'Recusar a compra',
            kind: JButtonKind.danger,
            size: JButtonSize.capsule,
            onPressed: ocupado ? null : aoRecusar,
          ),
        ]);
      case EtapaDaVenda.iniciarEntrega:
        botoes.add(
          inicioNaFila
              ? const JButton(
                  'Início na fila',
                  size: JButtonSize.capsule,
                  icon: Icons.cloud_upload_rounded,
                )
              : JButton(
                  'Iniciar entrega',
                  size: JButtonSize.capsule,
                  icon: Icons.local_shipping_rounded,
                  loading: agindo,
                  onPressed: ocupado ? null : aoIniciar,
                ),
        );
      case EtapaDaVenda.aguardandoPagamento:
        botoes.add(
          const JButton(
            'Iniciar entrega',
            size: JButtonSize.capsule,
            icon: Icons.local_shipping_rounded,
          ),
        );
      case EtapaDaVenda.negociando:
        if (aoVerPropostas != null && pendentes > 0) {
          botoes.add(
            JButton(
              'Ver propostas ($pendentes)',
              size: JButtonSize.capsule,
              onPressed: aoVerPropostas,
            ),
          );
        }
      case EtapaDaVenda.disponivel:
      case EtapaDaVenda.aguardandoData:
      case EtapaDaVenda.emTransito:
      case EtapaDaVenda.concluida:
      case EtapaDaVenda.cancelada:
        break;
    }
    // Só anúncio sem comprador se cancela por aqui: com comprador o caminho é o
    // da compra (recusar, ou ele desistir), que acerta o dinheiro.
    final podeCancelar =
        !temComprador &&
        (etapa == EtapaDaVenda.disponivel || etapa == EtapaDaVenda.negociando);
    if (podeCancelar) {
      botoes.add(
        JButton(
          'Cancelar anúncio',
          kind: JButtonKind.danger,
          size: JButtonSize.capsule,
          onPressed: ocupado ? null : aoCancelar,
        ),
      );
    }
    if (botoes.isEmpty) {
      return SizedBox(height: MediaQuery.paddingOf(context).bottom + 12);
    }
    return Padding(
      padding: EdgeInsets.only(
        top: 8,
        bottom: MediaQuery.paddingOf(context).bottom + 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < botoes.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            botoes[i],
          ],
        ],
      ),
    );
  }
}
