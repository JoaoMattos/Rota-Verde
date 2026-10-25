import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_scope.dart';
import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../mapa/data/oferta.dart';
import '../data/pagamento.dart';
import 'pagamento_controller.dart';

/// O pagamento de uma compra (telas 4.11 a 4.15).
///
/// Pagamento e documentos são **simulados** enquanto não houver provedor real:
/// a tarja SIMULADO fica no cabeçalho em todos os estados e nunca some. Todos
/// os valores vêm do servidor; a tela só os mostra.
///
/// [tipoLogistica] vale quando a entrega acabou de ser escolhida e a [oferta]
/// ainda é a de antes da escolha.
///
/// Devolve `true` se existe uma cobrança (aberta, paga ou recusada) depois de
/// fechar, para quem chamou recarregar a compra.
Future<bool> mostrarPagamento(
  BuildContext context, {
  required Oferta oferta,
  Modalidade? tipoLogistica,
}) async {
  final servicos = AppScope.of(context);
  final controller = PagamentoController(
    coletaId: oferta.id,
    tipoLogistica: tipoLogistica ?? oferta.tipoLogistica,
    compras: servicos.compras,
    pagamentos: servicos.pagamentos,
  );
  unawaited(controller.carregar());
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.j.dim,
    builder: (_) => _PagamentoFolha(controller: controller, oferta: oferta),
  );
  final mudou = controller.pagamento != null;
  controller.dispose();
  return mudou;
}

class _PagamentoFolha extends StatelessWidget {
  const _PagamentoFolha({required this.controller, required this.oferta});

  final PagamentoController controller;
  final Oferta oferta;

  String _titulo(EtapaDoPagamento e) => switch (e) {
    EtapaDoPagamento.aguardandoPix => 'Pague com Pix',
    EtapaDoPagamento.semResposta => 'Cartão sem resposta',
    EtapaDoPagamento.emCustodia =>
      controller.pagamento?.situacao == SituacaoPagamento.liberado
          ? 'Pagamento liberado'
          : 'Pagamento confirmado',
    EtapaDoPagamento.recusado => 'Pagamento recusado',
    _ => 'Pagamento da compra',
  };

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final total = c.totalCentavos;
        return PopScope(
          canPop: c.etapa != EtapaDoPagamento.processando,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.94,
            ),
            child: JSheetSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JSheetHeader(
                    title: _titulo(c.etapa),
                    subtitle:
                        oferta.titulo +
                        (total == null ? '' : ' · ${brl(total)}'),
                    tag: c.simulado ? const SimuladoTag() : null,
                    onClose: () {
                      if (c.etapa != EtapaDoPagamento.processando) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                  Expanded(child: _corpo(context)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _corpo(BuildContext context) {
    final c = controller;
    return switch (c.etapa) {
      EtapaDoPagamento.carregando => const JLoading(
        label: 'Carregando o pagamento…',
      ),
      EtapaDoPagamento.processando => const JLoading(
        label: 'Processando o pagamento…',
      ),
      EtapaDoPagamento.erro => _Erro(controller: c),
      EtapaDoPagamento.escolherMeio => _EscolherMeio(controller: c),
      EtapaDoPagamento.aguardandoPix => _AguardandoPix(controller: c),
      EtapaDoPagamento.semResposta => _SemResposta(controller: c),
      EtapaDoPagamento.emCustodia => _Confirmado(controller: c),
      EtapaDoPagamento.recusado => _Recusado(controller: c),
    };
  }
}

/// Rodapé fixo com os botões da etapa, acima da barra do sistema.
class _Rodape extends StatelessWidget {
  const _Rodape({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: 8,
      bottom: MediaQuery.paddingOf(context).bottom + 12,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          children[i],
        ],
      ],
    ),
  );
}

class _Erro extends StatelessWidget {
  const _Erro({required this.controller});

