import { IsNotEmpty, IsString } from 'class-validator';
import { RegraSenha } from './regra-senha';

/**
 * Troca de senha do usuário LOGADO (issue #31, seção Conta).
 *
 * Não confundir com `reset-password`, que é o fluxo de "esqueci minha senha":
 * aquele prova identidade por código enviado ao e-mail, porque quem o usa,
 * por definição, não consegue entrar. Este aqui prova identidade pela SENHA
 * ATUAL, porque quem o usa já está dentro — e é justamente por já estar
 * dentro que a senha atual precisa ser pedida. Ver o comentário de
 * `AuthService.alterarSenha`.
 */
export class AlterarSenhaDto {
  /**
   * SEM `RegraSenha` de propósito, e isto não é esquecimento.
   *
   * A senha atual é conferida contra o hash gravado, não contra a regra: a
   * conta pode ter sido criada antes de a regra existir, e exigir aqui que
   * ela satisfaça a regra de hoje travaria exatamente o usuário que mais
   * precisa trocar de senha.
   *
   * `IsNotEmpty` fica porque string vazia nunca é a senha de ninguém, e
   * recusá-la aqui evita uma chamada inútil ao bcrypt.
   */
  @IsString({ message: 'a senha atual é obrigatória' })
  @IsNotEmpty({ message: 'informe a senha atual' })
  senhaAtual: string;

  /**
   * A MESMA regra do cadastro, lida do mesmo arquivo. Ver `regra-senha.ts`.
   */
  @RegraSenha('a nova senha')
  novaSenha: string;
}
