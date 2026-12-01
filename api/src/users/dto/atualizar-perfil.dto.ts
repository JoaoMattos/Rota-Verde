import { Transform } from 'class-transformer';
import {
  IsLatitude,
  IsLongitude,
  IsNotEmpty,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  ValidateIf,
} from 'class-validator';

/** Apara espaços antes da validação, como no cadastro do anúncio. */
const Aparar = () =>
  Transform(({ value }) => (typeof value === 'string' ? value.trim() : value));

/** Limite do "sobre": o mesmo que o app aplica na tela (500). */
export const LIMITE_DO_SOBRE = 500;

/**
 * Corpo de `PATCH /users/me`: só o que a própria pessoa edita no perfil.
 *
 * Antes a rota recebia o corpo cru (`Record<string, any>`) e o serviço tirava
 * dele uma lista de campos proibidos. Funcionava para os campos da lista, mas
 * tudo o que não estava nela ia direto para o Prisma: um campo que não existe
 * na tabela derrubava a requisição com 500, e um que existe e ninguém pensou
 * em proibir (`cpf`, `certificados`, `noAppDesde`...) era gravado como veio.
 *
 * Com o DTO, o `ValidationPipe` global (`whitelist: true`) descarta em
 * silêncio o que não está declarado aqui — inclusive `email`, que a web ainda
 * manda e que nunca foi editável por esta rota — e recusa com 400, em
 * português, o que está declarado mas veio errado.
 *
 * Os campos são exatamente os que as telas mandam: a web (`updateUser`, em
 * `frontend/js/api.js`) e o app (`EditarPerfilController.corpoDoPatch`). Os
 * tamanhos são os das colunas. `null` é aceito onde a coluna aceita, porque o
 * app manda `null` para apagar o "sobre" e a cidade de um CEP sem cadastro.
 */
export class AtualizarPerfilDto {
  // Opcional, mas NÃO aceita null: a coluna é obrigatória, e um `null` aqui
  // passaria pelo `@IsOptional` e só estouraria no banco, como 500.
  @ValidateIf((o) => o.nomeCompleto !== undefined)
  @IsString({ message: 'nome completo deve ser texto' })
  @IsNotEmpty({ message: 'informe o nome completo' })
  @MaxLength(255, { message: 'nome completo deve ter no máximo 255 caracteres' })
  @Aparar()
  nomeCompleto?: string;

  @IsOptional()
  @IsString({ message: 'telefone deve ser texto' })
  @MaxLength(20, { message: 'telefone deve ter no máximo 20 caracteres' })
  @Aparar()
  telefone?: string | null;

  @IsOptional()
  @IsString({ message: 'endereço deve ser texto' })
  @MaxLength(500, { message: 'endereço deve ter no máximo 500 caracteres' })
  @Aparar()
  endereco?: string | null;

  /** Mesmo critério do cadastro (`RegisterDto`): texto de até 10 caracteres. */
  @IsOptional()
  @IsString({ message: 'CEP deve ser texto' })
  @MaxLength(10, { message: 'CEP deve ter no máximo 10 caracteres' })
  @Aparar()
  cep?: string | null;

  @IsOptional()
  @IsString({ message: 'número deve ser texto' })
  @MaxLength(20, { message: 'número deve ter no máximo 20 caracteres' })
  @Aparar()
  numero?: string | null;

  @IsOptional()
  @IsString({ message: 'complemento deve ser texto' })
  @MaxLength(255, { message: 'complemento deve ter no máximo 255 caracteres' })
  @Aparar()
  complemento?: string | null;

  @IsOptional()
  @IsString({ message: 'cidade deve ser texto' })
  @MaxLength(100, { message: 'cidade deve ter no máximo 100 caracteres' })
  @Aparar()
  cidade?: string | null;

  @IsOptional()
  @IsString({ message: 'estado deve ser texto' })
  @Matches(/^[A-Za-z]{2}$/, { message: 'estado deve ser a sigla de duas letras (ex.: MG)' })
  estado?: string | null;

  @IsOptional()
  @IsLatitude({ message: 'latitude inválida' })
  latitude?: number | null;

  @IsOptional()
  @IsLongitude({ message: 'longitude inválida' })
  longitude?: number | null;

  @IsOptional()
  @IsString({ message: 'sobre deve ser texto' })
  @MaxLength(LIMITE_DO_SOBRE, {
    message: `sobre deve ter no máximo ${LIMITE_DO_SOBRE} caracteres`,
  })
  sobre?: string | null;
}
