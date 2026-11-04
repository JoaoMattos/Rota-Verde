import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/format/datas.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/nav.dart';
import '../../mapa/data/oferta.dart';
import '../data/documento.dart';
import 'documentos_controller.dart';
import 'minhas_compras_controller.dart' show EstadoDaLista;

/// Os documentos da compra, NF-e e MTR (tela 5.4), e o visualizador de cada um
/// (tela 5.5).
///
/// **Simulados**: nenhum vale como NF-e autorizada ou MTR registrado. A faixa
/// de aviso é o texto do servidor, e a tarja SIMULADO acompanha a folha toda.
Future<void> mostrarDocumentos(
  BuildContext context, {
  required Oferta oferta,
}) async {
  final servicos = AppScope.of(context);
  final controller = DocumentosController(
    coletaId: oferta.id,
    api: servicos.documentos,
    compartilhador: servicos.compartilhador,
  );
  unawaited(controller.carregar());
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _DocumentosFolha(controller: controller, oferta: oferta),
  );
  controller.dispose();
}

/// A chave de acesso (44 posições) e o código de barras (34) só se conferem em
/// blocos de quatro.
String emBlocos(String valor) {
  final d = valor.replaceAll(RegExp(r'\s+'), '');
  if (d.isEmpty) return '';
  return RegExp('.{1,4}').allMatches(d).map((m) => m.group(0)).join(' ');
}

class _DocumentosFolha extends StatelessWidget {
  const _DocumentosFolha({required this.controller, required this.oferta});

  final DocumentosController controller;
  final Oferta oferta;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      child: JSheetSurface(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JSheetHeader(
                title: 'Documentos',
                subtitle: oferta.titulo,
                tag: c.simulado ? const SimuladoTag() : null,
                onClose: () => Navigator.of(context).pop(),
              ),
              Expanded(child: _corpo(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _corpo(BuildContext context) {
    final c = controller;
    switch (c.estado) {
      case EstadoDaLista.carregando:
        return const JLoading(label: 'Consultando os documentos…');
      case EstadoDaLista.erro:
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JBanner(
                tone: JTone.bad,
                text: c.erro ?? 'Não foi possível consultar os documentos.',
              ),
              const SizedBox(height: 16),
              JButton(
                'Tentar de novo',
                size: JButtonSize.capsule,
                onPressed: () => unawaited(c.carregar()),
              ),
            ],
          ),
        );
      case EstadoDaLista.pronto:
        break;
    }
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: 14,
        bottom: MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c.provedor != null &&
              c.provedor!.simulado &&
              c.provedor!.aviso.isNotEmpty) ...[
            JBanner(
              tone: JTone.warn,
              title: 'Documentos simulados',
              text: c.provedor!.aviso,
            ),
            const SizedBox(height: 12),
          ],
          if (c.erroDeAcao != null) ...[
            JBanner(tone: JTone.bad, text: c.erroDeAcao!),
            const SizedBox(height: 12),
          ],
          if (c.documentos.isEmpty)
            const JEmpty(
              icon: Icons.description_rounded,
              title: 'Nenhum documento ainda',
              text: 'Nenhum documento foi emitido para esta compra ainda.',
            ),
          for (final d in c.documentos) ...[
            _CartaoDeDocumento(
              documento: d,
              controller: c,
              aoVer: () => unawaited(_ver(context, d)),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Future<void> _ver(BuildContext context, DocumentoDaCompra d) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.j.dim,
      builder: (_) => _VisualizadorDoDocumento(
        documento: d,
        controller: controller,
        oferta: oferta,
      ),
    );
  }
}

class _CartaoDeDocumento extends StatelessWidget {
  const _CartaoDeDocumento({
    required this.documento,
    required this.controller,
    required this.aoVer,
  });

  final DocumentoDaCompra documento;
  final DocumentosController controller;
  final VoidCallback aoVer;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final d = documento;
    final c = controller;
    final cores = coresDoTom(p, d.situacao.tom);
    final data = d.data;
    final chave = emBlocos(d.chaveAcesso ?? '');
    final barras = emBlocos(d.codigoBarras ?? '');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cores.fundo,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.description_rounded,
                  size: 24,
                  color: cores.texto,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.tipo.nome,
                      style: AppTypography.callout.copyWith(
                        color: p.fg,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                    if (d.numero != null)
                      Text(
                        'Número ${d.numero}'
                        '${d.serie == null ? '' : ' · série ${d.serie}'}',
                        style: AppTypography.bodySmall.copyWith(color: p.fg2),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: JPill(d.situacao.rotulo, tone: d.situacao.tom),
          ),
          if (chave.isNotEmpty) _Dado('Chave de acesso', chave),
          if (barras.isNotEmpty) _Dado('Código de barras', barras),
          if (d.valorTotalCentavos != null)
            _Dado('Valor total', brl(d.valorTotalCentavos!), monoespaco: false),
          if (data != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${d.situacao == SituacaoDoDocumento.emitido ? 'Emitido em' : 'Última tentativa em'} '
                '${data.day.toString().padLeft(2, '0')}/'
                '${data.month.toString().padLeft(2, '0')}, '
                '${hora(data.hour, data.minute)}',
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ),
          if (d.temPendencias)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Documento emitido com dados de cadastro incompletos. Isso '
                'não afeta a sua compra.',
                style: AppTypography.bodySmall.copyWith(color: p.fg2),
              ),
            ),
          if (d.motivoRecusa != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                d.motivoRecusa!,
                style: AppTypography.bodySmall.copyWith(color: p.bad),
              ),
            ),
          if (d.temConteudo || d.situacao.reemitivel) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (d.temConteudo) ...[
                  Expanded(
                    child: JButton(
                      'Ver',
                      kind: JButtonKind.alt,
                      size: JButtonSize.medium,
                      icon: Icons.visibility_rounded,
                      onPressed: aoVer,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: JButton(
                      'Baixar PDF',
                      kind: JButtonKind.alt,
                      size: JButtonSize.medium,
                      icon: Icons.ios_share_rounded,
                      loading: c.compartilhando == d.id,
                      onPressed: c.compartilhando != null
                          ? null
                          : () => unawaited(c.compartilharPdf(d)),
                    ),
                  ),
                ],
                if (d.situacao.reemitivel && !d.temConteudo)
                  Expanded(child: _Reemitir(controller: c)),
              ],
            ),
            if (d.situacao.reemitivel && d.temConteudo) ...[
              const SizedBox(height: 8),
              _Reemitir(controller: c),
            ],
          ],
        ],
      ),
    );
  }
}

