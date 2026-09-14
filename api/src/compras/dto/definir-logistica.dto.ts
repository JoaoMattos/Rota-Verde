import { IsIn } from 'class-validator';
import type { TipoLogisticaFinanceiro } from '../../comum/calculo-financeiro';

/**
 * Modalidades de entrega da etapa 5.
 *
 * A lista é tipada com a união de `calculo-financeiro` de propósito: quem
 * acrescentar uma modalidade lá sem acertar a conta do dinheiro quebra a
 * compilação aqui, em vez de o sistema cobrar um valor que ninguém calculou.
 */
export const MODALIDADES_ENTREGA: readonly TipoLogisticaFinanceiro[] = [
  'retirada',
  'entrega_gerador',
  'terceirizada',
];

/**
 * O corpo de `PATCH /compras/:coletaId/logistica`.
 *
 * `modeloPrecoTransporte` e `valorFreteFixo` saíram: quem define o preço do
 * frete agora é o vendedor, na criação do card. Deixá-los no tipo sugeriria ao
 * front que ainda vale mandá-los, quando o `ValidationPipe` com `whitelist`
 * os descarta em silêncio.
 */
export class DefinirLogisticaDto {
  @IsIn(MODALIDADES_ENTREGA, {
    message: `tipoLogistica deve ser um de: ${MODALIDADES_ENTREGA.join(', ')}`,
  })
  tipoLogistica: TipoLogisticaFinanceiro;
}
