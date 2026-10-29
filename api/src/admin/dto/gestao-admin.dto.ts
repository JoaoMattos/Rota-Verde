import { Transform } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateIf,
} from 'class-validator';

/**
 * Parâmetros das telas Pedidos, Contas e Logs do painel.
 *
 * Mesma regra de `consultar-admin.dto.ts`: com `whitelist: true`, campo sem
 * decorator some em silêncio, e o filtro "não funciona" sem erro nenhum.
 */

export class ConsultarAnunciosDto {
  @IsOptional() @IsString() @MaxLength(120) busca?: string;
  @IsOptional() @IsString() @MaxLength(20) status?: string;
  @IsOptional() @IsString() @MaxLength(20) logistica?: string;
  @IsOptional() @IsInt() @Min(1) usuarioId?: number;
  @IsOptional() @IsDateString() desde?: string;
  @IsOptional() @IsDateString() ate?: string;
  @IsOptional() @IsInt() @Min(1) pagina?: number;
  @IsOptional() @IsInt() @Min(1) @Max(200) tamanho?: number;
}

export class ConsultarBloqueiosDto {
  /** A partir de quantas pessoas diferentes um bloqueado entra na lista. */
  @IsOptional() @IsInt() @Min(1) @Max(1000) minimo?: number;
  @IsOptional() @IsInt() @Min(1) @Max(200) limite?: number;
}

export class ConsultarContasDto {
  @IsOptional() @IsString() @MaxLength(120) busca?: string;
  @IsOptional() @IsString() @MaxLength(30) papel?: string;
  @IsOptional() @IsIn(['ativas', 'suspensas', 'todas']) situacao?: 'ativas' | 'suspensas' | 'todas';
  @IsOptional() @IsInt() @Min(1) pagina?: number;
  @IsOptional() @IsInt() @Min(1) @Max(200) tamanho?: number;
}

export class ConsultarLogsApiDto {
  @IsOptional() @IsString() @MaxLength(10) metodo?: string;
  @IsOptional() @IsString() @MaxLength(5) status?: string;
  @IsOptional() @IsString() @MaxLength(200) rota?: string;
  @IsOptional() @IsInt() @Min(1) usuarioId?: number;
  @IsOptional() @IsString() @MaxLength(50) entidade?: string;
  @IsOptional() @IsInt() @Min(1) entidadeId?: number;
  @IsOptional() @IsDateString() desde?: string;
  @IsOptional() @IsDateString() ate?: string;
  @IsOptional() @IsInt() @Min(1) pagina?: number;
  @IsOptional() @IsInt() @Min(1) @Max(200) tamanho?: number;
}

export class ConsultarLogsNavegadorDto {
  @IsOptional() @IsString() @MaxLength(30) tipo?: string;
  @IsOptional() @IsString() @MaxLength(200) texto?: string;
  @IsOptional() @IsString() @MaxLength(100) tela?: string;
  @IsOptional() @IsInt() @Min(1) usuarioId?: number;
  @IsOptional() @IsDateString() desde?: string;
  @IsOptional() @IsDateString() ate?: string;
  @IsOptional() @IsInt() @Min(1) pagina?: number;
  @IsOptional() @IsInt() @Min(1) @Max(200) tamanho?: number;
}

export class ConsultarEventosDto {
  /** Lista separada por vírgula: `pagamento,transporte`. */
  @IsOptional() @IsString() @MaxLength(300) processos?: string;
  @IsOptional() @IsInt() @Min(1) coletaId?: number;
  @IsOptional() @IsInt() @Min(1) usuarioId?: number;
  @IsOptional() @IsDateString() desde?: string;
  @IsOptional() @IsDateString() ate?: string;
  @IsOptional() @IsInt() @Min(1) @Max(500) limite?: number;
}

/**
 * Suspender exige motivo; reativar, não. O motivo vai para a trilha de
 * auditoria — a tabela `usuario` não tem coluna para ele.
 */
export class AlterarSituacaoContaDto {
  @IsBoolean({ message: 'ativo deve ser verdadeiro ou falso' })
  ativo: boolean;

  @ValidateIf((o: AlterarSituacaoContaDto) => o.ativo === false)
  @IsString({ message: 'informe o motivo da suspensão' })
  @MinLength(5, { message: 'o motivo precisa ter pelo menos 5 caracteres' })
  @MaxLength(300)
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  motivo?: string;
}

export class AlterarPapeisContaDto {
  @IsArray({ message: 'papeis deve ser uma lista' })
  @ArrayMaxSize(10)
  @IsString({ each: true })
  papeis: string[];

  /** Obrigatório quando a edição concede ou retira o acesso de administrador. */
  @IsOptional()
  @IsString()
  @MaxLength(300)
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  motivo?: string;
}

/** Filtros da lista de pedidos (compras numeradas). */
export class ConsultarPedidosDto {
  @IsOptional() @IsString() @MaxLength(120) busca?: string;
  @IsOptional() @IsString() @MaxLength(30) status?: string;
  @IsOptional() @IsString() @MaxLength(20) logistica?: string;
  @IsOptional() @IsDateString() desde?: string;
  @IsOptional() @IsDateString() ate?: string;
  @IsOptional() @IsInt() @Min(1) pagina?: number;
  @IsOptional() @IsInt() @Min(1) @Max(200) tamanho?: number;
}
