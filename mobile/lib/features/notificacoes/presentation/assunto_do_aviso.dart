import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/ui/feedback.dart';
import '../../mapa/data/oferta.dart';
import '../../mensagens/presentation/conversa_screen.dart';
import '../../relatorios/data/recolha.dart';
import '../../relatorios/presentation/recolha_detalhe_screen.dart';
import '../../shell/models/modos.dart';
import '../data/aviso.dart';

/// Troca para a aba [aba] do modo ativo e diz se conseguiu (a aba pode não
/// existir no modo em que a pessoa está).
typedef IrParaAba = bool Function(AbaId aba);

/// A aba onde a pessoa resolve uma recolha em aberto, pelo papel dela nela.
AbaId abaDaRecolha(PapelNaRecolha papel) => switch (papel) {
  PapelNaRecolha.vendeu => AbaId.vender,
  PapelNaRecolha.comprou => AbaId.comprar,
  PapelNaRecolha.transportou => AbaId.rota,
};

/// Leva a pessoa ao assunto de um aviso (tocar num aviso, na central ou no
/// banner).
///
/// Todo aviso de coleta traz o `coletaId`, mas **o papel da pessoa nela não
/// vem no aviso**: o mesmo tipo ("compra aceita", "pagamento confirmado") chega
/// ao vendedor e ao comprador, e cada um resolve em uma aba. Por isso o app lê a
/// coleta (`GET /coletas/:id`) e vê quem a pessoa é nela:
///
/// - mensagem nova abre a conversa; coleta nova abre o Mapa;
/// - recolha **em aberto** abre a aba onde ela se resolve (Vender, Comprar ou
///   Rota), se a aba existe no modo atual;
/// - recolha concluída ou cancelada (ou aba que não existe) abre a ficha da
///   recolha, com os valores, os documentos e a conversa;
/// - coleta de que a pessoa não participa mais, ou que não existe, diz isso.
///
/// [irParaAba] vem de quem enxerga o shell; sem ele, a ficha da recolha é o
/// destino. [voltar] é o texto do botão de voltar da ficha.
Future<void> abrirAssuntoDoAviso(
  BuildContext context,
  Aviso aviso, {
  required User usuario,
  IrParaAba? irParaAba,
  String voltar = 'Voltar',
}) async {
  final coletaId = aviso.coletaId;
  if (coletaId == null) return;
  final servicos = AppScope.of(context);
  final navegador = Navigator.of(context);

  if (aviso.tipo == 'mensagem_chat') {
    await mostrarConversa(context, coletaId: coletaId, usuarioId: usuario.id);
    return;
  }
  if (aviso.tipo == 'nova_coleta') {
    if (irParaAba?.call(AbaId.mapa) ?? false) {
      navegador.popUntil((r) => r.isFirst);
    }
    return;
  }

  Recolha? recolha;
  try {
    final r = await servicos.coletas.getColetaById(coletaId);
    if (r is Map) {
      recolha = Recolha.de(
        Oferta.fromJson(r.cast<String, dynamic>()),
        usuario.id,
      );
    }
  } on Object {
    if (context.mounted) {
      showJToast(
        context,
        title: 'Não foi possível abrir',
        text: 'Tente de novo em instantes.',
        tone: JTone.bad,
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (recolha == null) {
    showJToast(
      context,
      title: 'Este aviso não está mais disponível',
      text: 'Você não participa mais desta coleta.',
      tone: JTone.warn,
    );
    return;
  }
  if (recolha.grupo == GrupoDeRecolha.pendente &&
      (irParaAba?.call(abaDaRecolha(recolha.papel)) ?? false)) {
    navegador.popUntil((r) => r.isFirst);
    return;
  }
  unawaited(
    navegador.push<void>(
      MaterialPageRoute(
        builder: (_) => RecolhaDetalheScreen(
          recolha: recolha!,
          usuarioId: usuario.id,
          voltar: voltar,
        ),
      ),
    ),
  );
}
