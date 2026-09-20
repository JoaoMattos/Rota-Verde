import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/api/models/user.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/theme_mode_selector.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../auth/presentation/screens/change_password_screen.dart';
import '../models/nav_destination.dart';
import 'placeholder_content.dart';

/// Menu lateral com os destinos secundários, comuns aos três papéis:
/// mensagens, relatórios, perfil, tema e sair.
class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.user,
    required this.themeController,
    required this.authController,
  });

  final User user;
  final ThemeController themeController;
  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final cores = Theme.of(context).colorScheme;

    void abrirDestino(NavDestination destino) {
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(destino.label)),
            body: destino.id == NavId.perfil
                ? _PerfilContent(user: user, authController: authController)
                : PlaceholderContent(titulo: destino.label, icone: destino.icon),
          ),
        ),
      );
    }

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(color: cores.primaryContainer),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(user.nomeCompleto, style: textos.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(user.email, style: textos.bodySmall),
                ],
              ),
            ),
            for (final destino in NavCatalog.drawerDestinations)
              if (destino.id == NavId.configuracoes)
                ListTile(
                  leading: Icon(destino.icon),
                  title: Text(destino.label),
                  trailing: ThemeModeSelector(controller: themeController),
                )
              else
                ListTile(
                  leading: Icon(destino.icon),
                  title: Text(destino.label),
                  onTap: () => abrirDestino(destino),
                ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sair'),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(authController.logout());
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Conteúdo de "Meu Perfil": dados básicos e o atalho para trocar a senha,
/// herdado da tarefa #61. Some da árvore se ele desaparecesse por trás de
/// um destino genérico, então ganha corpo próprio em vez do placeholder.
class _PerfilContent extends StatelessWidget {
  const _PerfilContent({required this.user, required this.authController});

  final User user;
  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(user.nomeCompleto, style: textos.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          Text(user.email, style: textos.bodyMedium),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    ChangePasswordScreen(controller: authController),
              ),
            ),
            child: const Text('Alterar senha'),
          ),
        ],
      ),
    );
  }
}
