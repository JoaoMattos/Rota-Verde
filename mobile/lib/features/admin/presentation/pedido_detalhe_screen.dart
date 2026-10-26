import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../data/pedidos.dart';
import '../data/secao.dart';
import 'consulta_admin.dart';
import 'detalhe_admin_screen.dart';
import 'documentos_do_pedido_admin.dart';
import 'widgets/admin_widgets.dart';

/// "PED-000012": o número do pedido como o servidor o escreve.
String numeroDoPedidoDe(int id) => 'PED-${id.toString().padLeft(6, '0')}';

/// O pedido inteiro, em nove abas (Geral, Vendedor, Comprador, Transporte,
/// Entrega, Pagamento, Comissão, Documentos e Histórico), com o andamento no
/// alto. Só leitura; o que o painel baixa (PDF, XML, JSON) sai pela folha de
/// compartilhamento do sistema.
class PedidoDetalheScreen extends StatefulWidget {
  const PedidoDetalheScreen({super.key, required this.id});

  final int id;

  @override
  State<PedidoDetalheScreen> createState() => _PedidoDetalheScreenState();
}

class _PedidoDetalheScreenState extends State<PedidoDetalheScreen> {
  DocumentosDoPedidoAdmin? _docs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final servicos = AppScope.of(context);
    _docs ??= DocumentosDoPedidoAdmin(
      api: servicos.admin,
      compartilhador: servicos.compartilhador,
      pedidoId: widget.id,
      numeroDoPedido: numeroDoPedidoDe(widget.id),
    );
  }

  @override
  void dispose() {
    _docs?.dispose();
    super.dispose();
  }

  Future<void> _baixar(
    BuildContext context,
    PedidoDetalhe dados,
    AcaoAdmin acao,
  ) async {
    final docs = _docs!;
    final deu = await docs.compartilhar(acao.chave);
    if (!context.mounted || deu || docs.erro == null) return;
    showJToast(
      context,
      title: 'Não foi possível baixar',
      text: docs.erro,
      tone: JTone.bad,
    );
  }

  @override
  Widget build(BuildContext context) {
    final numero = numeroDoPedidoDe(widget.id);
    return DetalheAdminScreen<PedidoDetalhe>(
      rotuloDaTela: 'Pedido',
      tituloPadrao: numero,
      criarConsulta: (s) => ConsultaAdmin(
        buscar: () => s.admin.pedido(widget.id),
        ler: PedidoDetalhe.fromJson,
        mensagemDeErro: 'Não foi possível carregar o pedido. Tente novamente.',
      ),
      titulo: (d) => d.numero,
      subtitulo: (d) => d.subtitulo,
      cabecalho: (d) => [d.situacao],
      blocos: (context, d, _) => [
        if (d.status.isNotEmpty) FluxoDoPedido(etapas: d.fluxo),
      ],
      abas: [for (final a in AbaDoPedido.values) a.rotulo],
      secoes: (d, i) => d.secoes(AbaDoPedido.values[i]),
      aoAcao: _baixar,
    );
  }
}

/// O andamento do pedido, etapa por etapa: o que já foi feito, onde está e o
/// que falta. Cada etapa diz a situação em palavras; o ícone só reforça.
class FluxoDoPedido extends StatelessWidget {
  const FluxoDoPedido({super.key, required this.etapas});

  final List<EtapaDoFluxo> etapas;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    if (etapas.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloDeBloco('Andamento'),
        CartaoAdmin(
          child: Column(
            children: [
              for (var i = 0; i < etapas.length; i++)
                _Etapa(etapas[i], ultima: i == etapas.length - 1, palette: p),
            ],
          ),
        ),
      ],
    );
  }
}

class _Etapa extends StatelessWidget {
  const _Etapa(this.etapa, {required this.ultima, required this.palette});

  final EtapaDoFluxo etapa;
  final bool ultima;
  final JPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final (icone, cor) = switch (etapa.situacao) {
      'feita' => (Icons.check_circle_rounded, p.tint),
      'atual' =>
        etapa.cancelada
            ? (Icons.cancel_rounded, p.bad)
            : (Icons.radio_button_checked_rounded, p.blue),
      'nao_se_aplica' => (Icons.remove_circle_outline_rounded, p.fg3),
      'pulada' => (Icons.help_outline_rounded, p.warn),
      _ => (Icons.radio_button_unchecked_rounded, p.fg3),
    };
    final apagada =
        etapa.situacao == 'pendente' || etapa.situacao == 'nao_se_aplica';
    return Semantics(
      label: '${etapa.rotulo}: ${etapa.texto}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 26,
              child: Column(
                children: [
                  Icon(icone, size: 22, color: cor),
                  if (!ultima)
                    Expanded(child: Container(width: 2, color: p.sep)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: ultima ? 0 : 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            etapa.rotulo,
                            style: AppTypography.bodyMedium.copyWith(
                              color: apagada ? p.fg2 : p.fg,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                            ),
                          ),
                          if (etapa.descricao != null)
                            Text(
                              etapa.descricao!,
                              style: AppTypography.bodySmall.copyWith(
                                color: p.fg2,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      etapa.texto,
                      style: AppTypography.bodySmall.copyWith(color: cor),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
