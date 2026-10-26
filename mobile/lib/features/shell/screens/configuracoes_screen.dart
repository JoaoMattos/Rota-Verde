import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/ui/fields.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../auth/presentation/screens/change_password_screen.dart';
import '../../notificacoes/presentation/preferencias_de_avisos_screen.dart';

/// Configurações (módulo 11, começo): aparência, avisos e conta. As demais
/// seções do desenho (sessões, privacidade) entram com a tarefa #73.
class ConfiguracoesScreen extends StatelessWidget {
  const ConfiguracoesScreen({
    super.key,
    required this.user,
    required this.theme,
  });

  final User user;
  final ThemeController theme;

  static const _modos = [ThemeMode.light, ThemeMode.dark, ThemeMode.system];

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final servicos = AppScope.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: theme,
          builder: (context, _) => ListView(
            children: [
              const JNavBar(back: 'Mais'),
              const JLargeTitle('Configurações'),
              const JSectionHeader('Aparência'),
              JGroup(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: JSegmented(
                      labels: const ['Claro', 'Escuro', 'Sistema'],
                      index: _modos.indexOf(theme.themeMode),
                      onChanged: (i) =>
                          unawaited(theme.setThemeMode(_modos[i])),
                    ),
                  ),
                ],
              ),
              const JSectionFooter(
                'O tema vale para o aplicativo todo, inclusive o painel de '
                'administração.',
              ),
              const SizedBox(height: 22),
              const JSectionHeader('Avisos'),
              JGroup(
                children: [
                  JRow(
                    title: 'Notificações',
                    subtitle: 'O que avisamos e o que não avisamos',
                    chevron: true,
                    onTap: () => unawaited(
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PreferenciasDeAvisosScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const JSectionHeader('Conta'),
              JGroup(
                children: [
                  JRow(title: 'E-mail', value: user.email),
                  JRow(
                    title: 'Alterar senha',
                    chevron: true,
                    onTap: () => unawaited(
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ChangePasswordScreen(controller: servicos.auth),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
