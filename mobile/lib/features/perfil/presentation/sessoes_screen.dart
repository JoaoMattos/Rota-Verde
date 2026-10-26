import 'package:flutter/material.dart';

import '../../../core/theme/j_palette.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../../core/ui/tiles.dart';
import '../data/dispositivo.dart';

/// Sessões (tela 11.7): encerrar o acesso em outros aparelhos. **Não
/// funciona**, e a tela diz isso: ao entrar, a pessoa recebe um token que vale
/// até expirar sozinho, e o servidor não tem como derrubá-lo antes. É melhor
/// deixar a seção visível e explicada do que esconder a limitação ou desenhar
/// um botão que não faz nada. Como na web, onde a seção também aparece
/// desabilitada.
class SessoesScreen extends StatelessWidget {
  const SessoesScreen({super.key});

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
              'Sessões',
              subtitle: 'Encerrar o acesso em outros aparelhos.',
            ),
            JGroup(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              children: [
                JRow(
                  leading: const JTile(
                    icon: Icons.smartphone_rounded,
                    size: 34,
                    radius: 9,
                    iconSize: 20,
                  ),
                  title: 'Este aparelho',
                  subtitle: '${sistemaDoAparelho()} · agora',
                  trailing: const JPill('Atual', tone: JTone.ok),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: JBanner(
                tone: JTone.info,
                text:
                    'Esta seção ainda não funciona. Ao entrar, você recebe um '
                    'token que vale até expirar sozinho, e o servidor não tem '
                    'como derrubá-lo antes. Fazer isso direito é trabalho '
                    'próprio. Preferimos deixar a seção visível e explicada a '
                    'esconder a limitação.',
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: JButton(
                'Encerrar outras sessões',
                kind: JButtonKind.alt,
                size: JButtonSize.capsule,
              ),
            ),
            const JSectionFooter(
              'Trocar a senha também não desconecta os outros aparelhos.',
            ),
          ],
        ),
      ),
    );
  }
}
