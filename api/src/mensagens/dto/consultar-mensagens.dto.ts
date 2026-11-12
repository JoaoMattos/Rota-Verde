import { IsInt, IsOptional, IsString, MaxLength, Min } from 'class-validator';

/**
 * Os dois conjuntos de parâmetros de consulta (query string) do chat.
 *
 * Valem as MESMAS regras do corpo: o `ValidationPipe` global roda com
 * `whitelist: true` e `transform: true` com `enableImplicitConversion`, então
 * o `?depoisDe=12` chega como number por causa do `@IsInt`, e qualquer
 * parâmetro sem decorator some em silêncio.
 */

export class ConsultarConversaDto {
  /**
   * Busca dentro da conversa. A comparação é feita pelo MySQL com
   * `LIKE '%q%'`, e a INSENSIBILIDADE A MAIÚSCULAS vem da collation das
   * tabelas (utf8mb4_unicode_ci, veja backend/db/rota-verde-mysql.sql), não de
   * `mode: 'insensitive'` — esse modo do Prisma só existe no PostgreSQL.
   */
  @IsOptional()
  @IsString({ message: 'q deve ser texto' })
  @MaxLength(200, { message: 'q deve ter no máximo 200 caracteres' })
  q?: string;
}

export class ConsultarNovasDto {
  /**
   * Último id que o cliente já tem. Vem 0 (ou ausente) no primeiro ciclo.
   *
   * O corte é por ID, e não por data, porque `criado_em` é DATETIME(0): duas
   * mensagens gravadas no mesmo segundo fariam o corte por data perder uma
   * delas para sempre. O índice idx_mensagem_coleta_id existe para isto.
   */
  @IsOptional()
  @IsInt({ message: 'depoisDe deve ser um número inteiro' })
  @Min(0, { message: 'depoisDe não pode ser negativo' })
  depoisDe?: number;
}
