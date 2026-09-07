import { IsEmail, IsIn, IsNotEmpty, IsOptional, IsString, MaxLength, MinLength, Matches } from 'class-validator';

export const USER_TYPES = ['Pessoa Fisica', 'Empresa'] as const;

export class RegisterDto {
  @IsString({ message: 'nome completo é obrigatório' })
  @IsNotEmpty({ message: 'informe o nome completo' })
  @MaxLength(255)
  nomeCompleto: string;

  @IsEmail({}, { message: 'informe um e-mail válido' })
  email: string;

  // Espelha as regras já exibidas na tela de cadastro: 8 caracteres, uma
  // maiúscula, um número e um caractere especial. Antes eram verificadas
  // apenas no navegador, o que não impedia um cadastro feito direto na API.
  @IsString({ message: 'senha é obrigatória' })
  @MinLength(8, { message: 'a senha deve ter ao menos 8 caracteres' })
  @Matches(/[A-Z]/, { message: 'a senha deve conter ao menos uma letra maiúscula' })
  @Matches(/\d/, { message: 'a senha deve conter ao menos um número' })
  @Matches(/[^A-Za-z0-9]/, { message: 'a senha deve conter ao menos um caractere especial' })
  password: string;

  @IsOptional()
  @IsString()
  @MaxLength(14)
  cpf?: string;

  @IsOptional()
  @IsString()
  @MaxLength(18)
  cnpj?: string;

  @IsString({ message: 'endereço é obrigatório' })
  @IsNotEmpty({ message: 'informe o endereço' })
  @MaxLength(500)
  endereco: string;

  @IsString({ message: 'CEP é obrigatório' })
  @IsNotEmpty({ message: 'informe o CEP' })
  @MaxLength(10)
  cep: string;

  @IsString({ message: 'número é obrigatório' })
  @IsNotEmpty({ message: 'informe o número' })
  @MaxLength(20)
  numero: string;

  @IsIn(USER_TYPES, { message: `userType deve ser um de: ${USER_TYPES.join(', ')}` })
  userType: 'Pessoa Fisica' | 'Empresa';
}
