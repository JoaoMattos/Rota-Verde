import 'package:flutter/material.dart';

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

/// Termos e privacidade (tela 1.10).
///
/// O texto de "Quais dados guardamos" é o da seção Privacidade das
/// Configurações da web. **Os Termos de Uso e a Política de Privacidade
/// completos ainda não existem**: na web os dois links do rodapé apontam para
/// `#`. A tela diz isso em vez de inventar texto jurídico.
class TermosScreen extends StatelessWidget {
  const TermosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const JNavBar(back: 'Voltar'),
            const JLargeTitle('Termos e privacidade'),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: JBanner(
                tone: JTone.info,
                title: 'Textos completos em preparação',
                text:
                    'Os Termos de Uso e a Política de Privacidade ainda não '
                    'foram publicados pelo Rota Verde.',
              ),
            ),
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
                  subtitle: 'contato@rotaverde.com.br',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
