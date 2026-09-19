import {
  IsIn,
  IsObject,
  IsOptional,
  IsString,
  MaxLength,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';

/**
 * Corpo de POST /mensagens/:coletaId.
 *
 * Antes desta issue o controller lia `@Body('texto')` cru, sem DTO nenhum. A
 * troca não é cosmética: o `ValidationPipe` global roda com `whitelist: true`
 * (api/src/main.ts:23), e campo que não tem decorator é DESCARTADO EM
 * SILÊNCIO. Sem esta classe, o `anexo` nunca chegaria ao serviço e o envio de
 * imagem falharia sem erro nenhum — só uma mensagem vazia no banco.
 */

/** Só imagem, e só o que todo navegador sabe desenhar sem plugin. */
export const TIPOS_ANEXO_ACEITOS = [
  'image/jpeg',
  'image/png',
  'image/webp',
] as const;

export type TipoAnexoAceito = (typeof TIPOS_ANEXO_ACEITOS)[number];

/**
 * 2 MB já DECODIFICADOS, o mesmo teto da evidência de entrega
 * (compras.service.ts) — o precedente do projeto, não um número novo.
 */
export const LIMITE_ANEXO_BYTES = 2 * 1024 * 1024;

/**
 * Teto em CARACTERES do campo `conteudo`, só para o `ValidationPipe` recusar
 * o exagero antes de o corpo virar objeto no serviço.
 *
 * Base64 gasta 4 caracteres a cada 3 bytes, então 2 MB decodificados cabem em
 * 4 * ceil(2097152 / 3) = 2.796.204 caracteres. A folga de 64 é o prefixo
 * 'data:image/jpeg;base64,' mais espaço em branco que o cliente possa mandar.
 * O limite EXATO, em bytes, continua sendo conferido no serviço: este aqui é
 * só a primeira peneira, para não carregar 50 MB de string à toa.
 */
export const LIMITE_ANEXO_CARACTERES =
  4 * Math.ceil(LIMITE_ANEXO_BYTES / 3) + 64;

/** Teto de texto. Chat de negociação, não campo de contrato. */
export const LIMITE_TEXTO = 5000;

export class AnexoMensagemDto {
  /**
   * Lista branca conferida AQUI e DE NOVO no serviço.
   *
   * A repetição é de propósito: este decorator protege a rota HTTP, e a
   * conferência do serviço protege qualquer outro caminho que venha a chamar
   * `create` (um seed, um teste, um lote futuro). Confiar só no DTO seria
   * confiar em quem chama.
   */
  @IsIn(TIPOS_ANEXO_ACEITOS, {
    message: `anexo.tipo deve ser um de: ${TIPOS_ANEXO_ACEITOS.join(', ')}`,
  })
  tipo: TipoAnexoAceito;

  @IsString({ message: 'anexo.nome deve ser texto' })
  @MinLength(1, { message: 'anexo.nome é obrigatório' })
  @MaxLength(200, { message: 'anexo.nome deve ter no máximo 200 caracteres' })
  nome: string;

  @IsString({ message: 'anexo.conteudo deve ser texto' })
  @MinLength(1, { message: 'anexo.conteudo é obrigatório' })
  @MaxLength(LIMITE_ANEXO_CARACTERES, {
    message:
      'A imagem deve ter no máximo 2 MB. Reduza a resolução e tente novamente.',
  })
  conteudo: string;
}

export class EnviarMensagemDto {
  @IsOptional()
  @IsString({ message: 'texto deve ser texto' })
  @MaxLength(LIMITE_TEXTO, {
    message: `texto deve ter no máximo ${LIMITE_TEXTO} caracteres`,
  })
  texto?: string;

  /**
   * `@IsObject` antes de `@ValidateNested` porque sem ele um `anexo: "abc"`
   * passa batido: o `ValidateNested` sozinho não reclama de tipo primitivo,
   * ele só não encontra o que validar dentro.
   */
  @IsOptional()
  @IsObject({ message: 'anexo deve ser um objeto' })
  @ValidateNested()
  @Type(() => AnexoMensagemDto)
  anexo?: AnexoMensagemDto;

  /**
   * "Pelo menos um dos dois" NÃO é decorator aqui de propósito: a regra é
   * checada no serviço, junto com o `trim` do texto. Um `@ValidateIf` daria a
   * mensagem de erro do outro campo ("texto é obrigatório") quando o problema
   * real é "mande texto ou imagem", e esse erro apareceria na tela do usuário.
   */
}
