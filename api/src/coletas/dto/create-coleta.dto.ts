import { Type, Transform } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsLatitude,
  IsLongitude,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsPositive,
  IsString,
  Matches,
  MaxLength,
  Min,
  ValidateNested,
  ArrayNotEmpty,
  ArrayMinSize,
} from 'class-validator';

/**
 * Apara espaços antes da validação. Sem isto, `@IsNotEmpty` aceita um campo
 * preenchido apenas com espaços, que é indistinguível de vazio para o usuário.
 */
const Aparar = () =>
  Transform(({ value }) => (typeof value === 'string' ? value.trim() : value));

export const CATEGORIAS = [
  'plastico', 'papel', 'papelao', 'vidro', 'metal',
  'oleo', 'eletronico', 'organico', 'outro',
] as const;

export const MODELOS_PRECO = ['fixo', 'fixo_negociavel', 'negociavel'] as const;

export const TIPOS_LOGISTICA = ['retirada', 'entrega_gerador', 'terceirizada'] as const;

export const FORMAS_PAGAMENTO = ['pix', 'dinheiro', 'cartao', 'boleto', 'transferencia'] as const;

const HORA = /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/;
const DIA = /^\d{4}-\d{2}-\d{2}$/;

export class MaterialDto {
  @IsIn(CATEGORIAS, {
    message: `categoria deve ser uma de: ${CATEGORIAS.join(', ')}`,
  })
  categoria: string;

  @IsString({ message: 'descrição do material é obrigatória' })
  @IsNotEmpty({ message: 'descrição do material não pode ser vazia' })
  @MaxLength(255)
  @Aparar()
  descricao: string;

  @IsOptional()
  @IsNumber({}, { message: 'quantidadeEstimadaKg deve ser numérico' })
  @IsPositive({ message: 'quantidadeEstimadaKg deve ser maior que zero' })
  quantidadeEstimadaKg?: number;

  @IsOptional()
  @IsNumber({}, { message: 'precoPorKg deve ser numérico' })
  @Min(0)
  precoPorKg?: number;

  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  fotos?: string[];
}

export class DisponibilidadeDto {
  @Matches(DIA, { message: 'dia deve estar no formato AAAA-MM-DD' })
  dia: string;

  @Matches(HORA, { message: 'horaInicio deve estar no formato HH:MM' })
  horaInicio: string;

  @Matches(HORA, { message: 'horaFim deve estar no formato HH:MM' })
  horaFim: string;

  @IsOptional()
  @IsArray()
  @ArrayMinSize(1, { message: 'informe ao menos uma modalidade de entrega na janela' })
  @IsIn(TIPOS_LOGISTICA, {
    each: true,
    message: `tiposLogistica aceita: ${TIPOS_LOGISTICA.join(', ')}`,
  })
  tiposLogistica?: string[];
}

/**
 * Corpo aceito em `POST /api/coletas`.
 *
 * A obrigatoriedade segue o diagrama de venda, que marca como necessários o
 * tipo de material, a quantidade aproximada e o endereço. A foto também é
 * obrigatória no diagrama, mas depende do upload de arquivos (issue #3) e por
 * isso permanece opcional aqui.
 */
export class CreateColetaDto {
  @IsString({ message: 'enderecoOrigem é obrigatório' })
  @IsNotEmpty({ message: 'informe o endereço de origem da coleta' })
  @MaxLength(500)
  @Aparar()
  enderecoOrigem: string;

  @IsOptional()
  @IsLatitude({ message: 'latOrigem inválida' })
  latOrigem?: number;

  @IsOptional()
  @IsLongitude({ message: 'lngOrigem inválida' })
  lngOrigem?: number;

  /**
   * CEP do endereço da coleta, usado só para geocodificar.
   *
   * Não é coluna da tabela: entra, resolve a coordenada e é descartado antes da
   * gravação. Sem ele a resolução recai no texto livre, que o Nominatim não
   * resolve para logradouro brasileiro — era por isso que toda coleta acabava
   * no mesmo ponto do mapa.
   */
  @IsOptional()
  @IsString()
  @Matches(/^\d{5}-?\d{3}$/, {
    message: 'cepOrigem deve ter o formato 00000-000',
  })
  @Aparar()
  cepOrigem?: string;

  @IsIn(MODELOS_PRECO, {
    message: `modeloPreco deve ser um de: ${MODELOS_PRECO.join(', ')}`,
  })
  modeloPreco: string;

  /**
   * Obrigatório quando o modelo tem preço; proibido quando é somente propostas.
   * A regra condicional é verificada no serviço, que tem acesso aos dois campos.
   */
  @IsOptional()
  @IsNumber({}, { message: 'precoSugerido deve ser numérico' })
  @IsPositive({ message: 'precoSugerido deve ser maior que zero' })
  precoSugerido?: number | null;

  @IsString({ message: 'quantidadeEstimada é obrigatória' })
  @IsNotEmpty({ message: 'informe a quantidade aproximada do resíduo' })
  @MaxLength(100)
  @Aparar()
  quantidadeEstimada: string;

  @IsOptional()
  @IsString()
  observacoes?: string | null;

  @IsOptional()
  @IsArray()
  @IsIn(FORMAS_PAGAMENTO, {
    each: true,
    message: `formasPagamento aceita: ${FORMAS_PAGAMENTO.join(', ')}`,
  })
  formasPagamento?: string[];

  @IsArray({ message: 'materiais deve ser uma lista' })
  @ArrayNotEmpty({ message: 'selecione ao menos um tipo de material' })
  @ValidateNested({ each: true })
  @Type(() => MaterialDto)
  materiais: MaterialDto[];

  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => DisponibilidadeDto)
  disponibilidades?: DisponibilidadeDto[];

  @IsOptional()
  @IsBoolean()
  ativo?: boolean;

  @IsOptional()
  @IsInt()
  compradorId?: number;
}