  final PagamentoController controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JBanner(
          tone: JTone.bad,
          text: controller.erro ?? 'Algo deu errado. Tente de novo.',
        ),
        const SizedBox(height: 16),
        JButton(
          'Tentar de novo',
          size: JButtonSize.capsule,
          onPressed: () => unawaited(controller.carregar()),
        ),
        const SizedBox(height: 8),
        JButton(
          'Fechar',
          kind: JButtonKind.alt,
          size: JButtonSize.capsule,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

String _apoioDoMeio(MeioDePagamento m, ProvedorDePagamento? provedor) =>
    switch (m) {
      MeioDePagamento.pix => 'Código copia e cola',
      MeioDePagamento.credito =>
        (provedor?.parcelasMaximas ?? 1) > 1
            ? 'Aceita parcelamento'
            : 'Crédito à vista',
      MeioDePagamento.debito => 'Débito à vista',
    };

class _EscolherMeio extends StatelessWidget {
  const _EscolherMeio({required this.controller});

  final PagamentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final resumo = c.resumo;
    final provedor = c.provedor;
    final aviso = (provedor?.aviso ?? '').isEmpty
        ? 'Nenhum pagamento real é processado e nenhum dinheiro é movimentado.'
        : provedor!.aviso;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JBanner(tone: JTone.info, text: aviso),
                if (c.erro != null) ...[
                  const SizedBox(height: 10),
                  JBanner(tone: JTone.bad, text: c.erro!),
                ],
                const SizedBox(height: 12),
                if (resumo != null)
                  JCells(
                    solid: true,
                    children: [
                      JRow(
                        title: 'Material',
                        value: brl(resumo.valorMaterialCentavos),
                      ),
                      JRow(
                        title: 'Frete',
                        value: resumo.freteCobradoCentavos > 0
                            ? brl(resumo.freteCobradoCentavos)
                            : 'Sem frete',
                      ),
                      JRow(
                        title: 'Taxa da plataforma',
                        value: brl(resumo.comissaoCompradorCentavos),
                      ),
                      JRow(
                        title: 'Total a pagar',
                        trailing: Text(
                          brl(resumo.totalCompradorCentavos),
                          style: AppTypography.titleMedium.copyWith(
                            color: p.fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                const JSheetHeading('Como quer pagar?'),
                for (final m in c.meiosAceitos) ...[
                  JOptionCard(
                    title: m.rotulo,
                    subtitle: _apoioDoMeio(m, provedor),
                    selected: c.meio == m,
                    onTap: () => c.escolherMeio(m),
                  ),
                  const SizedBox(height: 8),
                ],
                if (c.meio.ehCartao) ..._cartao(context, c, provedor),
              ],
            ),
          ),
        ),
        _Rodape(
          children: [
            JButton(
              c.meio == MeioDePagamento.pix
                  ? 'Gerar código Pix'
                  : 'Pagar ${c.totalCentavos == null ? '' : brl(c.totalCentavos!)}'
                        .trim(),
              size: JButtonSize.capsule,
              onPressed: c.podePagar ? () => unawaited(c.pagar()) : null,
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _cartao(
    BuildContext context,
    PagamentoController c,
    ProvedorDePagamento? provedor,
  ) {
    final cartoes = provedor?.cartoesTeste ?? const <CartaoDeTeste>[];
    final maximo = provedor?.parcelasMaximas ?? 1;
    return [
      const SizedBox(height: 4),
      const JBanner(
        tone: JTone.neutral,
        icon: Icons.lock_rounded,
        text:
            'Nenhum número de cartão é aceito, exibido ou guardado. Escolha '
            'um cenário de teste.',
      ),
      const JSheetHeading('Cartão de teste'),
      if (cartoes.isEmpty)
        const JBanner(
          tone: JTone.warn,
          text: 'Os cartões de teste não carregaram. Feche e abra de novo.',
        ),
      for (final cartao in cartoes) ...[
        JOptionCard(
          title: cartao.rotulo,
          subtitle: cartao.descricao.isEmpty ? null : cartao.descricao,
          selected: c.cartaoTeste == cartao.id,
          onTap: () => c.escolherCartaoTeste(cartao.id),
        ),
        const SizedBox(height: 8),
      ],
      if (c.meio == MeioDePagamento.credito && maximo > 1) ...[
        const JSheetHeading('Parcelas'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var n = 1; n <= maximo; n++)
              JChip(
                '${n}x',
                selected: c.parcelas == n,
                onTap: () => c.escolherParcelas(n),
              ),
          ],
        ),
      ],
    ];
  }
}

class _AguardandoPix extends StatelessWidget {
  const _AguardandoPix({required this.controller});

  final PagamentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final c = controller;
    final pix = c.pagamento?.pixCopiaECola ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (c.erro != null) ...[
                  JBanner(tone: JTone.bad, text: c.erro!),
                  const SizedBox(height: 10),
                ],
                Center(
                  child: Container(
                    width: 176,
                    height: 176,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(Icons.qr_code_2_rounded, size: 132, color: p.fg3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: p.card,
                            border: Border.all(color: p.warn, width: 2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'SIMULAÇÃO',
                            style: AppTypography.pill.copyWith(
                              color: p.warn,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Copie o código abaixo. Ele é um código de simulação e '
                  'nenhum banco o reconhece.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.cell,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    pix,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall.copyWith(color: p.fg),
                  ),
                ),
              ],
            ),
          ),
        ),
        _Rodape(
          children: [
            JButton(
              'Copiar código',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              icon: Icons.content_copy_rounded,
              onPressed: pix.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: pix));
                      if (context.mounted) {
                        showJToast(context, title: 'Código copiado');
                      }
                    },
            ),
            JButton(
              'Confirmar pagamento (simulação)',
              size: JButtonSize.capsule,
              onPressed: () => unawaited(c.confirmarPix()),
            ),
            JButton(
              'Simular pagamento recusado',
              kind: JButtonKind.alt,
              size: JButtonSize.medium,
              onPressed: () => unawaited(c.confirmarPix(aprovado: false)),
            ),
            JButton(
              'Escolher outro meio',
              kind: JButtonKind.alt,
              size: JButtonSize.medium,
              onPressed: () => unawaited(c.cancelarCobranca()),
            ),
            Text(
              'Provedor ativo: ${c.provedor?.nome ?? 'simulado'}',
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(color: p.fg2),
            ),
          ],
        ),
      ],
    );
  }
}

