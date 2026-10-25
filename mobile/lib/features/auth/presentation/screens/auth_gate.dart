import 'package:flutter/material.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/widgets/server_wakeup_banner.dart';
import '../../../shell/widgets/app_shell.dart';
import '../controllers/auth_controller.dart';
import 'boas_vindas_screen.dart';

/// Decide entre a entrada (boas-vindas, login, cadastro) e o aplicativo.
///
/// Um Navigator por sessão descarta todas as telas privadas ao expirar o
/// token: a chave muda entre "autenticado" e "não", e a pilha recomeça.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.controller, this.abaBuilder});

  final AuthController controller;

  /// Troca a tela de uma aba (usado nos testes e à medida que os módulos
  /// ficam prontos).
  final AbaBuilder? abaBuilder;

  ApiClient get _client => controller.repository.client;

  @override
  Widget build(BuildContext context) => ServerWakeupBanner(
    client: _client,
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        if (state.status == AuthStatus.initial || controller.isRestoring) {
          return const Scaffold(body: JLoading());
        }
        final authenticated = state.status == AuthStatus.authenticated;
        return Navigator(
          key: ValueKey(authenticated),
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (context) {
              if (!authenticated) {
                return BoasVindasScreen(controller: controller);
              }
              return AppShell(
                user: state.user!,
                roles: state.roles,
                abaBuilder: abaBuilder ?? telaPadraoDaAba,
              );
            },
          ),
        );
      },
    ),
  );
}
