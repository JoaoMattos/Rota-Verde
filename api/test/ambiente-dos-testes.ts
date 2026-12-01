/**
 * Variáveis de ambiente que os testes precisam e que a máquina de quem roda
 * não tem obrigação de ter.
 *
 * `JWT_SECRET` deixou de ter valor padrão no código (RNF10): sem ele, o
 * `AuthModule` se recusa a montar, e todo teste que sobe o grafo inteiro
 * (`app.module.spec.ts`, os e2e) cairia por causa disso. O valor daqui só
 * existe nos testes — nunca é o de nenhum ambiente — e não sobrescreve um
 * `JWT_SECRET` que a máquina já tenha.
 */
process.env.JWT_SECRET =
  process.env.JWT_SECRET || 'segredo-so-dos-testes-nao-usar-em-ambiente-nenhum';