class _SemResposta extends StatelessWidget {
  const _SemResposta({required this.controller});

  final PagamentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              children: [
                Icon(Icons.hourglass_top_rounded, size: 54, color: p.warn),
                const SizedBox(height: 10),
                Text(
                  'O provedor não respondeu',
                  textAlign: TextAlign.center,
                  style: AppTypography.titleLarge.copyWith(color: p.fg),
                ),
                const SizedBox(height: 6),
                Text(
                  'A cobrança continua aberta e nada foi confirmado. Você '
                  'pode cancelar e escolher outro meio.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                if (controller.erro != null) ...[
                  const SizedBox(height: 12),
                  JBanner(tone: JTone.bad, text: controller.erro!),
                ],
              ],
            ),
          ),
        ),
        _Rodape(
          children: [
            JButton(
              'Cancelar a cobrança',
              size: JButtonSize.capsule,
              onPressed: () => unawaited(controller.cancelarCobranca()),
            ),
            JButton(
              'Fechar',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}

class _Confirmado extends StatelessWidget {
  const _Confirmado({required this.controller});

  final PagamentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final pag = controller.pagamento!;
    final liberado = pag.situacao == SituacaoPagamento.liberado;
    final cartao = pag.cartaoFinal == null
        ? null
        : '${pag.cartaoBandeira ?? 'Cartão'} final ${pag.cartaoFinal}'
              '${(pag.cartaoParcelas ?? 1) > 1 ? ' · ${pag.cartaoParcelas}x' : ''}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.tintBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.lock_rounded, size: 38, color: p.tint),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  liberado
                      ? 'O valor foi liberado ao vendedor.'
                      : 'O valor ficou em custódia. O transporte já pode '
                            'seguir.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                const SizedBox(height: 16),
                JCells(
                  solid: true,
                  children: [
                    JRow(
                      title: liberado ? 'Liberado' : 'Em custódia',
                      value: brl(pag.valorTotalCentavos),
                    ),
                    if (!liberado)
                      const JRow(
                        title: 'Liberado ao vendedor',
                        value: 'quando você confirmar o recebimento',
                      ),
                    JRow(title: 'Meio', value: cartao ?? pag.meio.rotulo),
                  ],
                ),
              ],
            ),
          ),
        ),
        _Rodape(
          children: [
            JButton(
              'Acompanhar a compra',
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}

class _Recusado extends StatelessWidget {
  const _Recusado({required this.controller});

  final PagamentoController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final motivo = controller.pagamento?.motivoRecusa;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.badBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.credit_card_off_rounded,
                      size: 38,
                      color: p.bad,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'O provedor recusou a cobrança. Nenhum valor foi cobrado.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                if (motivo != null && motivo.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  JBanner(tone: JTone.bad, text: motivo),
                ],
                const SizedBox(height: 10),
                Text(
                  'Enquanto o pagamento não for confirmado, o transporte não '
                  'segue.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(color: p.fg2),
                ),
              ],
            ),
          ),
        ),
        _Rodape(
          children: [
            JButton(
              'Tentar outro meio',
              size: JButtonSize.capsule,
              onPressed: () => unawaited(controller.tentarOutroMeio()),
            ),
            JButton(
              'Pagar depois',
              kind: JButtonKind.alt,
              size: JButtonSize.capsule,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}
