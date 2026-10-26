import {
  IsDateString,
  IsNumber,
  IsOptional,
  IsString,
  Length,
  Max,
  Min,
} from 'class-validator';

/**
 * Corpo de PUT /posicao/:coletaId (issue #75).
 *
 * Todo campo tem decorator porque o ValidationPipe global roda com
 * `whitelist: true`: campo sem decorator some EM SILÊNCIO, e uma posição que
 * perde a precisão ou o horário sem erro é pior que uma recusada com mensagem.
 */
export class RegistrarPosicaoDto {
  /** Graus decimais. Fora de -90..90 não é coordenada. */
  @IsNumber()
  @Min(-90)
  @Max(90)
  latitude!: number;

  /** Graus decimais. Fora de -180..180 não é coordenada. */
  @IsNumber()
  @Min(-180)
  @Max(180)
  longitude!: number;

  /** O raio de incerteza que o aparelho informou, em metros. */
  @IsOptional()
  @IsNumber()
  @Min(0)
  @Max(100_000)
  precisaoM?: number;

  /**
   * Quando o aparelho leu a posição (ISO 8601). Sem ele vale o instante em
   * que o servidor recebeu. O serviço recusa horário fora do prazo.
   */
  @IsOptional()
  @IsDateString()
  registradaEm?: string;

  /**
   * A versão do texto de consentimento que a pessoa leu e aceitou no
   * aplicativo. Obrigatória: o servidor não guarda posição de alguém que não
   * disse, a cada envio, qual texto aceitou.
   */
  @IsString()
  @Length(1, 20)
  consentimento!: string;
}
