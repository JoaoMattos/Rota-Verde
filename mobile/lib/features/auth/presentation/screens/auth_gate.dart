import 'package:flutter/material.dart';
import '../../../../core/theme/theme_controller.dart';
import '../../../../core/widgets/server_wakeup_banner.dart';
import '../../../navigation/widgets/navigation_shell.dart';
import '../controllers/auth_controller.dart';
import 'login_screen.dart';

/// Um Navigator por sessão descarta todas as telas privadas ao expirar o token.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.controller,
    required this.themeController,
  });
  final AuthController controller;
  final ThemeController themeController;
  @override
  Widget build(BuildContext context) => ServerWakeupBanner(
    client: controller.repository.client,
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        if (state.status == AuthStatus.initial || controller.isRestoring) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final authenticated = state.status == AuthStatus.authenticated;
        return Navigator(
          key: ValueKey(authenticated),
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (context) {
              if (!authenticated) return LoginScreen(controller: controller);
              return NavigationShell(
                user: state.user!,
                roles: state.roles,
                themeController: themeController,
                authController: controller,
              );
            },
          ),
        );
      },
    ),
  );
}
