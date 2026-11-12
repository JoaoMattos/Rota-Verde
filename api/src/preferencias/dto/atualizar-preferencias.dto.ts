import {
  IsOptional,
  Validate,
  ValidatorConstraint,
  ValidatorConstraintInterface,
  ValidationArguments,
} from 'class-validator';
import {
  CATEGORIAS_NOTIFICACAO,
  CATEGORIA_OBRIGATORIA,
  ROTULOS_CATEGORIA,
  type CategoriaNotificacao,
} from '../../notificacoes/categorias-notificacao';

/**
 * Os três valores de tema. TRÊS, e não um booleano "modo escuro".
 *
 * `sistema` não é o mesmo que `claro`: ele diz "siga o que o aparelho estiver
 * usando", e é o único valor que muda sozinho quando o celular entra no modo
 * noturno à noite. Um booleano não consegue expressar essa terceira intenção,
 * e o app que usa booleano acaba precisando de um segundo campo ("seguir o
 * sistema?") que contradiz o primeiro.
 *
 * O backend não faz nada com este valor além de guardá-lo e conferir que é um
 * dos três. Quem aplica o tema é a tela.
 */
export const TEMAS = ['claro', 'escuro', 'sistema'] as const;

export type Tema = (typeof TEMAS)[number];

export const TEMA_PADRAO: Tema = 'sistema';

/**
 * Teto de tamanho do bloco `aparencia`, em caracteres do JSON serializado.
 *
 * O bloco é propositalmente opaco (ver `AparenciaValida`), e "opaco" sem teto
 * é um campo de texto ilimitado numa coluna que qualquer conta logada pode
 * escrever. 2 KB cabem com folga em qualquer preferência visual imaginável e
 * não servem para guardar outra coisa.
 */
const LIMITE_APARENCIA = 2048;

function ehObjetoSimples(valor: unknown): valor is Record<string, unknown> {
  return typeof valor === 'object' && valor !== null && !Array.isArray(valor);
}

/**
 * Valida o bloco `aparencia`.
 *
 * ELE É OPACO DE PROPÓSITO, e essa é a única coisa que o FinextNow serviu de
 * base aqui: o backend guarda o objeto sem conhecer chave por chave, de modo
 * que a tela possa ganhar uma preferência visual nova sem exigir deploy da
 * API.
 *
 * Por isso este validador NÃO é um DTO aninhado com `@ValidateNested`. Um DTO
 * aninhado, sob o `whitelist: true` global, apagaria toda chave não declarada
 * EM SILÊNCIO — a tela mandaria a preferência nova, a API responderia 200, e
 * o valor simplesmente não estaria lá na próxima visita.
 *
 * As duas únicas coisas conferidas:
 *
 *   1. `tema`, quando presente, é um dos três valores. Esta é a exceção à
 *      opacidade, e existe porque a tela desenha um seletor de três posições:
 *      um quarto valor gravado viraria uma tela sem nenhuma opção marcada.
 *   2. o bloco inteiro cabe em LIMITE_APARENCIA.
 *
 * Qualquer outra chave passa e é gravada como veio.
 */
@ValidatorConstraint({ name: 'aparenciaValida', async: false })
export class AparenciaValida implements ValidatorConstraintInterface {
  private motivo = 'aparencia inválida';

  validate(valor: unknown): boolean {
    if (!ehObjetoSimples(valor)) {
      this.motivo = 'aparencia deve ser um objeto';
      return false;
    }

    if (JSON.stringify(valor).length > LIMITE_APARENCIA) {
      this.motivo = `aparencia excede o limite de ${LIMITE_APARENCIA} caracteres`;
      return false;
    }

    if ('tema' in valor && valor.tema !== undefined) {
      if (!TEMAS.includes(valor.tema as Tema)) {
        this.motivo = `tema aceita: ${TEMAS.join(', ')}`;
        return false;
      }
    }

    return true;
  }

  defaultMessage(_args: ValidationArguments): string {
    return this.motivo;
  }
}

/**
 * Valida o bloco `notificacoes`.
 *
 * AQUI NÃO HÁ OPACIDADE NENHUMA, e a diferença em relação a `aparencia` é o
 * ponto da entrega: o critério de aceite da issue diz que a preferência de
 * notificação tem de ser RESPEITADA, e quem cria notificação é o backend.
 * Ele precisa entender cada chave, porque vai obedecer a cada uma.
 *
 * Três recusas, todas explícitas — nada é descartado em silêncio:
 *
 *   1. chave que não é categoria conhecida. Aceitá-la e ignorá-la deixaria a
 *      tela convencida de que gravou um ajuste que nunca teve efeito. O erro
 *      lista as categorias válidas;
 *   2. valor que não é booleano. `"false"` (string) é verdadeiro em
 *      JavaScript, e é exatamente o valor que um formulário mal montado
 *      manda — ele ligaria a categoria que o usuário acabou de desligar;
 *   3. a categoria obrigatória (`sistema`). Ver CATEGORIA_OBRIGATORIA: por
 *      ela passa aviso de segurança e de falha. A recusa é explícita e não
 *      silenciosa justamente para a tela poder mostrar por quê, em vez de um
 *      interruptor que volta sozinho.
 */
@ValidatorConstraint({ name: 'notificacoesValidas', async: false })
export class NotificacoesValidas implements ValidatorConstraintInterface {
  private motivo = 'notificacoes inválidas';

  validate(valor: unknown): boolean {
    if (!ehObjetoSimples(valor)) {
      this.motivo = 'notificacoes deve ser um objeto';
      return false;
    }

    for (const [chave, marcado] of Object.entries(valor)) {
      if (!CATEGORIAS_NOTIFICACAO.includes(chave as CategoriaNotificacao)) {
        this.motivo = `categoria de notificação desconhecida: "${chave}". Aceita: ${CATEGORIAS_NOTIFICACAO.join(', ')}`;
        return false;
      }

      if (typeof marcado !== 'boolean') {
        this.motivo = `a categoria "${chave}" aceita apenas true ou false`;
        return false;
      }

      if (chave === CATEGORIA_OBRIGATORIA && marcado === false) {
        this.motivo = `a categoria "${CATEGORIA_OBRIGATORIA}" não pode ser desligada: ${ROTULOS_CATEGORIA[CATEGORIA_OBRIGATORIA].descricao}`;
        return false;
      }
    }

    return true;
  }

  defaultMessage(_args: ValidationArguments): string {
    return this.motivo;
  }
}

/**
 * Corpo de PATCH /preferencias.
 *
 * É um PATCH de verdade: os dois blocos são opcionais e o que não vier não é
 * tocado. Mandar só `{ "aparencia": { "tema": "escuro" } }` não apaga as
 * preferências de notificação — ver `PreferenciasService.mesclar`.
 *
 * Todo campo tem decorator porque o ValidationPipe global roda com
 * `whitelist: true`: campo sem decorator some EM SILÊNCIO, e uma preferência
 * que some sem erro é pior que uma que é recusada com mensagem.
 */
export class AtualizarPreferenciasDto {
  @IsOptional()
  @Validate(AparenciaValida)
  aparencia?: Record<string, unknown>;

  @IsOptional()
  @Validate(NotificacoesValidas)
  notificacoes?: Record<string, boolean>;
}
