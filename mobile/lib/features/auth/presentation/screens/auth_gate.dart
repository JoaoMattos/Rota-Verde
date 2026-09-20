import 'package:flutter/material.dart';
import '../../../../core/theme/app_spacing.dart';
import '../controllers/auth_controller.dart';
import 'change_password_screen.dart';
import 'login_screen.dart';

/// Um Navigator por sessão descarta todas as telas privadas ao expirar o token.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.controller});
  final AuthController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.state;
      if (state.status == AuthStatus.initial || controller.isRestoring) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final authenticated = state.status == AuthStatus.authenticated;
      return Navigator(
        key: ValueKey(authenticated),
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (context) {
            if (!authenticated) return LoginScreen(controller: controller);
            return Scaffold(
              appBar: AppBar(title: const Text('Rota Verde')),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    Text(
                      'Olá, ${state.user!.nomeCompleto}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Papéis: ${state.roles.map((role) => role.name).join(', ')}',
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ChangePasswordScreen(controller: controller),
                        ),
                      ),
                      child: const Text('Alterar senha'),
                    ),
                    TextButton(
                      onPressed: controller.logout,
                      child: const Text('Sair'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
