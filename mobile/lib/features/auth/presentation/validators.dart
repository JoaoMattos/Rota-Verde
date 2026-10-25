/// Validações de formulário de entrada. Só dizem o que está errado na tela; o
/// servidor valida de novo (`RegisterDto`, `regra-senha.ts`).
class AuthValidators {
  AuthValidators._();

  static String? requiredField(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obrigatório.' : null;

  static String? email(String? value) =>
      requiredField(value) ??
      (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value!.trim())
          ? null
          : 'Informe um e-mail válido.');
}

/// Aviso fixo da recuperação de senha: o servidor ainda não envia o código por
/// e-mail (`auth.service.ts` guarda o código em memória e não manda nada).
const recoveryNotice =
    'O envio de código por e-mail está em preparação pelo servidor. Caso '
    'precise recuperar acesso imediato, entre em contato com o suporte.';
