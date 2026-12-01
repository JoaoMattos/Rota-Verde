import type { ConfigService } from '@nestjs/config';

/**
 * O SEGREDO QUE ASSINA OS TOKENS (RNF10).
 *
 * Até aqui o módulo e a estratégia liam `JWT_SECRET` com um valor padrão
 * escrito no código. Num repositório público, isso quer dizer que qualquer
 * ambiente subido sem a variável assinava tokens com um segredo que qualquer
 * pessoa lê no GitHub — e com ele dá para forjar o token de qualquer conta,
 * inclusive a de administrador. Pior: a API subia normalmente, e nada avisava.
 *
 * Agora não há valor padrão. Sem a variável (ou com ela em branco), a API se
 * RECUSA A SUBIR, com a mensagem abaixo no log da hospedagem. Falhar alto na
 * subida é o comportamento certo: um serviço fora do ar é notado na hora, um
 * serviço assinando com segredo público não é notado nunca.
 *
 * Os dois lugares que assinam e conferem o token (`AuthModule` e
 * `JwtStrategy`) passam por esta função, para não existirem duas leituras da
 * mesma variável livres para divergir.
 */
export const AVISO_SEM_JWT_SECRET =
  'JWT_SECRET não está definido no ambiente. A API não sobe sem ele: defina a ' +
  'variável JWT_SECRET (um texto longo e aleatório) nas variáveis de ambiente ' +
  'da hospedagem ou no arquivo .env e reinicie.';

export function lerSegredoDoJwt(config: Pick<ConfigService, 'get'>): string {
  const segredo = config.get<string>('JWT_SECRET');
  if (typeof segredo !== 'string' || segredo.trim().length === 0) {
    throw new Error(AVISO_SEM_JWT_SECRET);
  }
  return segredo;
}
