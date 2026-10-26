import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/fields.dart';
import '../../../../core/ui/tiles.dart';

/// O aviso da tela 12.4: o acesso venceu e o app levou ao login. A fila de
/// ações (se havia) fica guardada no aparelho e só a mesma conta a retoma.
class AvisoDeSessaoExpirada extends StatelessWidget {
  const AvisoDeSessaoExpirada({super.key});

  @override
  Widget build(BuildContext context) => const JBanner(
    tone: JTone.warn,
    icon: Icons.lock_clock_rounded,
    title: 'Sua sessão expirou',
    text:
        'Entre de novo para continuar. O que estava na fila de ações fica '
        'guardado e é enviado quando você entrar com a mesma conta.',
  );
}

/// As regras de senha do servidor (`regra-senha.ts`): 8 caracteres, uma
/// maiúscula, um número e um símbolo. Mostradas ao vivo, uma a uma, em vez de
/// uma frase de erro só depois de enviar.
class RegrasDeSenha {
  const RegrasDeSenha(this.senha);

  final String senha;

  bool get tamanho => senha.length >= 8;
  bool get maiuscula => RegExp(r'[A-Z]').hasMatch(senha);
  bool get numero => RegExp(r'\d').hasMatch(senha);
  bool get simbolo => RegExp(r'[^A-Za-z0-9]').hasMatch(senha);
  bool get valida => tamanho && maiuscula && numero && simbolo;

  /// Primeira regra que falta, em frase, ou `null` quando está tudo certo.
  String? get faltando {
    if (!tamanho) return 'Faltam caracteres: use pelo menos 8.';
    if (!maiuscula) return 'Falta uma letra maiúscula na senha.';
    if (!numero) return 'Falta um número na senha.';
    if (!simbolo) return 'Falta um caractere especial na senha.';
    return null;
  }
}

/// Os quatro requisitos de senha, em duas colunas, com ✓ ou ✗.
class RequisitosDeSenha extends StatelessWidget {
  const RequisitosDeSenha(this.senha, {super.key});

  final String senha;

  @override
  Widget build(BuildContext context) {
    final r = RegrasDeSenha(senha);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          _Requisito('8 caracteres', r.tamanho),
          _Requisito('Uma maiúscula', r.maiuscula),
          _Requisito('Um número', r.numero),
          _Requisito('Um caractere especial', r.simbolo),
        ],
      ),
    );
  }
}

class _Requisito extends StatelessWidget {
  const _Requisito(this.texto, this.ok);

  final String texto;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final cor = ok ? p.tint : p.fg2;
    return SizedBox(
      width: 158,
      child: Semantics(
        label: '$texto: ${ok ? 'atendido' : 'falta'}',
        excludeSemantics: true,
        child: Row(
          children: [
            Icon(
              ok ? Icons.check_circle_rounded : Icons.cancel_outlined,
              size: 17,
              color: cor,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                texto,
                style: AppTypography.footnote.copyWith(color: cor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Campo de senha com o olho para mostrar e esconder.
class SenhaField extends StatefulWidget {
  const SenhaField({
    super.key,
    required this.label,
    required this.controller,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.autofillHints = const [AutofillHints.password],
  });

  final String label;
  final TextEditingController controller;
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final Iterable<String> autofillHints;

  @override
  State<SenhaField> createState() => _SenhaFieldState();
}

class _SenhaFieldState extends State<SenhaField> {
  bool _visivel = false;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return JTextField(
      label: widget.label,
      controller: widget.controller,
      error: widget.error,
      obscure: !_visivel,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      suffix: JPressable(
        onTap: () => setState(() => _visivel = !_visivel),
        semanticLabel: _visivel ? 'Esconder senha' : 'Mostrar senha',
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Icon(
            _visivel ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            size: 20,
            color: p.fg2,
          ),
        ),
      ),
    );
  }
}

/// Cabeça das telas de entrada: quadrado com ícone, título grande e subtítulo.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.cheio = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// `true` pinta o quadrado de verde cheio (marca); `false`, de verde suave.
  final bool cheio;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        JTile(
          icon: icon,
          size: 58,
          radius: 16,
          iconSize: 32,
          background: cheio ? p.tint : p.tintBg,
          foreground: cheio ? p.tintInk : p.tint,
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: AppTypography.displayLarge.copyWith(
            color: p.fg,
            fontSize: 30,
            height: 36 / 30,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: AppTypography.callout.copyWith(color: p.fg2)),
        ],
      ],
    );
  }
}

/// Link de texto na cor da marca.
class JLink extends StatelessWidget {
  const JLink(this.text, {super.key, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => JPressable(
    onTap: onTap,
    child: Text(
      text,
      style: AppTypography.bodyMedium.copyWith(color: context.j.tint),
    ),
  );
}
