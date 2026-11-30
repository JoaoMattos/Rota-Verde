import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/app_scope.dart';
import '../../../core/fila/acao_na_fila.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../../fila/presentation/fila_screen.dart';
import '../../mapa/data/oferta.dart';
import '../../mensagens/data/conversa.dart';
import '../../mensagens/presentation/conversa_screen.dart';
import '../../transporte/presentation/posicao_da_carga_controller.dart';
import '../../transporte/presentation/posicao_widgets.dart';
import '../data/etapa_compra.dart';
import '../data/pagamento.dart';
import 'compra_acoes.dart';
import 'documentos_sheet.dart';
import 'modalidade_textos.dart';

/// O ícone e o tom de cada etapa, para o quadrinho do card e do detalhe.
IconData iconeDaEtapa(EtapaCompra e, {bool pago = false}) => switch (e) {
  EtapaCompra.escolherData => Icons.event_rounded,
  EtapaCompra.aguardandoVendedor => Icons.hourglass_top_rounded,
  EtapaCompra.escolherEntrega => Icons.local_shipping_rounded,
  EtapaCompra.pagamento => pago ? Icons.lock_rounded : Icons.payments_rounded,
  EtapaCompra.aCaminho => Icons.local_shipping_rounded,
  EtapaCompra.concluida => Icons.check_circle_rounded,
  EtapaCompra.cancelada => Icons.cancel_rounded,
};

/// O detalhe de uma compra (telas 4.9, 5.2 e 5.7): em que ponto está, a linha
/// do tempo, o resumo e a ação daquele momento.
///
/// Devolve `true` se algo mudou no servidor (data enviada, entrega escolhida,
/// cobrança aberta, compra desfeita), para a lista recarregar.
///
/// Com [usuarioId], a folha oferece a conversa com o vendedor (a conversa é da
/// coleta, e só quem é parte dela a abre).
Future<bool> mostrarDetalheDaCompra(
  BuildContext context, {
  required Oferta oferta,
  Pagamento? cobranca,
  VoidCallback? aoVerOMapa,
  int? usuarioId,
  ({double latitude, double longitude})? ondeEstou,
}) async {
  final mudou = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _DetalheFolha(
      oferta: oferta,
      cobrancaInicial: cobranca,
      aoVerOMapa: aoVerOMapa,
      usuarioId: usuarioId,
      ondeEstou: ondeEstou,
    ),
  );
  return mudou ?? false;
}

class _DetalheFolha extends StatefulWidget {
  const _DetalheFolha({
    required this.oferta,
    required this.cobrancaInicial,
    required this.aoVerOMapa,
    required this.usuarioId,
    required this.ondeEstou,
  });

  final Oferta oferta;
  final Pagamento? cobrancaInicial;
  final VoidCallback? aoVerOMapa;
  final int? usuarioId;
  final ({double latitude, double longitude})? ondeEstou;

  @override
  State<_DetalheFolha> createState() => _DetalheFolhaState();
}

class _DetalheFolhaState extends State<_DetalheFolha> {
  Pagamento? _cobranca;
  bool _carregandoCobranca = false;
  bool _desistindo = false;
  String? _erro;

  Oferta get o => widget.oferta;
  EtapaCompra get etapa => etapaDaCompra(o);

  bool get _pago => switch (_cobranca?.situacao) {
    SituacaoPagamento.emCustodia || SituacaoPagamento.liberado => true,
    _ => false,
  };

  /// Os documentos nascem quando o valor entra em custódia.
  bool get _temDocumentos =>
      (etapa == EtapaCompra.pagamento && _pago) ||
      etapa == EtapaCompra.aCaminho ||
      etapa == EtapaCompra.concluida;

  /// A conversa é da coleta e só quem é parte dela a abre: depois que a compra
  /// é desfeita, a pessoa deixa de ser parte.
  bool get _podeConversar =>
      widget.usuarioId != null && etapa != EtapaCompra.cancelada;

  void _conversar() => unawaited(
    mostrarConversa(
      context,
      coletaId: o.id,
      usuarioId: widget.usuarioId!,
      papel: PapelNaConversa.comprador,
      nome: o.geradorNome,
      detalhe: o.titulo,
      statusColeta: o.status,
    ),
  );

  bool _iniciou = false;

  /// Onde a carga está, consultado enquanto a folha estiver aberta. Só existe
  /// com a carga em trânsito por uma transportadora: nos outros jeitos de a
  /// carga chegar ninguém compartilha posição.
  PosicaoDaCargaController? _posicao;

  @override
  void initState() {
    super.initState();
    _cobranca = widget.cobrancaInicial;
  }

  @override
  void dispose() {
    _posicao?.dispose();
    super.dispose();
  }

