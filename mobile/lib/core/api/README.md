# Camada de API — Card #60

Use uma instância compartilhada de `ApiClient` nos endpoints. Após `AuthApi.login`
ou `register`, persista a sessão na camada de autenticação e atribua
`client.token = result.accessToken`. O cliente não persiste credenciais.
Configure `onUnauthorized` para remover a sessão persistida e navegar à entrada.
O callback é aguardado; falhas de navegação não ocultam `UnauthorizedException`.
`close()` encerra o transporte HTTP, inclusive quando injetado.

Base URL: `AppConfig.apiBaseUrl`. As operações usam timeout de 30 segundos,
incluindo leitura do corpo. Antes da primeira operação de cada `ApiClient`,
um GET público de `/documentos/provedor` prepara a conexão, sem Authorization
nem redirecionamento. `wakingUp` permite mostrar a mensagem e o progresso na
tela, inclusive durante a restauração da sessão. Chamadas simultâneas
compartilham esse preparo. Só o GET público tem uma repetição automática;
escritas nunca são repetidas. O timeout aborta o transporte da tentativa.
Downloads usam o mesmo tratamento de autenticação, erros e timeout.
Respostas JSON mantêm os envelopes do backend. As medições e a justificativa
do limite de despertar estão em `mobile/docs/revisao-83-84-85.md`.

## Dinheiro

Valores monetários em parâmetros e respostas dos endpoints são inteiros em
centavos. O NestJS atual recebe/devolve reais (números ou strings Decimal).
`MoneyCodec` converte somente essa representação na borda HTTP, com lista explícita
de campos; não calcula taxas, preços, fretes, descontos ou totais. Precisão
fracionária inferior a um centavo é rejeitada, sem arredondamento silencioso.
Quantidades, coordenadas, fatores e identificadores não são convertidos.
Novos campos monetários do backend precisam ser adicionados ao codec.
Conteúdo fiscal embutido e arquivos PDF permanecem intactos.

`test/core/api/money_contract_test.dart` lê os fontes `../api/src` sem alterá-los
e verifica os campos produzidos por `paraReais()`. O scanner reconhece os
objetos e condicionais usados hoje; uma chamada numérica sem campo identificável
falha explicitamente. Não é um compilador TypeScript nem prova o contrato de
endpoints que não usam `paraReais`. Comentários, strings e formatadores de texto
são separados das saídas numéricas. `memoryFields` só vale dentro de `memoria`.

## Lacunas verificadas no backend local

- `updateColeta` e `deleteColeta`: não existem PATCH de conteúdo ou DELETE de
  coletas. PATCH `/coletas/:id/status` é uma transição de negócio diferente.
- `getMinhasCompras`: não há listagem de compras por comprador. Listar propostas
  não inclui todas as compras e não substitui esse contrato.
- `iniciarRota`, `finalizarRota`: não existem rotas de rastreamento de rota
  (iniciar a viagem é `PATCH /coletas/:id/status` com `start_transit`).

Esses cinco métodos retornam `ApiException` explicitamente, sem inventar URLs nem
simular sucesso. Dependem de contratos/backend futuros; o card não pode ser
considerado integralmente funcional enquanto essas rotas não existirem.

A posição da carga em trânsito tem contrato próprio, em `PosicaoApi`
(`PUT/GET/DELETE /posicao/:coletaId`). Ele existe só no ramo
`feat/api-posicao-da-viagem` do servidor, ainda sem tabela no banco de
produção; sem ele o aplicativo recebe 404 e mostra que o compartilhamento não
está disponível.

`getMinhasColetas` obtém o usuário em `/users/me` e usa o filtro existente
`gerador_id`. `marcarComoLida` marca **todas** as notificações, conforme o backend.
NF-e/MTR são filtrados pela propriedade `tipo` da listagem `/documentos/:coletaId`;
`downloadDocumento` usa o PDF por documento. Contrapropostas usam `negociacaoPaiId`.

