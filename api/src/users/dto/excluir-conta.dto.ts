import { IsNotEmpty, IsString, MaxLength } from 'class-validator';

/**
 * Corpo do `DELETE /users/me`.
 *
 * A senha é pedida de novo para que uma sessão esquecida aberta não apague a
 * conta. O `ValidationPipe` global roda com `whitelist: true`: campo sem
 * decorator some em silêncio.
 */
export class ExcluirContaDto {
  @IsString({ message: 'senha deve ser texto' })
  @IsNotEmpty({ message: 'Informe a senha' })
  @MaxLength(200, { message: 'senha deve ter no máximo 200 caracteres' })
  senha!: string;
}
