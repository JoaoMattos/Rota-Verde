import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// Recuperar senha, em três passos (telas 1.7, 1.8 e 1.9): e-mail, código de
/// seis dígitos e senha nova.
///
/// **Limite real do servidor:** hoje o código **não é enviado por e-mail**
/// (`auth.service.ts` o guarda em memória e não manda nada), então o passo do
/// código só funciona para quem recebe o código por outro meio. A tela diz
/// isso, em vez de fingir que a mensagem foi enviada.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _passo = 0;
  final _email = TextEditingController();
  final _codigo = TextEditingController();
  final _senha = TextEditingController();
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _email.dispose();
    _codigo.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _executar(Future<void> Function() acao) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await acao();
    } on ApiException catch (erro) {
      if (mounted) setState(() => _erro = erro.message);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviarCodigo() async {
    final erro = AuthValidators.email(_email.text);
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    await _executar(() async {
      await widget.controller.repository.recoverPassword(_email.text.trim());
      if (mounted) setState(() => _passo = 1);
    });
  }

  Future<void> _verificar() async {
    if (_codigo.text.length != 6) {
      setState(() => _erro = 'Digite os 6 dígitos do código.');
      return;
    }
    await _executar(() async {
      await widget.controller.repository.verifyCode(
        email: _email.text.trim(),
        code: _codigo.text,
      );
      if (mounted) setState(() => _passo = 2);
    });
  }

  Future<void> _redefinir() async {
    final regras = RegrasDeSenha(_senha.text);
    if (!regras.valida) {
      setState(() => _erro = regras.faltando);
      return;
    }
    await _executar(() async {
      await widget.controller.repository.resetPassword(
        email: _email.text.trim(),
        code: _codigo.text,
        newPassword: _senha.text,
      );
      if (!mounted) return;
      showJToast(
        context,
        title: 'Senha redefinida!',
        text: 'Pode fazer o login.',
      );
      Navigator.of(context).popUntil((rota) => rota.isFirst);
    });
  }

  void _voltar() {
    if (_passo == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {
        _passo -= 1;
        _erro = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final rotuloVoltar = switch (_passo) {
      0 => 'Entrar',
      1 => 'E-mail',
      _ => 'Código',
    };
    return PopScope(
      canPop: _passo == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _voltar();
      },
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              JNavBar(back: rotuloVoltar, onBack: _voltar),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: switch (_passo) {
                  0 => _emailPasso(p),
                  1 => _codigoPasso(p),
                  _ => _senhaPasso(p),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mensagemDeErro() => _erro == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Semantics(
            liveRegion: true,
            child: JBanner(
              tone: JTone.bad,
              text: _erro!,
              icon: Icons.error_rounded,
            ),
          ),
        );

  Widget _emailPasso(JPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AuthHeader(
        icon: Icons.lock_reset_rounded,
        title: 'Recuperar senha',
        subtitle: 'Informe seu e-mail para redefinir a senha.',
      ),
      const SizedBox(height: 22),
      JFieldGroup(
        children: [
          JTextField(
            label: 'E-mail',
            controller: _email,
            enabled: !_ocupado,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => unawaited(_enviarCodigo()),
          ),
        ],
      ),
      _mensagemDeErro(),
      const SizedBox(height: 18),
      JButton(
        'Enviar código',
        size: JButtonSize.capsule,
        loading: _ocupado,
        onPressed: _enviarCodigo,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Passo 1 de 3',
          textAlign: TextAlign.center,
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
    ],
  );

  Widget _codigoPasso(JPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AuthHeader(
        icon: Icons.mark_email_read_rounded,
        title: 'Verificar código',
        subtitle: 'Digite o código de 6 dígitos de ${_email.text.trim()}.',
      ),
      const SizedBox(height: 26),
      OtpField(
        controller: _codigo,
        enabled: !_ocupado,
        onChanged: (_) => setState(() {}),
      ),
      _mensagemDeErro(),
      const SizedBox(height: 22),
      JButton(
        'Verificar',
        size: JButtonSize.capsule,
        loading: _ocupado,
        onPressed: _codigo.text.length == 6 ? _verificar : null,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Passo 2 de 3',
          textAlign: TextAlign.center,
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
      const SizedBox(height: 14),
      const JBanner(
        tone: JTone.warn,
        title: 'Envio por e-mail pendente',
        text: recoveryNotice,
      ),
    ],
  );

  Widget _senhaPasso(JPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AuthHeader(
        icon: Icons.key_rounded,
        title: 'Definir nova senha',
        subtitle: 'Crie uma senha forte e segura.',
      ),
      const SizedBox(height: 22),
      JFieldGroup(
        children: [
          SenhaField(
            label: 'Nova senha',
            controller: _senha,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => unawaited(_redefinir()),
          ),
        ],
      ),
      RequisitosDeSenha(_senha.text),
      _mensagemDeErro(),
      const SizedBox(height: 20),
      JButton(
        'Redefinir senha',
        size: JButtonSize.capsule,
        loading: _ocupado,
        onPressed: _redefinir,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Passo 3 de 3',
          textAlign: TextAlign.center,
          style: AppTypography.bodySmall.copyWith(color: p.fg2),
        ),
      ),
    ],
  );
}

/// Seis caixas de dígito (`otp` no desenho) sobre um campo de texto invisível,
/// que é quem recebe o teclado, a colagem e o preenchimento automático.
class OtpField extends StatefulWidget {
  const OtpField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.onChanged,
    this.length = 6,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final int length;

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  final _foco = FocusNode();

  @override
  void initState() {
    super.initState();
    _foco.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final texto = widget.controller.text;
    return Semantics(
      textField: true,
      label: 'Código de ${widget.length} dígitos',
      child: GestureDetector(
        onTap: _foco.requestFocus,
        child: Stack(
          children: [
            Row(
              children: [
                for (var i = 0; i < widget.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(12),
                        border:
                            _foco.hasFocus &&
                                i == texto.length.clamp(0, widget.length - 1)
                            ? Border.all(color: p.tint, width: 2)
                            : null,
                      ),
                      child: Text(
                        i < texto.length ? texto[i] : '',
                        style: AppTypography.displayMedium.copyWith(
                          color: p.fg,
                          fontSize: 26,
                          height: 1,
                          fontVariations: const [FontVariation('wght', 600)],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: widget.controller,
                  focusNode: _foco,
                  enabled: widget.enabled,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: widget.length,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) {
                    setState(() {});
                    widget.onChanged?.call(v);
                  },
                  decoration: const InputDecoration(counterText: ''),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
