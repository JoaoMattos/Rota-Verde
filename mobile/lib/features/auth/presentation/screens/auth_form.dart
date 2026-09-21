import 'package:flutter/material.dart';
import '../../../../core/api/api_exceptions.dart';
import '../../../../core/api/models/user.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../controllers/auth_controller.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

enum AuthFormKind { login, register, forgotPassword, changePassword }

class AuthValidators {
  static String? requiredField(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obrigatório.' : null;
  static String? email(String? value) =>
      requiredField(value) ??
      (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value!.trim())
          ? null
          : 'Informe um e-mail válido.');
  static String? password(String? value) =>
      requiredField(value) ??
      (value!.length >= 8 &&
              RegExp(r'[A-Z]').hasMatch(value) &&
              RegExp(r'\d').hasMatch(value) &&
              RegExp(r'[^A-Za-z0-9]').hasMatch(value)
          ? null
          : 'Use 8 caracteres, uma maiúscula, um número e um símbolo.');
}

const recoveryNotice =
    'O envio de código por e-mail está em preparação pelo servidor. Caso precise recuperar acesso imediato, entre em contato com o suporte.';

class AuthForm extends StatefulWidget {
  const AuthForm({super.key, required this.controller, required this.kind});
  final AuthController controller;
  final AuthFormKind kind;
  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  UserRole? _role;
  String? _userType;
  bool _busy = false;
  String? _message;
  TextEditingController _field(String key) =>
      _fields.putIfAbsent(key, TextEditingController.new);
  String _value(String key) => _field(key).text;
  bool get _register => widget.kind == AuthFormKind.register;
  bool get _change => widget.kind == AuthFormKind.changePassword;
  String get _title => switch (widget.kind) {
    AuthFormKind.login => 'Entrar',
    AuthFormKind.register => 'Criar conta',
    AuthFormKind.forgotPassword => 'Recuperar acesso',
    AuthFormKind.changePassword => 'Alterar senha',
  };

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final controller = widget.controller;
      switch (widget.kind) {
        case AuthFormKind.login:
          await controller.login(
            email: _value('email').trim(),
            password: _value('password'),
          );
        case AuthFormKind.register:
          await controller.register(
            name: _value('name').trim(),
            email: _value('email').trim(),
            password: _value('password'),
            role: _role!,
            address: _value('address').trim(),
            postalCode: _value('postalCode').trim(),
            number: _value('number').trim(),
            userType: _userType!,
          );
        case AuthFormKind.forgotPassword:
          await controller.repository.recoverPassword(_value('email').trim());
          _message = recoveryNotice;
        case AuthFormKind.changePassword:
          await controller.repository.changePassword(
            currentPassword: _value('currentPassword'),
            newPassword: _value('password'),
          );
          _message = 'Senha alterada com sucesso.';
          for (final field in _fields.values) {
            field.clear();
          }
      }
      if (widget.kind == AuthFormKind.login || _register) {
        _message = controller.state.message;
        if (controller.state.status == AuthStatus.unauthenticated) {
          _message =
              'Não foi possível entrar. Confira suas credenciais e tente novamente.';
        }
        if (mounted && controller.state.status == AuthStatus.authenticated) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    } catch (error) {
      _message = error is ApiException
          ? error.message
          : 'Não foi possível concluir. Tente novamente.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _input(
    String key,
    String label, {
    bool secret = false,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: TextFormField(
      controller: _field(key),
      enabled: !_busy,
      obscureText: secret,
      autocorrect: !secret,
      enableSuggestions: !secret,
      keyboardType: key == 'email'
          ? TextInputType.emailAddress
          : TextInputType.text,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(borderRadius: AppRadius.md),
      ),
      validator: validator ?? AuthValidators.requiredField,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_title)),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Rota Verde',
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (_register) _input('name', 'Nome completo'),
                  if (!_change)
                    _input('email', 'E-mail', validator: AuthValidators.email),
                  if (_change)
                    _input('currentPassword', 'Senha atual', secret: true),
                  if (widget.kind != AuthFormKind.forgotPassword)
                    _input(
                      'password',
                      _change ? 'Nova senha' : 'Senha',
                      secret: true,
                      validator: _register || _change
                          ? AuthValidators.password
                          : AuthValidators.requiredField,
                    ),
                  if (_register) ...[
                    _input(
                      'confirmation',
                      'Confirmar senha',
                      secret: true,
                      validator: (value) =>
                          AuthValidators.requiredField(value) ??
                          (value == _value('password')
                              ? null
                              : 'As senhas não coincidem.'),
                    ),
                    DropdownButtonFormField<UserRole>(
                      decoration: const InputDecoration(labelText: 'Papel'),
                      items: const [
                        DropdownMenuItem(
                          value: UserRole.gerador,
                          child: Text('Gerador de resíduo'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.comprador,
                          child: Text('Comprador'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.transportadora,
                          child: Text('Transportadora'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.cooperativa,
                          child: Text('Cooperativa'),
                        ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _role = value),
                      validator: (value) =>
                          value == null ? 'Selecione um papel.' : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Tipo de pessoa',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Pessoa Fisica',
                          child: Text('Pessoa física'),
                        ),
                        DropdownMenuItem(
                          value: 'Empresa',
                          child: Text('Empresa'),
                        ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _userType = value),
                      validator: (value) =>
                          value == null ? 'Selecione o tipo de pessoa.' : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _input('address', 'Endereço'),
                    _input('postalCode', 'CEP'),
                    _input('number', 'Número'),
                  ],
                  if (widget.kind == AuthFormKind.forgotPassword) ...[
                    Text(
                      recoveryNotice,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (_message != null ||
                      widget.controller.state.message != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _message ?? widget.controller.state.message!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'Aguarde…' : _title),
                  ),
                  if (widget.kind == AuthFormKind.login) ...[
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => RegisterScreen(
                                  controller: widget.controller,
                                ),
                              ),
                            ),
                      child: const Text('Cadastrar'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ForgotPasswordScreen(
                                  controller: widget.controller,
                                ),
                              ),
                            ),
                      child: const Text('Esqueci minha senha'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
