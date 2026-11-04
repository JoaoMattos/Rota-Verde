import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/api/api_exceptions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/fields.dart';
import '../../../../core/ui/nav.dart';
import '../controllers/auth_controller.dart';
import '../validators.dart';
import '../widgets/auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Entrar (tela 1.4): e-mail e senha, recuperação e atalho para criar conta.
/// A sessão fica guardada no armazenamento seguro do aparelho.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller, this.aviso});

  final AuthController controller;

  /// Mensagem de sucesso vinda de outra tela ("Senha redefinida!").
  final String? aviso;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  String? _erroEmail;
  String? _erroSenha;
  String? _mensagem;
  bool _ocupado = false;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_ocupado) return;
    final erroEmail = AuthValidators.email(_email.text);
    final erroSenha = AuthValidators.requiredField(_senha.text);
    setState(() {
      _erroEmail = erroEmail;
      _erroSenha = erroSenha;
      _mensagem = null;
    });
    if (erroEmail != null || erroSenha != null) return;
    setState(() => _ocupado = true);
    try {
      await widget.controller.login(
        email: _email.text.trim(),
        password: _senha.text,
      );
      final estado = widget.controller.state;
      if (!mounted) return;
      if (estado.status == AuthStatus.authenticated) {
        Navigator.of(context).popUntil((rota) => rota.isFirst);
      } else {
        setState(() {
          _mensagem =
              estado.message ??
              'Não foi possível entrar. Confira suas credenciais e tente '
                  'novamente.';
        });
      }
    } on ApiException catch (erro) {
      if (mounted) setState(() => _mensagem = erro.message);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final podeVoltar = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            JNavBar(back: podeVoltar ? 'Voltar' : null),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: AuthHeader(
                icon: Icons.eco_rounded,
                title: 'Bem-vindo de volta!',
                subtitle: 'Acesse a sua conta.',
                cheio: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.aviso != null) ...[
                    JBanner(
                      tone: JTone.ok,
                      title: widget.aviso,
                      text: 'Pode fazer o login.',
                    ),
                    const SizedBox(height: 12),
                  ] else if (widget.controller.state.sessaoExpirada) ...[
                    const AvisoDeSessaoExpirada(),
                    const SizedBox(height: 12),
                  ],
                  JFieldGroup(
                    children: [
                      JTextField(
                        label: 'E-mail',
                        controller: _email,
                        error: _erroEmail,
                        enabled: !_ocupado,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                      ),
                      SenhaField(
                        label: 'Senha',
                        controller: _senha,
                        error: _erroSenha,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => unawaited(_entrar()),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: JLink(
                        'Esqueceu sua senha?',
                        onTap: _ocupado
                            ? null
                            : () => unawaited(
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ForgotPasswordScreen(
                                      controller: widget.controller,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                  if (_mensagem != null) ...[
                    const SizedBox(height: 14),
                    Semantics(
                      liveRegion: true,
                      child: JBanner(
                        tone: JTone.bad,
                        text: _mensagem!,
                        icon: Icons.error_rounded,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  JButton(
                    'Entrar',
                    size: JButtonSize.capsule,
                    loading: _ocupado,
                    onPressed: _entrar,
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Ainda não tem conta? ',
                        style: AppTypography.bodyMedium.copyWith(color: p.fg2),
                      ),
                      JLink(
                        'Cadastre-se',
                        onTap: _ocupado
                            ? null
                            : () => unawaited(
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RegisterScreen(
                                      controller: widget.controller,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
