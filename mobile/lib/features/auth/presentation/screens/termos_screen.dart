import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/app_scope.dart';
import '../../../../core/config/env.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/lists.dart';
import '../../../../core/ui/nav.dart';

/// "Quais dados guardamos", o mesmo texto da seção Privacidade da web, aqui e
/// em Configurações > Privacidade.
const textoDosDadosGuardados =
    'Guardamos os dados do seu cadastro (nome, e-mail, endereço e documento), '
    'o histórico das suas coletas e compras, as mensagens trocadas pelo chat '
    'desta plataforma e as preferências do aplicativo. Eles existem para '
    'operar o Rota Verde: encontrar coleta, calcular frete, emitir documento '
    'fiscal e avisar você do que interessa, e não são usados para nada além '
    'disso.';

/// Abre [url] no navegador; se nada abrir, avisa em vez de falhar em silêncio.
Future<void> abrirTextoNoNavegador(BuildContext context, String url) async {
  final abridor = AppScope.of(context).abridorDeLinks;
  final abriu = await abridor.abrir(Uri.parse(url));
  if (!abriu && context.mounted) {
    showJToast(
      context,
      title: 'Não foi possível abrir a página',
      text: 'Endereço: $url',
      tone: JTone.warn,
    );
  }
}

/// Termos e privacidade (tela 1.10).
///
/// O texto de "Quais dados guardamos" é o da seção Privacidade das
/// Configurações da web. **Os Termos de Uso e a Política de Privacidade
/// completos ainda não foram publicados**: enquanto o build não trouxer o
/// endereço deles (`URL_TERMOS` e `URL_POLITICA`, ver [AppConfig]), a tela diz
/// isso em vez de inventar texto jurídico; com o endereço, ela abre a página.
class TermosScreen extends StatelessWidget {
  const TermosScreen({
    super.key,
    this.urlDosTermos = AppConfig.urlDosTermos,
    this.urlDaPolitica = AppConfig.urlDaPolitica,
  });

  final String urlDosTermos;
  final String urlDaPolitica;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final comTermos = urlDosTermos.isNotEmpty;
    final comPolitica = urlDaPolitica.isNotEmpty;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const JNavBar(back: 'Voltar'),
            const JLargeTitle('Termos e privacidade'),
            if (!comTermos && !comPolitica)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: JBanner(
                  tone: JTone.info,
                  title: 'Textos completos em preparação',
                  text:
                      'Os Termos de Uso e a Política de Privacidade ainda não '
                      'foram publicados pelo Rota Verde.',
                ),
              )
            else ...[
              JGroup(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  if (comTermos)
                    JRow(
                      title: 'Termos de Uso',
                      subtitle: 'Abre no navegador',
                      chevron: true,
                      onTap: () => unawaited(
                        abrirTextoNoNavegador(context, urlDosTermos),
                      ),
                    ),
                  if (comPolitica)
                    JRow(
                      title: 'Política de Privacidade',
                      subtitle: 'Abre no navegador',
                      chevron: true,
                      onTap: () => unawaited(
                        abrirTextoNoNavegador(context, urlDaPolitica),
                      ),
                    ),
                ],
              ),
              if (!comTermos || !comPolitica)
                JSectionFooter(
                  comTermos
                      ? 'A Política de Privacidade ainda não foi publicada.'
                      : 'Os Termos de Uso ainda não foram publicados.',
                ),
              const SizedBox(height: 16),
            ],
            const JSectionHeader('Quais dados guardamos'),
            JGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Text(
                    textoDosDadosGuardados,
                    style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                  ),
                ),
              ],
            ),
            const JGroup(
              children: [
                JRow(
                  title: 'Falar com a equipe',
                  subtitle: AppConfig.emailDeContato,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
