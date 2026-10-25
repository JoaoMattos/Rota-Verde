import { Transform, Type } from 'class-transformer';
import {
  ArrayNotEmpty,
  IsArray,
  IsIn,
  IsNumber,
  IsOptional,
  IsPositive,
  IsString,
  Matches,
  MaxLength,
  ValidateNested,
} from 'class-validator';

/**
 * Apara espaços antes da validação. Sem isto, `@Matches` recebe o valor com os
 * espaços que o campo de formulário deixou passar e recusa um CEP válido.
 */
const Aparar = () =>
  Transform(({ value }) => (typeof value === 'string' ? value.trim() : value));

/**
 * As categorias aceitas são as mesmas do cadastro de resíduo.
 *
 * A lista é repetida aqui em vez de importada do DTO de coleta para o módulo de
 * frete não depender do módulo de coletas — e `frete.service.spec.ts` quebra se
 * ela deixar de casar com a tabela de fatores, que é o risco real da repetição.
 */
export const CATEGORIAS_FRETE = [
  'plastico',
  'papel',
  'papelao',
  'vidro',
  'metal',
  'oleo',
  'eletronico',
  'organico',
  'outro',
] as const;

export class MaterialFreteDto {
  @IsIn(CATEGORIAS_FRETE, {
    message: `categoria deve ser uma de: ${CATEGORIAS_FRETE.join(', ')}`,
  })
  categoria: string;

  /**
   * Opcional de propósito: quando o vendedor monta o card, na maioria das vezes
   * ainda não pesou nada. Recusar a pergunta por falta de peso deixaria o
   * vendedor sem referência nenhuma justo na hora em que ele precisa de uma; o
   * serviço assume um peso padrão e a resposta avisa que assumiu.
   */
  @IsOptional()
  @IsNumber({}, { message: 'quantidadeEstimadaKg deve ser numérico' })
  @IsPositive({ message: 'quantidadeEstimadaKg deve ser maior que zero' })
  quantidadeEstimadaKg?: number;
}

/**
 * Corpo aceito em `POST /api/frete/sugestao`.
 */
export class SugestaoFreteDto {
  @IsArray({ message: 'materiais deve ser uma lista' })
  @ArrayNotEmpty({ message: 'informe ao menos um material para sugerir o frete' })
  @ValidateNested({ each: true })
  @Type(() => MaterialFreteDto)
  materiais: MaterialFreteDto[];

  /**
   * Aceito, registrado na memória de cálculo e fora da conta.
   *
   * Na criação do card não existe comprador, logo não existe destino nem
   * distância para medir — a fórmula trabalha com um raio fixo. O campo entra
   * agora para que a calibração futura, que pode passar a usar a origem, não
   * precise mudar o contrato da rota.
   */
  @IsOptional()
  @IsString()
  @Matches(/^\d{5}-?\d{3}$/, {
    message: 'cepOrigem deve ter o formato 00000-000',
  })
  @Aparar()
  cepOrigem?: string;

  /**
   * O texto de "Quantidade aproximada" do cadastro, como o vendedor escreveu
   * ("Aprox. 50kg", "2 sacolas"). Quando traz peso em quilos, toneladas ou
   * gramas, pesa os materiais que ficaram sem peso próprio, em vez do padrão.
   * Mesmo limite da coluna `coleta.quantidade_estimada`.
   */
  @IsOptional()
  @IsString({ message: 'quantidadeEstimada deve ser texto' })
  @MaxLength(100)
  @Aparar()
  quantidadeEstimada?: string;
}