class _Reemitir extends StatelessWidget {
  const _Reemitir({required this.controller});

  final DocumentosController controller;

  @override
  Widget build(BuildContext context) => JButton(
    'Tentar emitir de novo',
    size: JButtonSize.medium,
    icon: Icons.refresh_rounded,
    loading: controller.reemitindo,
    onPressed: controller.reemitindo
        ? null
        : () => unawaited(controller.reemitir()),
  );
}

class _Dado extends StatelessWidget {
  const _Dado(this.rotulo, this.valor, {this.monoespaco = true});

  final String rotulo;
  final String valor;
  final bool monoespaco;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: AppTypography.bodySmall.copyWith(color: p.fg2)),
          Text(
            valor,
            style: AppTypography.bodyMedium.copyWith(
              color: p.fg,
              fontFamilyFallback: monoespaco
                  ? const ['monospace', 'Courier']
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// O documento aberto na tela: os dados, o arquivo (XML ou JSON) e a marca de
/// simulação por cima. Compartilhar o PDF ou o arquivo vai pela folha do
/// sistema.
class _VisualizadorDoDocumento extends StatefulWidget {
  const _VisualizadorDoDocumento({
    required this.documento,
    required this.controller,
    required this.oferta,
  });

  final DocumentoDaCompra documento;
  final DocumentosController controller;
  final Oferta oferta;

  @override
  State<_VisualizadorDoDocumento> createState() =>
      _VisualizadorDoDocumentoState();
}

class _VisualizadorDoDocumentoState extends State<_VisualizadorDoDocumento> {
  ConteudoDoDocumento? _conteudo;
  String? _erro;
  bool _carregando = true;

  DocumentoDaCompra get d => widget.documento;

  @override
  void initState() {
    super.initState();
    unawaited(_carregar());
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final c = await widget.controller.conteudoDe(d);
      if (mounted) setState(() => _conteudo = c);
    } on Object catch (e) {
      if (mounted) {
        setState(() => _erro = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = widget.controller;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      child: JSheetSurface(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JSheetHeader(
                title: d.tipo == TipoDeDocumento.nfe ? 'NF-e' : 'MTR',
                subtitle: widget.oferta.titulo,
                tag: (_conteudo?.simulado ?? d.simulado)
                    ? const SimuladoTag()
                    : null,
                onClose: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: _carregando
                    ? const JLoading(label: 'Abrindo o documento…')
                    : _erro != null
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            JBanner(tone: JTone.bad, text: _erro!),
                            const SizedBox(height: 12),
                            JButton(
                              'Tentar de novo',
                              size: JButtonSize.capsule,
                              onPressed: () => unawaited(_carregar()),
                            ),
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.only(top: 14, bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if ((_conteudo?.aviso ?? '').isNotEmpty)
                              JBanner(
                                tone: JTone.warn,
                                text: _conteudo!.aviso!,
                              ),
                            const SizedBox(height: 12),
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: p.card,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: SelectableText(
                                    _conteudo!.conteudo,
                                    style: AppTypography.bodySmall.copyWith(
                                      color: p.fg,
                                      fontFamilyFallback: const [
                                        'monospace',
                                        'Courier',
                                      ],
                                    ),
                                  ),
                                ),
                                if (_conteudo!.simulado)
                                  IgnorePointer(
                                    child: Transform.rotate(
                                      angle: -0.42,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: p.warn.withValues(
                                              alpha: 0.5,
                                            ),
                                            width: 4,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          'SIMULADO',
                                          style: AppTypography.displayMedium
                                              .copyWith(
                                                color: p.warn.withValues(
                                                  alpha: 0.5,
                                                ),
                                                letterSpacing: 2,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (c.erroDeAcao != null) ...[
                              const SizedBox(height: 10),
                              JBanner(tone: JTone.bad, text: c.erroDeAcao!),
                            ],
                          ],
                        ),
                      ),
              ),
              if (!_carregando && _erro == null)
                Padding(
                  padding: EdgeInsets.only(
                    top: 8,
                    bottom: MediaQuery.paddingOf(context).bottom + 12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      JButton(
                        'Baixar PDF',
                        size: JButtonSize.capsule,
                        icon: Icons.ios_share_rounded,
                        loading: c.compartilhando == d.id,
                        onPressed: c.compartilhando != null
                            ? null
                            : () => unawaited(c.compartilharPdf(d)),
                      ),
                      const SizedBox(height: 8),
                      JButton(
                        'Compartilhar ${d.tipo.formato}',
                        kind: JButtonKind.alt,
                        size: JButtonSize.capsule,
                        onPressed: c.compartilhando != null
                            ? null
                            : () => unawaited(c.compartilharArquivo(d)),
                      ),
                      if (_conteudo?.simulado ?? d.simulado)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Documento de exemplo, sem valor fiscal.',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodySmall.copyWith(
                              color: p.fg2,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
