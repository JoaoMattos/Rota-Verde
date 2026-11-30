import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';
import '../data/pagamento.dart';
import 'modalidade_textos.dart';

/// A conta que o servidor fechou, linha por linha: material, frete, taxa da
/// plataforma e total. **Só mostra**: os números são os do servidor
/// (`resumoFinanceiro` no pagamento, `previaFechamento` no checkout).
class ResumoDoFechamento extends StatelessWidget {
  const ResumoDoFechamento(
    this.resumo, {
    super.key,
    this.rotuloDoTotal = 'Total a pagar',
  });

  final ResumoFinanceiro resumo;
  final String rotuloDoTotal;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JCells(
      solid: true,
      children: [
        JRow(title: 'Material', value: brl(resumo.valorMaterialCentavos)),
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
          title: rotuloDoTotal,
          trailing: Text(
            brl(resumo.totalCompradorCentavos),
            style: AppTypography.titleMedium.copyWith(color: p.fg),
          ),
        ),
      ],
    );
  }
}

/// O transporte no checkout, para as janelas nos três modos novos:
///
/// - **modo do comprador**: a pergunta "Você tem transporte próprio?". Sim é
///   retirada (o frete não entra no total); não é transportadora (o frete
///   entra e, depois do pagamento, abre a solicitação às transportadoras);
/// - **transportadora** e **vendedor**: sem pergunta, só a frase de quem
///   transporta.
///
/// Embaixo, a conta prévia do servidor para a escolha de agora: trocar a
/// resposta troca o total na hora, sem nenhuma conta no app.
class TransporteDoCheckout extends StatelessWidget {
  const TransporteDoCheckout({
    super.key,
    required this.modo,
    required this.oferta,
    required this.escolhida,
    required this.onEscolher,
    this.previa,
  });

  final ModoDeTransporte modo;
  final Oferta oferta;

  /// A modalidade que vale agora (no modo do comprador, `null` até responder).
  final Modalidade? escolhida;
  final ValueChanged<Modalidade> onEscolher;

  /// A conta prévia da modalidade que vale agora.
  final ResumoFinanceiro? previa;

  @override
  Widget build(BuildContext context) {
    final frete = oferta.freteCentavos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (modo == ModoDeTransporte.comprador) ...[
          const JSheetHeading('Você tem transporte próprio?'),
          JOptionCard(
            title: 'Sim, eu busco',
            subtitle:
                'Você busca o material com transporte próprio. O frete não '
                'entra no total.',
            selected: escolhida == Modalidade.retirada,
            onTap: () => onEscolher(Modalidade.retirada),
          ),
          const SizedBox(height: 8),
          JOptionCard(
            title: 'Não, quero uma transportadora',
            subtitle:
                'Uma transportadora parceira leva o material. '
                '${frete == null ? 'O frete' : 'O frete de ${brl(frete)}'} '
                'entra no total.',
            selected: escolhida == Modalidade.terceirizada,
            onTap: () => onEscolher(Modalidade.terceirizada),
          ),
        ] else ...[
          const JSheetHeading('Quem faz o transporte'),
          JBanner(
            tone: JTone.info,
            icon: Icons.local_shipping_rounded,
            text: quemTransporta(modo.modalidades.single),
          ),
        ],
        if (previa != null) ...[
          const SizedBox(height: 10),
          ResumoDoFechamento(previa!, rotuloDoTotal: 'Total'),
        ],
      ],
    );
  }
}
