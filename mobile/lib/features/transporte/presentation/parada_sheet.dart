import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../compra/data/transacao.dart';
import '../../mensagens/data/conversa.dart';
import '../../mensagens/presentation/conversa_screen.dart';
import '../data/frete.dart';
import '../data/parada.dart';
import 'posicao_widgets.dart';
import 'rota_controller.dart';
import 'transporte_widgets.dart';

/// Uma viagem da rota (telas 7.7, 7.11 e 7.12): o que fazer agora, a retirada e
/// o contato do vendedor, a entrega, o frete e o desfecho. Com o valor em
/// custódia, a transportadora inicia a viagem; depois disso, quem encerra é o
/// comprador, com a foto do recebimento.
///
/// Devolve `true` se algo mudou no servidor, para a lista recarregar.
Future<bool> mostrarParada(
  BuildContext context, {
  required RotaController controller,
  required ParadaDaRota parada,
}) async {
  controller.limparErroDeAcao();
  final mudou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _ParadaFolha(controller: controller, parada: parada),
  );
  return mudou ?? false;
}

class _ParadaFolha extends StatefulWidget {
  const _ParadaFolha({required this.controller, required this.parada});

  final RotaController controller;
  final ParadaDaRota parada;

  @override
  State<_ParadaFolha> createState() => _ParadaFolhaState();
}

class _ParadaFolhaState extends State<_ParadaFolha> {
  DetalheDaParada? _detalhe;
  TransacaoDaCompra? _fechamento;
  bool _carregando = true;

  RotaController get c => widget.controller;
  FreteDaTransportadora get f => widget.parada.frete;

  @override
  void initState() {
    super.initState();
    unawaited(_carregar());
  }

  Future<void> _carregar() async {
    final etapa = c.paradaPorId(widget.parada.id)?.etapa ?? widget.parada.etapa;
    final resultados = await Future.wait([
      c.carregarDetalhe(f.coletaId),
      if (etapa == EtapaDaParada.entregue) c.carregarFechamento(f.coletaId),
    ]);
    if (!mounted) return;
    setState(() {
      _detalhe = resultados.first as DetalheDaParada?;
      if (resultados.length > 1) {
        _fechamento = resultados[1] as TransacaoDaCompra?;
      }
      _carregando = false;
    });
  }

  void _fechar({bool mudou = false}) => Navigator.of(context).pop(mudou);

  Future<void> _copiar(String rotulo, String texto) async {
    try {
      await Clipboard.setData(ClipboardData(text: texto));
    } on Object {
      // Sem área de transferência não há o que avisar.
      return;
    }
    if (!mounted) return;
    showJToast(context, title: '$rotulo copiado', tone: JTone.info);
  }

