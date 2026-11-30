import 'package:flutter/material.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/app_scope.dart';
import '../../../core/ui/confirmacao.dart';
import '../../../core/ui/feedback.dart';

/// Bloquear uma pessoa: a Apple (diretriz 1.2) e a Google pedem que quem usa um
/// aplicativo com conteúdo de outras pessoas possa bloquear quem abusa.
///
/// Pergunta antes e só diz "bloqueada" depois que o servidor confirma. Devolve
/// `true` quando o bloqueio valeu. **Só chame isto com
/// `conexao.servidorBloqueia`**: sem a rota no servidor não há o que pedir.
Future<bool> mostrarBloqueio(
  BuildContext context, {
  required int usuarioId,
  required String nome,
  int? coletaId,
}) async {
  final confirmou = await confirmarEmFolha(
    context,
    titulo: 'Bloquear $nome?',
    texto:
        'Você deixa de receber as mensagens dessa pessoa, e a conversa sai da '
        'sua lista. Compras e entregas em andamento não são canceladas. Para '
        'desfazer: Configurações › Privacidade › Pessoas bloqueadas.',
    confirmar: 'Bloquear',
    continuar: 'Cancelar',
  );
  if (!confirmou || !context.mounted) return false;
  final api = AppScope.of(context).bloqueios;
  try {
    await api.bloquear(usuarioId, coletaId: coletaId);
  } on Object catch (e) {
    if (context.mounted) {
      showJToast(
        context,
        title: 'Não foi possível bloquear',
        text: e is ApiException && e.message.isNotEmpty
            ? e.message
            : 'Tente novamente.',
        tone: JTone.bad,
      );
    }
    return false;
  }
  if (context.mounted) {
    showJToast(
      context,
      title: 'Pessoa bloqueada',
      text: 'Você não recebe mais as mensagens de $nome.',
    );
  }
  return true;
}
