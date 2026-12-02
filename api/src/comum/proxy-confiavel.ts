import type { NestExpressApplication } from '@nestjs/platform-express';

/**
 * QUANTOS PROXIES FICAM ENTRE O VISITANTE E A API: UM, O DA RENDER.
 *
 * Até aqui o IP de quem chamava saía do primeiro endereço de
 * `X-Forwarded-For` — e o começo desse cabeçalho quem escreve é o cliente: o
 * proxy só acrescenta, no FIM da lista, o endereço de quem falou com ele. Um
 * script mandava `X-Forwarded-For: 1.2.3.4` diferente a cada tentativa e cada
 * uma parecia vir de uma conexão nova: o limite de login por e-mail e IP
 * (RNF12), o teto por IP das rotas de /auth e a cota do registro de erros do
 * navegador eram contornados com uma linha.
 *
 * Com `trust proxy` = 1, o Express confia só no ÚLTIMO salto — o endereço que
 * o proxy da Render acrescentou — e põe esse endereço em `req.ip`. O que o
 * cliente escreveu antes dele fica na lista, mas ninguém lê. Por isso todo o
 * código lê `req.ip` (ver `origemDaRequisicao`), e nunca o cabeçalho.
 *
 * `true` aqui seria o erro de antes com outro nome: confiar em todos os saltos
 * faz o Express pegar o primeiro da lista, que é o do cliente.
 *
 * Fora da Render (na máquina de quem desenvolve) não há proxy, e o cliente
 * fala direto com a API: com 1 salto, quem manda o cabeçalho escolhe o próprio
 * IP. Não importa ali — é a máquina de quem testa —, e é o que deixa os testes
 * simularem conexões diferentes com o mesmo cabeçalho que a Render manda.
 *
 * `PROXIES_CONFIAVEIS` existe só para o dia em que a Render mudar o caminho
 * (outro proxy na frente, por exemplo): se o registro de requisições do painel
 * passar a mostrar o mesmo IP interno para todo mundo, o número de saltos
 * mudou, e se acerta pela variável, sem mexer no código. Valor inválido ou
 * ausente vale 1.
 */
export const PROXIES_CONFIAVEIS_PADRAO = 1;

export function proxiesConfiaveis(
  valor: string | undefined = process.env.PROXIES_CONFIAVEIS,
): number {
  const n = Number(valor);
  return valor !== undefined &&
    valor.trim() !== '' &&
    Number.isInteger(n) &&
    n >= 0 &&
    n <= 10
    ? n
    : PROXIES_CONFIAVEIS_PADRAO;
}

/**
 * Liga o `trust proxy` do Express. Tem de valer para a aplicação inteira, e
 * antes de qualquer requisição: é ele que decide o `req.ip` que o limite de
 * tentativas, a trilha de auditoria e os registros leem.
 */
export function confiarNoProxyDaRender(app: NestExpressApplication): void {
  app.set('trust proxy', proxiesConfiaveis());
}
