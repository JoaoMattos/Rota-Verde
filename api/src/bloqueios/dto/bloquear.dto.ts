import { IsInt, IsOptional, Min } from 'class-validator';

/**
 * Corpo do `POST /bloqueios`.
 *
 * O `ValidationPipe` global roda com `whitelist: true`: campo sem decorator
 * some em silêncio, então os dois precisam estar aqui.
 */
export class BloquearDto {
  @IsInt({ message: 'usuarioId deve ser um número inteiro' })
  @Min(1, { message: 'usuarioId inválido' })
  usuarioId!: number;

  /**
   * A conversa de onde a pessoa bloqueou. É só contexto para a equipe conferir
   * uma denúncia; não muda o que o bloqueio faz.
   */
  @IsOptional()
  @IsInt({ message: 'coletaId deve ser um número inteiro' })
  @Min(1, { message: 'coletaId inválido' })
  coletaId?: number;
}
