import type { NestExpressApplication } from '@nestjs/platform-express';
import { LIMITE_ANEXO_CARACTERES } from '../mensagens/dto/enviar-mensagem.dto';
import {
  LIMITE_MINIATURA_CARACTERES,
  MAXIMO_FOTOS_POR_ANUNCIO,
} from '../coletas/fotos-do-anuncio';

/**
 * O TAMANHO MÁXIMO DO CORPO DE UMA REQUISIÇÃO.
 *
 * Sem configuração nenhuma, o Express aceita só 100 KB de JSON e responde 413
 * antes de a requisição chegar à validação. Era o que acontecia com toda foto:
 * a prova de recebimento e o anexo do chat são conferidos contra 2 MB no
 * serviço, mas qualquer imagem acima de uns 75 KB nem chegava lá — e a foto do
 * anúncio (RF09) cairia no mesmo buraco.
 *
 * O teto sai das regras que já existem, e não de um número redondo: o maior
 * corpo legítimo é o anúncio com o máximo de fotos, cada uma no limite do
 * texto de uma imagem de 2 MB em base64 (`LIMITE_ANEXO_CARACTERES`) e com a
 * sua miniatura de 60 KB ao lado (`LIMITE_MINIATURA_CARACTERES`, desde
 * 02/12/2026), mais uma folga para o resto do formulário. Dá pouco menos de
 * 15 MB. Mexeu no número de fotos ou no tamanho da imagem, este teto
 * acompanha sozinho.
 */
const FOLGA_DO_FORMULARIO_BYTES = 512 * 1024;

export const LIMITE_DO_CORPO_BYTES =
  MAXIMO_FOTOS_POR_ANUNCIO *
    (LIMITE_ANEXO_CARACTERES + LIMITE_MINIATURA_CARACTERES) +
  FOLGA_DO_FORMULARIO_BYTES;

/**
 * Registra os leitores de JSON e de formulário com o teto acima.
 *
 * Tem de ser chamado ANTES de `listen`/`init`: o Nest só registra os leitores
 * padrão (os de 100 KB) quando não encontra um com o mesmo nome já na pilha.
 */
export function aplicarLimiteDoCorpo(app: NestExpressApplication): void {
  app.useBodyParser('json', { limit: LIMITE_DO_CORPO_BYTES });
  app.useBodyParser('urlencoded', {
    limit: LIMITE_DO_CORPO_BYTES,
    extended: true,
  });
}
