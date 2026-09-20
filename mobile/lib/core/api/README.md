# Camada de API — Card #60

Use uma instância compartilhada de `ApiClient` nos endpoints. Após `AuthApi.login`
ou `register`, persista a sessão na camada de autenticação e atribua
`client.token = result.accessToken`. O cliente não persiste credenciais.
Configure `onUnauthorized` para remover a sessão persistida e navegar à entrada.
O callback é aguardado; falhas de navegação não ocultam `UnauthorizedException`.
`close()` encerra o transporte HTTP, inclusive quando injetado.

Base URL: `AppConfig.apiBaseUrl`. Timeout padrão: 30 segundos, incluindo leitura
do corpo. Sem retry automático de escritas. Downloads usam o mesmo tratamento
de autenticação, erros e timeout. Respostas JSON mantêm os envelopes do backend.

## Dinheiro

Valores monetários em parâmetros e respostas dos endpoints são inteiros em
centavos. O NestJS atual recebe/devolve reais (números ou strings Decimal).
`MoneyCodec` converte somente essa representação na borda HTTP, com lista explícita
de campos; não calcula taxas, preços, fretes, descontos ou totais. Precisão
fracionária inferior a um centavo é rejeitada, sem arredondamento silencioso.
Quantidades, coordenadas, fatores e identificadores não são convertidos.
Novos campos monetários do backend precisam ser adicionados ao codec.
Conteúdo fiscal embutido e arquivos PDF permanecem intactos.

## Lacunas verificadas no backend local

- `updateColeta` e `deleteColeta`: não existem PATCH de conteúdo ou DELETE de
  coletas. PATCH `/coletas/:id/status` é uma transição de negócio diferente.
- `getMinhasCompras`: não há listagem de compras por comprador. Listar propostas
  não inclui todas as compras e não substitui esse contrato.
- `iniciarRota`, `finalizarRota`, `enviarPosicao`: não existem rotas de rastreamento.

Esses seis métodos retornam `ApiException` explicitamente, sem inventar URLs nem
simular sucesso. Dependem de contratos/backend futuros; o card não pode ser
considerado integralmente funcional enquanto essas rotas não existirem.

`getMinhasColetas` obtém o usuário em `/users/me` e usa o filtro existente
`gerador_id`. `marcarComoLida` marca **todas** as notificações, conforme o backend.
NF-e/MTR são filtrados pela propriedade `tipo` da listagem `/documentos/:coletaId`;
`downloadDocumento` usa o PDF por documento. Contrapropostas usam `negociacaoPaiId`.

O backend também pode incluir `empresa` em `roles`. O enum exigido pelo card
reconhece somente `gerador`, `comprador`, `transportadora`: qualquer outro papel,
assim como lista ausente/vazia, provoca `UnknownRoleException`. Nunca há fallback
para gerador. Listas JSON serializadas pelo Prisma são aceitas.

## Verificação

Testes em `test/core/api/api_test.dart` cobrem transporte, autenticação, erros,
timeout, dinheiro, papéis, contrapropostas, Pix e download sem rede real.
Execute `flutter test test/core/api/api_test.dart` e `flutter analyze` em `mobile/`.

Nesta execução, `dart format` passou. Análise e testes ficaram bloqueados pelas
permissões de acesso a `.dartServer`, ao cache de pacotes e a
`AppData/Roaming/.flutter_tool_state`, fora do workspace autorizado. Os testes
foram escritos, mas não executados com sucesso; ausência de lint não foi validada.