  Future<void> _iniciar() async {
    final sim = await confirmarEmFolha(
      context,
      titulo: 'Iniciar a viagem?',
      texto:
          'Você confirma que retirou a carga com o vendedor. A coleta passa a '
          '"em trânsito" e o comprador pode confirmar o recebimento, com a '
          'foto, que libera o frete.',
      confirmar: 'Iniciar viagem',
      continuar: 'Voltar',
      destrutiva: false,
    );
    if (!sim || !mounted) return;
    final ok = await c.iniciarViagem(widget.parada);
    if (!mounted) return;
    if (c.guardadaNaFila) {
      // Nada começou de fato: o início só foi guardado. O aviso não diz o
      // contrário.
      showJToast(
        context,
        title: 'Início guardado na fila',
        text: 'A viagem só começa quando ele chegar ao servidor.',
        tone: JTone.warn,
      );
      return;
    }
    if (!ok) return;
    showJToast(
      context,
      title: 'Viagem iniciada',
      text: 'O comprador já pode confirmar o recebimento.',
    );
    _fechar(mudou: true);
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      child: JSheetSurface(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => _corpo(context),
        ),
      ),
    );
  }

  Widget _corpo(BuildContext context) {
    final p = context.j;
    // A etapa vem da lista atual: o vendedor pode ter iniciado a viagem, ou o
    // pagamento pode ter caído, com a folha aberta.
    final atual = c.paradaPorId(widget.parada.id) ?? widget.parada;
    final etapa = atual.etapa;
    final cores = coresDoTom(p, etapa.tom);
    final agindo = c.agindoEm == f.id;
    final d = _detalhe;
    final km = f.distanciaKm;
    final valor = f.valorCentavos;
    final quando = quandoDaParada(f.agendadaPara, c.agora);
    final liquido = _fechamento?.liquidoTransportadoraCentavos ?? 0;
    final comprador = d?.comprador;
    final destino = d?.destino ?? f.destino;
    // A lista de propostas não traz a quantidade: ela chega com a coleta.
    final quantidade = d?.quantidadeTexto ?? f.quantidadeTexto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JSheetHeader(
          title: f.titulo,
          subtitle: [
            ?quantidade,
            if (f.regiao.isNotEmpty) f.regiao,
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
                              situacaoDaParada(etapa),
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
                if (valor != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          brl(valor),
                          style: AppTypography.displayMedium.copyWith(
                            color: p.fg,
                          ),
                        ),
                        Text(
                          'frete · a taxa de transporte da plataforma é '
                          'descontada no repasse',
                          style: AppTypography.bodySmall.copyWith(color: p.fg2),
                        ),
                        if (etapa == EtapaDaParada.entregue && liquido > 0) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Você recebeu ${brl(liquido)}',
                            style: AppTypography.titleMedium.copyWith(
                              color: p.tint,
                            ),
                          ),
                          Text(
                            'o repasse do frete, já descontada a taxa',
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const JSheetHeading('A viagem'),
                JCells(
                  solid: true,
                  children: [
                    JRow(
                      title: 'Retirada',
                      subtitle: f.origem.isEmpty
                          ? 'Endereço não informado'
                          : f.origem,
                    ),
                    JRow(
                      title: 'Entrega',
                      subtitle: destino ?? _entregaSemEndereco(comprador, d),
                    ),
                    JRow(title: 'Coleta', value: quando ?? 'Sem data marcada'),
                    if (km != null)
                      JRow(title: 'Distância', value: distanciaEmLinhaReta(km)),
                  ],
                ),
                const JSheetHeading('A carga'),
                JCells(
                  solid: true,
                  children: [
                    JRow(
                      title: 'Material',
                      subtitle: [f.titulo, ?f.outrosMateriais].join(' '),
                    ),
                    if (quantidade != null)
                      JRow(title: 'Quantidade', value: quantidade),
                  ],
                ),
                if (etapa == EtapaDaParada.emTransito)
                  SecaoDaPosicaoNaViagem(coletaId: f.coletaId),
                ..._contato(p, d, etapa),
                if (d?.observacoes != null) ...[
                  const SizedBox(height: 8),
                  JCells(
                    solid: true,
                    children: [
                      JRow(
                        title: 'Observações do vendedor',
                        subtitle: d!.observacoes,
                      ),
                    ],
                  ),
                ],
                ..._avisos(etapa, d),
              ],
            ),
          ),
        ),
        _acoes(etapa, agindo),
      ],
    );
  }

  /// O vendedor (com telefone e e-mail, que se copiam com um toque) e o
  /// comprador. Enquanto a coleta carrega, uma linha de espera; se não carregar,
  /// o aviso de que o contato não está disponível.
  List<Widget> _contato(JPalette p, DetalheDaParada? d, EtapaDaParada etapa) {
    final copiar = Icon(Icons.copy_rounded, size: 18, color: p.fg3);
    final vendedor = d?.vendedor ?? f.vendedor;
    // A conversa é da coleta: quem foi desligado dela (frete sem efeito, coleta
    // cancelada) deixa de ser parte e não a abre mais.
    final conversa =
        etapa != EtapaDaParada.desfeita && etapa != EtapaDaParada.cancelada;
    final linhas = <Widget>[
      if (conversa)
        JRow(
          title: 'Conversar com o vendedor',
          subtitle: 'Combine a retirada',
          chevron: true,
          onTap: () => unawaited(
            mostrarConversa(
              context,
              coletaId: f.coletaId,
              usuarioId: c.usuarioId,
              papel: PapelNaConversa.transportadora,
              nome: vendedor,
              detalhe: f.titulo,
              statusColeta: f.coletaStatus,
            ),
          ),
        ),
      if (vendedor != null)
        JRow(
          title: 'Vendedor',
          value: vendedor,
          valueSub: d?.lugarDoVendedor ?? f.lugarDoVendedor,
        ),
      if (d?.telefone != null)
        JRow(
          title: 'Telefone',
          value: d!.telefone,
          trailing: copiar,
          onTap: () => unawaited(_copiar('Telefone', d.telefone!)),
        ),
      if (d?.email != null)
        JRow(
          title: 'E-mail',
          subtitle: d!.email,
          trailing: copiar,
          onTap: () => unawaited(_copiar('E-mail', d.email!)),
        ),
      if (d?.comprador != null)
        JRow(
          title: 'Comprador',
          value: d!.comprador,
          valueSub: d.lugarDoComprador,
        ),
      if (_carregando)
        const JRow(title: 'Carregando o contato…')
      else if (d == null)
        const JRow(
          title: 'Contato indisponível',
          subtitle: 'Não foi possível ler os dados da coleta.',
        ),
    ];
    if (linhas.isEmpty) return const [];
    return [
      const JSheetHeading('Contato'),
      JCells(solid: true, children: linhas),
    ];
  }

  /// O servidor não guarda o endereço de entrega do comprador: sobra dizer a
  /// quem se entrega e em que cidade.
  String _entregaSemEndereco(String? comprador, DetalheDaParada? d) {
    if (comprador == null) return 'Combinada com o comprador';
    final lugar = d?.lugarDoComprador;
    return 'Ao comprador $comprador${lugar == null ? '' : ', $lugar'}; o '
        'endereço é combinado com ele';
  }

  List<Widget> _avisos(EtapaDaParada etapa, DetalheDaParada? d) {
    final aviso = switch (etapa) {
      EtapaDaParada.aguardandoPagamento => const JBanner(
        tone: JTone.neutral,
        text:
            'Sem pagamento em custódia, a viagem fica desligada: ela libera '
            'assim que o valor entrar.',
      ),
      EtapaDaParada.emTransito => const JBanner(
        tone: JTone.info,
        text:
            'Ao chegar, o comprador confirma o recebimento, com a foto, em '
            'Comprar. O frete é liberado depois disso.',
      ),
      EtapaDaParada.cancelada when d?.motivoCancelamento != null => JBanner(
        tone: JTone.neutral,
        text: d!.motivoCancelamento!,
      ),
      _ => null,
    };
    if (etapa == EtapaDaParada.pronta && c.inicioNaFila(widget.parada)) {
      return const [
        SizedBox(height: 10),
        JBanner(
          tone: JTone.warn,
          icon: Icons.cloud_upload_rounded,
          title: 'Início na fila',
          text:
              'O início da viagem está guardado neste aparelho e é enviado '
              'quando a conexão voltar. A viagem só começa quando ele chegar '
              'ao servidor.',
        ),
      ];
    }
    final recusa = etapa == EtapaDaParada.pronta
        ? c.recusaDaFila(widget.parada)
        : null;
    if (recusa != null) {
      return [
        const SizedBox(height: 10),
        JBanner(
          tone: JTone.bad,
          title: 'O início guardado foi recusado',
          text: recusa,
        ),
      ];
    }
    if (aviso == null) return const [];
    return [const SizedBox(height: 10), aviso];
  }

  Widget _acoes(EtapaDaParada etapa, bool agindo) {
    final ocupado = c.agindoEm != null;
    final naFila = c.inicioNaFila(widget.parada);
    final Widget? botao = switch (etapa) {
      EtapaDaParada.pronta when naFila => const JButton(
        'Início na fila',
        size: JButtonSize.capsule,
        icon: Icons.cloud_upload_rounded,
      ),
      EtapaDaParada.pronta => JButton(
        'Iniciar viagem',
        size: JButtonSize.capsule,
        icon: Icons.local_shipping_rounded,
        loading: agindo,
        onPressed: ocupado ? null : () => unawaited(_iniciar()),
      ),
      EtapaDaParada.aguardandoPagamento => const JButton(
        'Iniciar viagem',
        size: JButtonSize.capsule,
        icon: Icons.local_shipping_rounded,
      ),
      _ => null,
    };
    final base = MediaQuery.paddingOf(context).bottom + 12;
    if (botao == null) return SizedBox(height: base);
    return Padding(
      padding: EdgeInsets.only(top: 8, bottom: base),
      child: botao,
    );
  }
}
