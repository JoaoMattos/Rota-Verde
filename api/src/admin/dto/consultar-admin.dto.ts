import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
} from 'class-validator';
import { PERIODOS, Periodo } from '../periodo';

/**
 * Parâmetros de consulta do painel de administração.
 *
 * Valem as regras de sempre: o `ValidationPipe` global roda com
 * `whitelist: true`, então query param sem decorator some em silêncio — e o
 * filtro "não funcionava" sem erro nenhum.
 */

export class ConsultarPeriodoDto {
  @IsOptional()
  @IsIn(PERIODOS, { message: 'periodo deve ser 24h, 7d, 30d ou 12m' })
  periodo?: Periodo;
}

/**
 * `?apenasAdmin=false` TEM DE VIRAR `false`.
 *
 * Com `enableImplicitConversion` ligado no `main.ts`, o class-transformer
 * converte a string "false" com `Boolean("false")`, que é `true`: o filtro
 * ficaria sempre ligado. Lendo de `obj` (o objeto original, ainda cru), o
 * valor é comparado como texto.
 */
const textoParaBooleano = ({ obj, key }: { obj: any; key: string }) => {
  const bruto = obj[key];
  return bruto === true || bruto === 'true' || bruto === '1';
};

export class ConsultarAuditoriaDto {
  /** Lista separada por vírgula: `login,criar`. Valores desconhecidos são ignorados. */
  @IsOptional()
  @IsString()
  @MaxLength(200)
  acoes?: string;

  @IsOptional()
  @IsString()
  @MaxLength(100)
  entidade?: string;

  /** Nome ou e-mail de quem agiu. */
  @IsOptional()
  @IsString()
  @MaxLength(120)
  ator?: string;

  @IsOptional()
  @IsString()
  @MaxLength(45)
  ip?: string;

  @IsOptional()
  @IsDateString({}, { message: 'desde deve ser uma data ISO' })
  desde?: string;

  @IsOptional()
  @IsDateString({}, { message: 'ate deve ser uma data ISO' })
  ate?: string;

  @IsOptional()
  @Transform(textoParaBooleano)
  @IsBoolean()
  apenasAdmin?: boolean;

  @IsOptional()
  @Transform(textoParaBooleano)
  @IsBoolean()
  apenasFalhas?: boolean;

  @IsOptional()
  @IsInt()
  @Min(1)
  pagina?: number;

  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(200)
  tamanho?: number;
}
