import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/env.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../auth/presentation/screens/termos_screen.dart';
import 'excluir_conta_screen.dart';

/// Privacidade (tela 11.8): quais dados o aplicativo guarda e para quê, com o
/// mesmo texto da web, o caminho para os termos e **excluir a conta**
/// ([ExcluirContaScreen]).
///
/// **Exportar os meus dados não existe**: depende do registro de consentimentos
/// (LGPD), que ainda não foi implementado. A tela diz isso como "previsto", sem
/// botão que não faz nada. Os Termos de Uso e a Política de Privacidade
/// completos também não foram publicados; a tela de termos diz isso.
class PrivacidadeScreen extends StatelessWidget {
  const PrivacidadeScreen({
    super.key,
    this.urlDosTermos = AppConfig.urlDosTermos,
    this.urlDaPolitica = AppConfig.urlDaPolitica,
  });

  static const contato = AppConfig.emailDeContato;

  /// Os endereços públicos dos textos, quando o build os traz. Sem eles, a
  /// linha leva à tela que diz que os textos ainda não foram publicados.
  final String urlDosTermos;
  final String urlDaPolitica;

  void _termos(BuildContext context, String url) {
    if (url.isNotEmpty) {
      unawaited(abrirTextoNoNavegador(context, url));
      return;
    }
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TermosScreen(
            urlDosTermos: urlDosTermos,
            urlDaPolitica: urlDaPolitica,
          ),
        ),
      ),
    );
  }

  void _excluirConta(BuildContext context) => unawaited(
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const ExcluirContaScreen())),
  );

  Future<void> _copiarContato(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: contato));
    if (context.mounted) showJToast(context, title: 'E-mail copiado');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + 24,
          ),
          children: [
            const JNavBar(back: 'Configurações'),
            const JLargeTitle(
              'Privacidade',
              subtitle: 'Quais dados guardamos.',
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    textoDosDadosGuardados,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                ),
              ],
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: [
                JRow(
                  title: 'Termos de Uso',
                  subtitle: urlDosTermos.isEmpty ? null : 'Abre no navegador',
                  chevron: true,
                  onTap: () => _termos(context, urlDosTermos),
                ),
                JRow(
                  title: 'Política de Privacidade',
                  subtitle: urlDaPolitica.isEmpty ? null : 'Abre no navegador',
                  chevron: true,
                  onTap: () => _termos(context, urlDaPolitica),
                ),
              ],
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: [
                JRow(
                  title: 'Dúvida sobre seus dados?',
                  subtitle: contato,
                  trailing: Icon(
                    Icons.content_copy_rounded,
                    size: 20,
                    color: p.tint,
                  ),
                  onTap: () => unawaited(_copiarContato(context)),
                ),
              ],
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: [
                JRow(
                  title: 'Excluir minha conta',
                  destructive: true,
                  chevron: true,
                  onTap: () => _excluirConta(context),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: JBanner(
                tone: JTone.info,
                icon: Icons.science_rounded,
                title: 'Previsto',
                text:
                    'Exportar os meus dados. Depende do registro de '
                    'consentimentos (LGPD), ainda não implementado.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