## Rotas novas e alteradas em 30/11/2026

Contrato combinado com a API que está sendo escrita no mesmo ramo
(`feat/requisitos-do-tcc`). O app só lê e manda o que está aqui; nenhuma conta
de dinheiro é feita nele.

**Negociação em rodadas (RF23), `ComprasApi`:**

- `POST /compras/:coletaId/proposta` (`contrapropor`, `criarProposta`): o mesmo
  corpo `{ valorProposto, justificativa?, negociacaoPaiId? }`. Com
  `negociacaoPaiId`, é a **contraproposta** do vendedor (pai = proposta
  pendente de um comprador) ou a **nova proposta** do comprador (pai =
  contraproposta pendente do vendedor, ou proposta dele recusada). A rodada
  respondida vira `contra_proposta`. Máximo de 5 rodadas por cadeia; erros em
  400/403/404 chegam como `ApiException` e a tela mostra a mensagem.
- `PATCH /compras/negociacao/:id/aceitar` e `/recusar`: respondidos pela parte
  que **não** propôs. O comprador aceitar a contraproposta tem o mesmo efeito
  de o vendedor aceitar uma proposta (segue para escolher a data).
- `GET /compras/minhas-propostas` e `GET /compras/propostas-recebidas`:
  `{ data, maxRodadas }`; cada item traz `contraproposta` (`null` ou
  `{ id, rodada, valorProposto, justificativa, status, expiraEm, criadoEm,
  respondidaEm }`). As contrapropostas do vendedor não vêm como itens soltos.
- **Nova** `GET /compras/negociacao/:id/rodadas` (`rodadas`): `{ negociacaoId,
  coletaId, compradorId, vendedorId, maxRodadas, rodadaAtual, rodadas[],
  pendente, podeResponder, podeContrapropor }`. `valorProposto` de `rodadas[]`
  e de `pendente` passa pelo codec como os outros.

**Quem faz o transporte, `ColetasApi` e `ComprasApi`:**

- `GET /coletas` e `GET /coletas/:id`: cada coleta ganha `modosTransporte`
  (`terceiro`, `comprador`, `vendedor`) e `previaFechamento` (`null` ou
  `{ retirada, entrega_gerador, terceirizada }`, cada uma com `valorMaterial`,
  `freteCobrado`, `comissaoComprador`, `totalComprador` em reais). O codec
  converte os campos aninhados, que já estavam na lista.
- `POST /coletas`: sem mudança de forma; as janelas vão com uma das três listas
  exatas de `tiposLogistica` (`['terceirizada']`, `['retirada',
  'terceirizada']`, `['entrega_gerador']`).
- `POST /compras/:id/agendar` e `PATCH /compras/:id/logistica`: 400 quando a
  modalidade não pertence à janela; o app só oferece as da janela.

**A Minha Rota (RF32), `RotaApi`:**

- **Nova** `GET /rota/minha?dia=AAAA-MM-DD` (`minha(dia:)`): `{ dia,
  fusoHorario, total, paradas[] }`, paradas já em ordem. Sem `dia`, o servidor
  usa hoje em America/Sao_Paulo; o app sempre manda o dia (o de hoje em São
  Paulo, UTC−3). Não tem campo de dinheiro.

O backend também pode incluir `empresa` em `roles`. O enum exigido pelo card
reconhece `gerador`, `comprador`, `transportadora` e `cooperativa`: qualquer outro papel,
assim como lista ausente/vazia, provoca `UnknownRoleException`. Nunca há fallback
para gerador. Listas JSON serializadas pelo Prisma são aceitas.

## Verificação

Testes em `test/core/api/` cobrem transporte, autenticação, erros, despertar,
timeout, dinheiro, contrato da API, papéis, contrapropostas, rodadas, prévia do
fechamento, rota do dia, Pix e download sem rede real. Execute `flutter test test/core/api/` e `flutter analyze` em
`mobile/`. O teste de contrato requer o checkout completo do monorepo.