  /// O escopo só pode ser lido depois do `initState`: a consulta da cobrança
  /// começa na primeira vez que as dependências ficam prontas.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciou) return;
    _iniciou = true;
    if (etapa == EtapaCompra.aCaminho &&
        o.tipoLogistica == Modalidade.terceirizada) {
      _posicao = PosicaoDaCargaController(
        api: AppScope.of(context).posicao,
        coletaId: o.id,
      )..iniciar();
    }
    if (etapa == EtapaCompra.pagamento ||
        etapa == EtapaCompra.aCaminho ||
        etapa == EtapaCompra.concluida) {
      unawaited(_carregarCobranca());
    }
  }

  Future<void> _carregarCobranca() async {
    final servicos = AppScope.of(context);
    setState(() => _carregandoCobranca = true);
    try {
      final r = await servicos.pagamentos.statusPagamento(o.id);
      if (!mounted) return;
      setState(() {
        _cobranca = r is Map
            ? Pagamento.fromJson(r.cast<String, dynamic>())
            : null;
      });
    } on Object {
      // Sem a cobrança, a tela segue pedindo o pagamento: é o lado seguro.
    } finally {
      if (mounted) setState(() => _carregandoCobranca = false);
    }
  }

  void _fechar({bool mudou = false}) => Navigator.of(context).pop(mudou);

  Future<void> _agir() async {
    final mudou = await agirNaEtapa(context, o);
    if (!mounted) return;
    if (mudou) {
      _fechar(mudou: true);
    } else if (etapa == EtapaCompra.pagamento) {
      unawaited(_carregarCobranca());
    }
  }

  Future<void> _desistir() async {
    final confirmou = await confirmarEmFolha(
      context,
      titulo: 'Desistir da compra?',
      texto:
          'A oferta volta para o mapa, para qualquer pessoa comprar. Nada é '
          'cobrado.',
      confirmar: 'Desistir da compra',
      continuar: 'Manter a compra',
    );
    if (!confirmou || !mounted) return;
    setState(() {
      _desistindo = true;
      _erro = null;
    });
    try {
      await AppScope.of(context).compras.desistir(o.id);
      if (!mounted) return;
      showJToast(
        context,
        title: 'Compra desfeita',
        text: 'A oferta voltou ao mapa.',
        tone: JTone.info,
      );
      _fechar(mudou: true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _desistindo = false;
        _erro = e is ApiException
            ? e.message
            : 'Não foi possível desfazer a compra.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final e = etapa;
    final cores = coresDoTom(
      p,
      e == EtapaCompra.pagamento && _pago ? JTone.ok : e.tom,
    );
    final titulo = e == EtapaCompra.pagamento && _pago
        ? 'Pago e em custódia'
        : e.rotulo;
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
              subtitle:
                  o.geradorNome + (o.lugar.isEmpty ? '' : ' · ${o.lugar}'),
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
                            icon: iconeDaEtapa(e, pago: _pago),
                            background: cores.fundo,
                            foreground: cores.texto,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  titulo,
                                  style: AppTypography.titleMedium.copyWith(
                                    color: p.fg,
                                  ),
                                ),
                                Text(
                                  e == EtapaCompra.pagamento && _pago
                                      ? 'O valor está em custódia até você '
                                            'confirmar o recebimento.'
                                      : situacaoDaCompra(o),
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
                    if (_erro != null) ...[
                      const SizedBox(height: 10),
                      JBanner(tone: JTone.bad, text: _erro!),
                    ],
                    if (_posicao != null) ...[
                      const JSheetHeading('Onde está a carga'),
                      CartaoDaPosicaoDaCarga(
                        controller: _posicao!,
                        ondeEstou: widget.ondeEstou,
                      ),
                    ],
                    const SizedBox(height: 14),
                    _LinhaDoTempo(etapa: e, pago: _pago, oferta: o),
                    const JSheetHeading('Resumo'),
                    JCells(
                      solid: true,
                      children: [
                        if (coletaAgendadaTexto(o) != null)
                          JRow(title: 'Coleta', value: coletaAgendadaTexto(o)),
                        if (o.tipoLogistica != null)
                          JRow(
                            title: 'Como o material chega',
                            value: tituloDaModalidade(o.tipoLogistica!),
                          ),
                        if (o.precoCentavos != null)
                          JRow(
                            title: 'Valor do lote',
                            value: brl(o.precoCentavos!),
                          ),
                        if (_cobranca != null && _pago)
                          JRow(
                            title:
                                _cobranca!.situacao ==
                                    SituacaoPagamento.liberado
                                ? 'Liberado ao vendedor'
                                : 'Em custódia',
                            value: brl(_cobranca!.valorTotalCentavos),
                            trailing: _cobranca!.simulado
                                ? const SimuladoTag()
                                : null,
                          ),
                      ],
                    ),
                    if (_temDocumentos || _podeConversar) ...[
                      const SizedBox(height: 10),
                      JCells(
                        solid: true,
                        children: [
                          if (_podeConversar)
                            JRow(
                              title: 'Conversar com o vendedor',
                              subtitle: 'Combine a retirada e a entrega',
                              chevron: true,
                              onTap: _conversar,
                            ),
                          if (_temDocumentos)
                            JRow(
                              title: 'Documentos',
                              subtitle: 'NF-e e MTR desta compra',
                              chevron: true,
                              onTap: () => unawaited(
                                mostrarDocumentos(context, oferta: o),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 4),
                    const JSectionFooter(
                      'O valor do lote é o preço do lote inteiro. Frete e taxa '
                      'aparecem no pagamento, calculados pelo servidor.',
                    ),
                  ],
                ),
              ),
            ),
            _Acoes(
              etapa: e,
              pago: _pago,
              carregandoCobranca: _carregandoCobranca,
              desistindo: _desistindo,
              oferta: o,
              aoAgir: () => unawaited(_agir()),
              aoDesistir: () => unawaited(_desistir()),
              aoVerOMapa: widget.aoVerOMapa == null
                  ? null
                  : () {
                      _fechar();
                      widget.aoVerOMapa!();
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class _Acoes extends StatelessWidget {
  const _Acoes({
    required this.etapa,
    required this.pago,
    required this.carregandoCobranca,
    required this.desistindo,
    required this.oferta,
    required this.aoAgir,
    required this.aoDesistir,
    required this.aoVerOMapa,
  });

  final EtapaCompra etapa;
  final bool pago;
  final bool carregandoCobranca;
  final bool desistindo;
  final Oferta oferta;

  /// Faz o que a etapa pede (escolher data, escolher entrega ou pagar).
  final VoidCallback aoAgir;
  final VoidCallback aoDesistir;
  final VoidCallback? aoVerOMapa;

  @override
  Widget build(BuildContext context) {
    // A confirmação do recebimento pode estar guardada na fila, e "Pagar" não
    // espera a conexão (12.1): os botões acompanham as duas coisas.
    final servicos = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([servicos.fila, servicos.conexao]),
      builder: (context, _) => _corpo(
        context,
        naFila:
            etapa == EtapaCompra.aCaminho &&
            servicos.fila.temPendente(
              oferta.id,
              TipoDeAcao.confirmarRecebimento,
            ),
        semConexao: servicos.conexao.semConexao,
      ),
    );
  }

  Widget _corpo(
    BuildContext context, {
    required bool naFila,
    required bool semConexao,
  }) {
    final botoes = <Widget>[];
    switch (etapa) {
      case EtapaCompra.escolherData:
        botoes.add(
          JButton(
            'Escolher data',
            size: JButtonSize.capsule,
            onPressed: aoAgir,
          ),
        );
        botoes.add(_desistir());
      case EtapaCompra.aguardandoVendedor:
        botoes.add(_desistir());
      case EtapaCompra.escolherEntrega:
        botoes.add(
          JButton(
            'Escolher como o material chega',
            size: JButtonSize.capsule,
            onPressed: aoAgir,
          ),
        );
      case EtapaCompra.pagamento:
        if (pago) {
          botoes.add(
            const JBanner(
              tone: JTone.info,
              text:
                  'Pagamento confirmado. O transporte segue e você confirma o '
                  'recebimento quando o material chegar.',
            ),
          );
        } else {
          // Pagar depende do servidor (a cobrança, o Pix): não espera na fila.
          botoes.add(
            JButton(
              semConexao ? 'Pagar precisa de conexão' : 'Pagar',
              size: JButtonSize.capsule,
              icon: semConexao ? Icons.cloud_off_rounded : null,
              loading: carregandoCobranca,
              onPressed: semConexao ? null : aoAgir,
            ),
          );
        }
      case EtapaCompra.aCaminho:
        if (naFila) {
          // A confirmação está guardada, mas **nada foi liberado**: o
          // pagamento só sai da custódia quando ela chega ao servidor.
          botoes.add(
            const JBanner(
              tone: JTone.warn,
              icon: Icons.cloud_upload_rounded,
              title: 'Confirmação na fila',
              text:
                  'A confirmação do recebimento e a foto estão guardadas neste '
                  'aparelho e são enviadas quando a conexão voltar. Até lá, o '
                  'pagamento continua em custódia.',
            ),
          );
          botoes.add(
            JButton(
              'Ver a fila de ações',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              icon: Icons.cloud_upload_rounded,
              onPressed: () => unawaited(
                Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const FilaScreen()),
                ),
              ),
            ),
          );
        } else {
          botoes.add(
            const JBanner(
              tone: JTone.info,
              text:
                  'Quando o material chegar, a confirmação do recebimento, com '
                  'foto, libera o pagamento ao vendedor.',
            ),
          );
          botoes.add(
            JButton(
              'Confirmar recebimento',
              size: JButtonSize.capsule,
              icon: Icons.photo_camera_rounded,
              onPressed: aoAgir,
            ),
          );
        }
      case EtapaCompra.cancelada:
        if (aoVerOMapa != null) {
          botoes.add(
            JButton(
              'Ver o mapa',
              size: JButtonSize.capsule,
              onPressed: aoVerOMapa,
            ),
          );
        }
      case EtapaCompra.concluida:
        break;
    }
    if (botoes.isEmpty) return const SizedBox(height: 12);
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

  Widget _desistir() => JButton(
    'Desistir da compra',
    kind: JButtonKind.danger,
    size: JButtonSize.capsule,
    loading: desistindo,
    onPressed: aoDesistir,
  );
}

enum _EstadoDoPasso { feito, atual, futuro, cancelado }

class _Passo {
  const _Passo(this.titulo, this.estado, {this.detalhe});

  final String titulo;
  final _EstadoDoPasso estado;
  final String? detalhe;
}

/// A linha do tempo da compra, na ordem do processo. Os passos vêm só do que
/// o servidor já mostra (estado da coleta, data, entrega e cobrança); o
/// instante de cada passo não é inventado.
class _LinhaDoTempo extends StatelessWidget {
  const _LinhaDoTempo({
    required this.etapa,
    required this.pago,
    required this.oferta,
  });

  final EtapaCompra etapa;
  final bool pago;
  final Oferta oferta;

  List<_Passo> _passos() {
    const titulos = [
      'Preço fechado',
      'Data escolhida',
      'Vendedor aceitou a compra',
      'Pagamento em custódia',
      'Em transporte',
      'Recebimento confirmado',
    ];
    if (etapa == EtapaCompra.cancelada) {
      return [
        _Passo(titulos.first, _EstadoDoPasso.feito),
        _Passo(
          'Compra cancelada',
          _EstadoDoPasso.cancelado,
          detalhe: oferta.motivoCancelamento,
        ),
      ];
    }
    // Quantos passos já foram feitos.
    final feitos = switch (etapa) {
      EtapaCompra.escolherData => 1,
      EtapaCompra.aguardandoVendedor => 2,
      EtapaCompra.escolherEntrega => 3,
      EtapaCompra.pagamento => pago ? 4 : 3,
      EtapaCompra.aCaminho => 4,
      EtapaCompra.concluida => 6,
      EtapaCompra.cancelada => 1,
    };
    return [
      for (var i = 0; i < titulos.length; i++)
        _Passo(
          titulos[i],
          i < feitos
              ? _EstadoDoPasso.feito
              : i == feitos
              ? _EstadoDoPasso.atual
              : _EstadoDoPasso.futuro,
          detalhe: i == 1 && i < feitos ? coletaAgendadaTexto(oferta) : null,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final passos = _passos();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      decoration: BoxDecoration(
        color: p.cell,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < passos.length; i++)
            _LinhaDoPasso(passo: passos[i], ultimo: i == passos.length - 1),
        ],
      ),
    );
  }
}

class _LinhaDoPasso extends StatelessWidget {
  const _LinhaDoPasso({required this.passo, required this.ultimo});

  final _Passo passo;
  final bool ultimo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final (cor, icone) = switch (passo.estado) {
      _EstadoDoPasso.feito => (p.tint, Icons.check_circle_rounded),
      _EstadoDoPasso.atual => (p.blue, Icons.radio_button_checked_rounded),
      _EstadoDoPasso.futuro => (p.fg3, Icons.radio_button_unchecked_rounded),
      _EstadoDoPasso.cancelado => (p.bad, Icons.cancel_rounded),
    };
    final apagado = passo.estado == _EstadoDoPasso.futuro;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Icon(icone, size: 22, color: cor),
                if (!ultimo) Expanded(child: Container(width: 2, color: p.sep)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: ultimo ? 10 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    passo.titulo,
                    style: AppTypography.bodyLarge.copyWith(
                      color: apagado ? p.fg2 : p.fg,
                      fontVariations: [
                        FontVariation(
                          'wght',
                          passo.estado == _EstadoDoPasso.atual ? 600 : 400,
                        ),
                      ],
                    ),
                  ),
                  if (passo.detalhe != null && passo.detalhe!.isNotEmpty)
                    Text(
                      passo.detalhe!,
                      style: AppTypography.bodySmall.copyWith(color: p.fg2),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
