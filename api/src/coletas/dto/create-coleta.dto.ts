import { Type, Transform } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsIn,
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
  ValidateBy,
  type ValidationOptions,
} from 'class-validator';
import { LIMITE_ANEXO_CARACTERES } from '../../mensagens/dto/enviar-mensagem.dto';
import {
  AVISO_FOTO_GRANDE,
  AVISO_MINIATURAS_DEMAIS,
  LIMITE_MINIATURA_CARACTERES,
  MAXIMO_FOTOS_POR_ANUNCIO,
  PREFIXO_FOTO,
  contarFotosDoAnuncio,
} from '../fotos-do-anuncio';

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

  /**
   * Continua opcional — o vendedor raramente pesou o resíduo na hora de
   * publicar. Mas passou a ser declarado de propósito: sem estar no DTO, o
   * `whitelist` do ValidationPipe descartava o peso em silêncio, e a sugestão de
   * frete assumia o peso padrão mesmo quando o vendedor tinha informado o real.
   */
  @IsOptional()
  @IsNumber({}, { message: 'quantidadeEstimadaKg deve ser numérico' })
  @IsPositive({ message: 'quantidadeEstimadaKg deve ser maior que zero' })
  quantidadeEstimadaKg?: number;

  @IsOptional()
  @IsNumber({}, { message: 'precoPorKg deve ser numérico' })
  @Min(0)
  precoPorKg?: number;

  /**
   * Fotos do resíduo, como *data URL* de imagem (RF09; ver
   * `fotos-do-anuncio.ts`).
   *
   * Opcional AQUI, por material, de propósito: a obrigação é do anúncio
   * inteiro — ao menos uma foto somando todos os materiais — e é conferida em
   * `CreateColetaDto.materiais` e de novo no serviço. Cada item já é peneirado
   * neste ponto (tipo de imagem e tamanho), para o `ValidationPipe` recusar o
   * exagero antes de o corpo chegar ao serviço; a conta exata dos 2 MB é a do
   * serviço.
   */
  @IsOptional()
  @IsArray({ message: 'fotos deve ser uma lista de imagens' })
  @ArrayMaxSize(MAXIMO_FOTOS_POR_ANUNCIO, {
    message: `envie no máximo ${MAXIMO_FOTOS_POR_ANUNCIO} fotos do resíduo`,
  })
  @IsString({ each: true, message: 'cada foto do resíduo deve ser uma imagem' })
  @Matches(PREFIXO_FOTO, {
    each: true,
    message: 'cada foto do resíduo deve ser uma imagem JPEG, PNG ou WebP',
  })
  @MaxLength(LIMITE_ANEXO_CARACTERES, { each: true, message: AVISO_FOTO_GRANDE })
  fotos?: string[];

  /**
   * A miniatura de cada foto (lado maior de uns 320 px, alvo de 30 KB), na
   * MESMA posição da foto em `fotos`. É ela que a lista do mapa mostra — a
   * foto inteira sai à parte, por `GET /coletas/:id/fotos/:indice`.
   *
   * Opcional, e cada posição pode ser `null`: cliente antigo não a manda, e a
   * tela que não conseguiu gerar uma não deve deixar de publicar por isso. Sem
   * miniatura, o card aparece na lista com o ícone do material.
   */
  @IsOptional()
  @IsArray({ message: 'miniaturas deve ser uma lista de imagens' })
  @ArrayMaxSize(MAXIMO_FOTOS_POR_ANUNCIO, {
    message: `envie no máximo ${MAXIMO_FOTOS_POR_ANUNCIO} miniaturas`,
  })
  @MiniaturasAlinhadas()
  miniaturas?: Array<string | null>;
}

/**
 * Cada miniatura é `null` ou uma imagem em data URL de até 60 KB, e não há
 * mais miniaturas que fotos no material. A conta exata dos bytes é a do
 * serviço (`problemaDaMiniatura`); aqui é a peneira do comprimento.
 */
function MiniaturasAlinhadas(opcoes?: ValidationOptions): PropertyDecorator {
  const itemValido = (item: unknown) =>
    item === null ||
    (typeof item === 'string' &&
      PREFIXO_FOTO.test(item.trim()) &&
      item.length <= LIMITE_MINIATURA_CARACTERES);

  const quantasFotos = (objeto: unknown) => {
    const fotos = (objeto as { fotos?: unknown } | undefined)?.fotos;
    return Array.isArray(fotos) ? fotos.length : 0;
  };

  return ValidateBy(
    {
      name: 'miniaturasAlinhadas',
      validator: {
        validate: (miniaturas: unknown, args) => {
          if (!Array.isArray(miniaturas)) return true;
          return (
            miniaturas.length <= quantasFotos(args?.object) &&
            miniaturas.every(itemValido)
          );
        },
        defaultMessage: (args) =>
          Array.isArray(args?.value) &&
          args.value.length > quantasFotos(args?.object)
            ? AVISO_MINIATURAS_DEMAIS
            : 'cada miniatura do resíduo deve ser uma imagem JPEG, PNG ou WebP de até 60 KB',
      },
    },
    opcoes,
  );
}

