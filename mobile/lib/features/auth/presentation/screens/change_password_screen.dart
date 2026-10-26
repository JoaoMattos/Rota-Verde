import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/api/api_exceptions.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/fields.dart';
import '../../../../core/ui/nav.dart';
import '../controllers/auth_controller.dart';
import '../validators.dart';
import '../widgets/auth_widgets.dart';

/// Alterar senha (Configurações > Conta). Pede a senha atual e a nova, com os
/// quatro requisitos ao vivo.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _atual = TextEditingController();
  final _nova = TextEditingController();
  final _confirmacao = TextEditingController();
  String? _erroAtual;
  String? _erroNova;
  String? _erroConfirmacao;
  String? _mensagem;
  bool _ocupado = false;

  @override
  void dispose() {
    _atual.dispose();
    _nova.dispose();
    _confirmacao.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_ocupado) return;
    final regras = RegrasDeSenha(_nova.text);
    setState(() {
      _erroAtual = AuthValidators.requiredField(_atual.text);
      _erroNova = regras.valida ? null : regras.faltando;
      // A web também pede a confirmação; o servidor não tem como conferir, e
      // uma senha digitada errada duas vezes seria uma conta trancada.
      _erroConfirmacao = _confirmacao.text == _nova.text
          ? null
          : 'A confirmação não é igual à nova senha.';
      _mensagem = null;
    });
    if (_erroAtual != null || _erroNova != null || _erroConfirmacao != null) {
      return;
    }
    setState(() => _ocupado = true);
    try {
      await widget.controller.repository.changePassword(
        currentPassword: _atual.text,
        newPassword: _nova.text,
      );
      if (!mounted) return;
      showJToast(context, title: 'Senha alterada com sucesso.');
      Navigator.of(context).maybePop();
    } on ApiException catch (erro) {
      if (mounted) setState(() => _mensagem = erro.message);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const JNavBar(back: 'Configurações'),
            const JLargeTitle('Alterar senha'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JFieldGroup(
                    children: [
                      SenhaField(
                        label: 'Senha atual',
                        controller: _atual,
                        error: _erroAtual,
                        textInputAction: TextInputAction.next,
                      ),
                      SenhaField(
                        label: 'Nova senha',
                        controller: _nova,
                        error: _erroNova,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => setState(() {}),
                      ),
                      SenhaField(
                        label: 'Confirmar nova senha',
                        controller: _confirmacao,
                        error: _erroConfirmacao,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => unawaited(_salvar()),
                      ),
                    ],
                  ),
                  RequisitosDeSenha(_nova.text),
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
                    'Alterar senha',
                    size: JButtonSize.capsule,
                    loading: _ocupado,
                    onPressed: _salvar,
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
