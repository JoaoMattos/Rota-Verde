import { applyDecorators } from '@nestjs/common';
import { IsString, Matches, MinLength } from 'class-validator';

/**
 * Tamanho mínimo da senha. Um lugar só.
 *
 * O valor não é novo: é o que o cadastro já exigia. Ele foi extraído para cá
 * quando a troca de senha entrou (issue #31), justamente para não virar dois
 * números — a tela de cadastro pedindo 8 e a de Configurações pedindo outra
 * coisa é como uma conta acaba com senha mais fraca do que o cadastro aceita.
 */
export const TAMANHO_MINIMO_SENHA = 8;

/**
 * A regra de senha do projeto, aplicável a qualquer DTO que receba uma.
 *
 * São as mesmas quatro exigências que a tela de cadastro já exibia e que
 * `RegisterDto` já verificava: 8 caracteres, uma maiúscula, um número e um
 * caractere especial.
 *
 * ESTE ARQUIVO EXISTE PARA QUE ELAS SEJAM AS MESMAS. Antes da troca de senha
 * havia um só lugar que validava senha, então copiar a lista para o segundo
 * lugar pareceria inofensivo. Não é: no dia em que a regra mudar, a cópia
 * esquecida vira um caminho por onde entra senha que o cadastro recusaria.
 *
 * O parâmetro `nomeCampo` entra só nas mensagens, para que o usuário leia "a
 * nova senha deve..." na tela de Configurações e "a senha deve..." no
 * cadastro.
 */
export function RegraSenha(nomeCampo = 'a senha') {
  return applyDecorators(
    IsString({ message: `${nomeCampo} é obrigatória` }),
    MinLength(TAMANHO_MINIMO_SENHA, {
      message: `${nomeCampo} deve ter ao menos ${TAMANHO_MINIMO_SENHA} caracteres`,
    }),
    Matches(/[A-Z]/, {
      message: `${nomeCampo} deve conter ao menos uma letra maiúscula`,
    }),
    Matches(/\d/, {
      message: `${nomeCampo} deve conter ao menos um número`,
    }),
    Matches(/[^A-Za-z0-9]/, {
      message: `${nomeCampo} deve conter ao menos um caractere especial`,
    }),
  );
}
