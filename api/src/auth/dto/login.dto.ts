import { IsEmail, IsNotEmpty, IsString } from 'class-validator';

export class LoginDto {
  @IsEmail({}, { message: 'informe um e-mail válido' })
  email: string;

  @IsString({ message: 'senha é obrigatória' })
  @IsNotEmpty({ message: 'informe a senha' })
  password: string;
}