/**
 * Ao menos uma foto no anúncio, e no máximo o teto, somando os materiais.
 *
 * É decorator da lista, e não de cada material, porque a regra é do conjunto:
 * o lote com dois materiais e uma foto só está completo.
 */
function ComFotosDoAnuncio(opcoes?: ValidationOptions): PropertyDecorator {
  return ValidateBy(
    {
      name: 'comFotosDoAnuncio',
      validator: {
        validate: (materiais: unknown) => {
          const total = contarFotosDoAnuncio(materiais);
          return total >= 1 && total <= MAXIMO_FOTOS_POR_ANUNCIO;
        },
        defaultMessage: (args) =>
          contarFotosDoAnuncio(args?.value) === 0
            ? 'anexe ao menos uma foto do resíduo'
            : `envie no máximo ${MAXIMO_FOTOS_POR_ANUNCIO} fotos do resíduo`,
      },
    },
    opcoes,
  );
}

export class DisponibilidadeDto {
  @Matches(DIA, { message: 'dia deve estar no formato AAAA-MM-DD' })
  dia: string;

  @Matches(HORA, { message: 'horaInicio deve estar no formato HH:MM' })
  horaInicio: string;

  @Matches(HORA, { message: 'horaFim deve estar no formato HH:MM' })
  horaFim: string;

  /**
   * Obrigatório. Não existe coluna de modalidades no card: o que o comprador
   * pode escolher é a união dos `tiposLogistica` das janelas. Enquanto o campo
   * era opcional, a ausência virava `['retirada']` no serviço — o card passava a
   * anunciar uma modalidade que o vendedor nunca escolheu.
   */
  @IsArray({ message: 'tiposLogistica deve ser uma lista' })
  @ArrayNotEmpty({ message: 'informe ao menos uma modalidade de entrega na janela' })
  @IsIn(TIPOS_LOGISTICA, {
    each: true,
    message: `tiposLogistica aceita: ${TIPOS_LOGISTICA.join(', ')}`,
  })
  tiposLogistica: string[];
}

/**
 * Corpo aceito em `POST /api/coletas`.
 *
 * A obrigatoriedade segue o diagrama de venda, que marca como necessários o
 * tipo de material, a quantidade aproximada, o endereço e a foto do resíduo
 * (RF09). A foto deixou de esperar o upload de arquivos (issue #3): vai como
 * *data URL* dentro de `materiais[].fotos`, no mesmo formato e com o mesmo
 * teto da prova de recebimento e dos anexos do chat. Só a CRIAÇÃO exige a
 * foto — os anúncios publicados antes continuam listando e funcionando sem.
 *
 * `ativo` e `compradorId` não fazem parte do corpo, e não por esquecimento:
 * o anúncio nasce ativo e sem comprador, e quem define o comprador é o fluxo
 * de compra. Enquanto estavam declarados aqui, o `whitelist` os deixava passar
 * e o serviço os gravava como vieram — dava para publicar um anúncio já
 * "vendido" a alguém, ou já escondido. Nenhuma tela os mandava.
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

  /**
   * Preço do frete, em reais, definido pelo vendedor. Obrigatório.
   *
   * É o `F` do fechamento financeiro: sem ele a conta do que o comprador paga e
   * do que o vendedor recebe não fecha, e o comprador só descobriria o custo do
   * transporte depois de já ter fechado a compra.
   *
   * Zero é valor válido e quer dizer frete por conta do vendedor — bem
   * diferente de campo em branco, que antes virava frete indefinido.
   */
  @IsNumber({}, { message: 'precoFrete deve ser numérico' })
  @Min(0, { message: 'precoFrete não pode ser negativo' })
  precoFrete: number;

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
  @ComFotosDoAnuncio()
  @ValidateNested({ each: true })
  @Type(() => MaterialDto)
  materiais: MaterialDto[];

  /**
   * Pelo menos uma janela de data e hora. Deixou de ser opcional porque é dela
   * que sai a modalidade de entrega do card: card sem janela nenhuma é card que
   * ninguém consegue comprar, e isso só aparecia lá na frente, quando o
   * comprador tentava agendar e não encontrava horário nenhum.
   */
  @IsArray({ message: 'disponibilidades deve ser uma lista' })
  @ArrayNotEmpty({ message: 'informe ao menos uma janela de data e hora' })
  @ValidateNested({ each: true })
  @Type(() => DisponibilidadeDto)
  disponibilidades: DisponibilidadeDto[];
}
