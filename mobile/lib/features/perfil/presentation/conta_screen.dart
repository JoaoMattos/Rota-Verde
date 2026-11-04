import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/models/user.dart';
import '../../../core/app_scope.dart';
import '../../../core/theme/j_palette.dart';
import '../../../core/ui/lists.dart';
import '../../../core/ui/nav.dart';
import '../../auth/presentation/screens/change_password_screen.dart';
import '../data/perfil.dart';
import 'editar_perfil_screen.dart';

/// Conta (tela 11.4): o e-mail e o documento (só leitura), o atalho para editar
/// o perfil e a troca de senha.
///
/// Os dados vêm da sessão (`AuthController`), que se atualiza sozinha depois de
/// uma edição, então o que aparece aqui nunca fica para trás.
class ContaScreen extends StatelessWidget {
  const ContaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final servicos = AppScope.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: servicos.auth,
          builder: (context, _) {
            final usuario = servicos.auth.state.user;
            final perfil = usuario == null ? null : PerfilDaConta(usuario);
            return ListView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 24,
              ),
              children: [
                const JNavBar(back: 'Configurações'),
                const JLargeTitle('Conta'),
                if (perfil != null) ...[
                  JGroup(
                    children: [
                      JRow(title: 'E-mail', value: perfil.usuario.email),
                      if (perfil.documento != null)
                        JRow(
                          title: perfil.rotuloDoDocumento,
                          value: perfil.documento,
                        ),
                      JRow(
                        title: 'Editar perfil',
                        chevron: true,
                        onTap: () => unawaited(
                          Navigator.of(context).push<User>(
                            MaterialPageRoute(
                              builder: (_) =>
                                  EditarPerfilScreen(usuario: perfil.usuario),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const JSectionFooter(
                    'O e-mail é o seu acesso e não se altera por aqui.',
                  ),
                ],
                const SizedBox(height: 12),
                const JSectionHeader('Senha'),
                JGroup(
                  children: [
                    JRow(
                      title: 'Alterar senha',
                      chevron: true,
                      onTap: () => unawaited(
                        Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                ChangePasswordScreen(controller: servicos.auth),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const JSectionFooter(
                  'Trocar a senha não desconecta os outros aparelhos.',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
