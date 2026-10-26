import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';

/// Cobre o aplicativo inteiro com a tela "Atualização necessária" quando o
/// servidor diz que esta versão do app é mais velha que a mínima que ele aceita
/// (`GET /health`: `app.versaoMinima`; ver [ConexaoController]).
///
/// É o motivo de o servidor informar uma versão mínima: quando a API muda de um
/// jeito que a versão instalada não entende, o app **para e pede para
/// atualizar**, em vez de quebrar no meio de uma entrega. Hoje a API não informa
/// versão mínima, então a tela não aparece.
///
/// Fica **acima** do `Navigator` (no `builder` do `MaterialApp`), então cobre
/// também as telas empilhadas, e o resto do app continua montado por baixo: nada
/// se perde, e a fila de ações segue guardada.
class AtualizacaoObrigatoria extends StatelessWidget {
  const AtualizacaoObrigatoria({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final servicos = AppScope.of(context);
    return ListenableBuilder(
      listenable: servicos.conexao,
      child: child,
      builder: (context, filho) => Stack(
        fit: StackFit.expand,
        children: [
          filho!,
          if (servicos.conexao.atualizacaoNecessaria)
            Positioned.fill(
              child: TelaDeAtualizacao(
                versaoDoApp: servicos.conexao.versaoDoApp,
                versaoMinima: servicos.conexao.versaoMinimaDoApp!,
                acoesNaFila: servicos.fila.acoes.length,
              ),
            ),
        ],
      ),
    );
  }
}

/// A tela 12.10: o que está errado, a versão instalada e a mínima, e o que fazer.
/// Não tem como fechar: sem atualizar, o app não conversa com o servidor.
class TelaDeAtualizacao extends StatelessWidget {
  const TelaDeAtualizacao({
    super.key,
    required this.versaoDoApp,
    required this.versaoMinima,
    this.acoesNaFila = 0,
  });

  final String versaoDoApp;
  final String versaoMinima;
  final int acoesNaFila;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cores = coresDoTom(p, JTone.warn);
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Column(
              children: [
                const Spacer(flex: 2),
                Container(
                  width: 84,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cores.fundo,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.system_update_rounded,
                    size: 44,
                    color: cores.texto,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Atualize o Rota Verde',
                  textAlign: TextAlign.center,
                  style: AppTypography.displayMedium.copyWith(color: p.fg),
                ),
                const SizedBox(height: 8),
                Text(
                  'Esta versão do app não conversa mais com o servidor. '
                  'Atualize para continuar de onde parou.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                ),
                const SizedBox(height: 24),
                JGroup(
                  margin: EdgeInsets.zero,
                  children: [
                    JRow(title: 'Sua versão', value: versaoDoApp),
                    JRow(title: 'Mínima aceita', value: versaoMinima),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Abra a Google Play ou a App Store e atualize o Rota Verde.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: p.fg),
                ),
                if (acoesNaFila > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    acoesNaFila == 1
                        ? 'A ação que está na fila continua guardada e é '
                              'enviada depois da atualização.'
                        : 'As $acoesNaFila ações que estão na fila continuam '
                              'guardadas e são enviadas depois da atualização.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(color: p.fg2),
                  ),
                ],
                const Spacer(flex: 3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
