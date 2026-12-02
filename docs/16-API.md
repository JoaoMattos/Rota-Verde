# 16 API REST

Referência das rotas da API do Rota Verde (NestJS, pasta `api/`). Tudo aqui foi lido do código em `api/src`: os
controllers, os DTOs, os guards e o `main.ts`. Quando o código mudar, este arquivo muda junto (ver a seção 6).

## 1 Visão geral

| Item | Valor |
|---|---|
| Endereço base (produção) | `https://rota-verde-api.onrender.com/api` |
| Endereço base (local) | `http://localhost:3000/api` (porta da variável `PORT`, padrão 3000) |
| Prefixo global | `api`, definido em `main.ts` com `app.setGlobalPrefix('api')` |
| Formato | JSON na entrada e na saída. Exceções: PDF (`application/pdf`) e CSV (`text/csv`), indicadas em cada rota |
| Tamanho do corpo | Até cerca de 15 MB por requisição, o bastante para um anúncio com o máximo de fotos e miniaturas (`api/src/comum/limite-do-corpo.ts`) |
| Documentação interativa | `https://rota-verde-api.onrender.com/api/docs` (Swagger), gerada do código; o JSON fica em `/api/docs-json` |
| CORS | Aceita qualquer origem (`origin: true`), com `credentials: true`, e expõe o cabeçalho `Content-Disposition` para o navegador ler o nome dos arquivos baixados |

As rotas das tabelas vêm **depois** do endereço base: `POST /auth/login` quer dizer
`POST https://rota-verde-api.onrender.com/api/auth/login`.

**Validação.** Um `ValidationPipe` global roda em todas as rotas com:

- `whitelist: true`: campo que não está declarado no DTO é descartado (não gera erro);
- `transform: true` e `enableImplicitConversion`: textos da query string e do corpo viram número ou booleano
  conforme o tipo declarado no DTO.

**Códigos de sucesso.** Padrão do NestJS: `200` para GET e PATCH; `201` para POST. Exceções:
`POST /frete/sugestao` responde `200` e `POST /logs/navegador` responde `204`.

## 2 Autenticação e papéis

### 2.1 Token

1. `POST /auth/login` (ou `POST /auth/register`) devolve `{ "access_token": "...", "user": { ... } }`. O `user` vem
   sem o hash da senha.
2. As rotas protegidas exigem o cabeçalho `Authorization: Bearer <access_token>`.
3. O token é um JWT com `sub` (id do usuário) e `email`, assinado com `JWT_SECRET` e válido por **7 dias**.
4. A cada requisição o usuário é lido de novo no banco. Conta inexistente ou suspensa (`ativo = false`) recebe 401
   (`Usuário não encontrado ou inativo`), mesmo com token dentro da validade.

### 2.2 Papéis

Os papéis ficam na coluna `roles` do usuário e são definidos no cadastro pelo campo `perfis`:

| Perfil no cadastro (`perfis`) | Papéis gravados |
|---|---|
| `geradora` (padrão quando `perfis` vem vazio) | `gerador` |
| `compradora` | `comprador` |
| `transportadora` | `transportadora` |
| `cooperativa` | `cooperativa`, `comprador`, `transportadora` |
| `userType: "Empresa"` (soma-se aos acima) | `empresa` |

O papel `admin` **não** sai do cadastro nem de `PATCH /users/me` (o campo `roles` é ignorado ali). Ele é concedido
pelo script `npm run admin:criar` ou por outro administrador em `PATCH /admin/contas/:id/papeis`.

**Onde o papel é exigido.** Pelo `RolesGuard` com `@Roles(...)`:

- `@Roles('transportadora')`: as rotas de `/transporte`;
- `@Roles('admin')`: todo o controller `/admin`.

Nas demais rotas o que conta é **participar da operação**: o serviço confere se quem chama é o vendedor (gerador),
o comprador ou a transportadora daquela coleta, e responde 403 se não for.

### 2.3 Como ler a coluna "Acesso"

| Valor | Significado |
|---|---|
| público | Sem token |
| login | Exige `Authorization: Bearer` válido (`JwtAuthGuard`) |
| papel `transportadora` / papel `admin` | Login e o papel exigido pelo `RolesGuard` |
| (entre parênteses) | Regra conferida no serviço, não no guard. Quem não cumpre recebe 403 |

As rotas públicas não declaram guard.

## 3 Erros

As respostas de erro seguem o formato padrão do NestJS.

Erro lançado pelo código (`NotFoundException('Coleta não encontrada')`, por exemplo):

```json
{ "message": "Coleta não encontrada", "error": "Not Found", "statusCode": 404 }
```

Erro de validação do DTO: `message` é uma **lista**, uma frase por regra violada:

```json
{ "message": ["informe um e-mail válido", "informe a senha"], "error": "Bad Request", "statusCode": 400 }
```

Em listas aninhadas a frase vem prefixada pelo caminho do campo, por exemplo `materiais.0.categoria deve ser uma de: ...`.
O cliente deve tratar `message` como texto **ou** lista de textos.

| Código | Quando acontece |
|---|---|
| 400 | DTO inválido; id que não é número (`Validation failed (numeric string is expected)`, do `ParseIntPipe`); regra de negócio recusada (status errado, valor inválido) |
| 401 | Sem token, token inválido ou vencido (`Unauthorized`); conta suspensa; login com credenciais erradas (`Credenciais inválidas`); senha atual errada em `PATCH /auth/senha` |
| 403 | Papel exigido ausente (`Esta operação exige um dos seguintes perfis: ...`); usuário que não participa da coleta |
| 404 | Registro inexistente; rota inexistente (`Cannot GET /api/...`) |
| 409 | Cadastro com e-mail, CPF ou CNPJ já usado |
| 500 | Erro interno: `{ "statusCode": 500, "message": "Internal server error" }` |

## 4 Rotas por módulo

### 4.1 Situação do servidor

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/` (ou seja, `/api`) | público | Identifica o servidor: `nome`, `commit` publicado, `branch` e `iniciadoEm` |
| GET | `/health` | público | `status: ok` e `database: connected`; com o banco fora, `status: degraded` e `database: error` (ainda 200) |
| GET | `/diagnostico/cep/:cep` | público | Diz qual provedor resolve o CEP e com que coordenada. Só leitura |

### 4.2 Autenticação (`/auth`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| POST | `/auth/login` | público | Entra e devolve `access_token` e `user`. Todo login, certo ou errado, vai para a trilha de auditoria. Depois de 5 tentativas erradas do mesmo e-mail e IP em 15 minutos, responde 429 com o tempo de espera no cabeçalho `Retry-After` |
| POST | `/auth/register` | público | Cria a conta (e a empresa, quando é pessoa jurídica com CNPJ) e já devolve `access_token` e `user` |
| PATCH | `/auth/senha` | login | Troca a senha de quem está logado, exigindo a senha atual. Depois de 5 senhas atuais erradas do mesmo usuário em 15 minutos, responde 429 com o tempo de espera |

**Corpo de `POST /auth/login`**

| Campo | Tipo | Obrigatório |
|---|---|---|
| `email` | texto (e-mail) | sim |
| `password` | texto | sim |

**Corpo de `POST /auth/register`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `nomeCompleto` | texto, até 255 | sim | |
| `email` | texto (e-mail) | sim | Único |
| `password` | texto | sim | Mínimo 8 caracteres, com uma maiúscula, um número e um caractere especial |
| `endereco` | texto, até 500 | sim | Usado para buscar a coordenada da conta |
| `cep` | texto, até 10 | sim | |
| `numero` | texto, até 20 | sim | |
| `userType` | `Pessoa Fisica` ou `Empresa` | sim | |
| `perfis` | lista de `geradora`, `compradora`, `transportadora`, `cooperativa` | não | Vazio vira `geradora`. Ver 2.2 |
| `cpf` | texto, até 14 | não | Único |
| `cnpj` | texto, até 18 | não | Único. Com `userType: Empresa`, cria ou reaproveita a empresa desse CNPJ |
| `razaoSocial` | texto, até 255 | não | Sem ele, a empresa usa `nomeCompleto` |
| `telefone` | texto, até 20 | não | |

**Corpo de `PATCH /auth/senha`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `senhaAtual` | texto | sim | Errada: 401 `Senha atual incorreta` |
| `novaSenha` | texto | sim | Mesma regra do cadastro; igual à atual: 400 |

### 4.3 Usuários (`/users`)

A empresa da conta, criada no cadastro, vem dentro de `GET /users/me`, no campo `empresa`.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/users/me` | login | Dados da própria conta, com a empresa, sem o hash da senha |
| PATCH | `/users/me` | login | Altera a própria conta |
| GET | `/users/:id/profile` | público | Perfil público: nome, foto, sobre, cidade, papéis, certificados e empresa |

**Corpo de `PATCH /users/me`** (todos opcionais): `nomeCompleto`, `telefone`, `endereco`, `cep`, `numero`, `complemento`,
`cidade`, `estado`, `latitude`, `longitude` e `sobre`. Campo fora dessa lista é descartado; valor inválido recebe 400 com a
mensagem em português.

### 4.4 Materiais (`/materiais`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/materiais/tipos` | público | Catálogo de tipos de material, em `{ "data": [...] }` |

### 4.5 Coletas e ofertas (`/coletas`)

A coleta é o anúncio (card) de venda de resíduo publicado pelo vendedor (gerador).

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/coletas` | público | Lista as coletas ativas, **paginada**, da mais nova para a mais antiga |
| POST | `/coletas` | login | Publica uma coleta; quem chama vira o vendedor. Grava também o frete sugerido |
| GET | `/coletas/:id` | público | Detalhe de uma coleta. As fotos de entrega do comprador só aparecem para o vendedor, o comprador, a transportadora da coleta ou um administrador |
| GET | `/coletas/:id/fotos/:indice` | público | A foto inteira do resíduo, como imagem (`image/jpeg`, `png` ou `webp`), com cache de 7 dias e `ETag`; o índice conta as fotos de todos os materiais, em ordem |
| PATCH | `/coletas/:id/status` | login (vendedor, comprador ou transportadora da coleta) | Move o status por uma ação |
| GET | `/coletas/:id/disponibilidades` | público | Janelas de data e hora da coleta |
| POST | `/coletas/:id/disponibilidades` | login (vendedor da coleta) | Acrescenta janelas |

**Query de `GET /coletas`**

| Parâmetro | Padrão | Observação |
|---|---|---|
| `page` | 1 | |
| `limit` | 20 | Máximo de 100 |
| `status` | todos | `disponivel`, `negociando`, `agendada`, `em_transito`, `finalizada`, `cancelada` |
| `gerador_id` | todos | Coletas de um vendedor |

Resposta: `{ "data": [...], "meta": { "total", "page", "limit", "totalPages" } }`. Cada item traz
`modalidadesEntrega` (a união das modalidades das janelas) e `totalDeFotos`; o frete sugerido não sai nesta lista. A lista leva só a
miniatura da primeira foto (em `materiais[].fotos`), nunca a foto inteira, e é guardada em cache por 20 segundos, apagado a cada
gravação. No detalhe, cada foto vem como `{ "miniatura", "url" }`, com a `url` relativa ao endereço base, por exemplo
`/coletas/12/fotos/0`.

**Corpo de `POST /coletas`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `enderecoOrigem` | texto, até 500 | sim | |
| `cepOrigem` | texto `00000-000` | não | Só para buscar a coordenada; não é gravado |
| `latOrigem`, `lngOrigem` | número | não | Coordenada válida |
| `modeloPreco` | `fixo`, `fixo_negociavel` ou `negociavel` | sim | |
| `precoSugerido` | número > 0 | depende | Obrigatório em `fixo` e `fixo_negociavel`; proibido em `negociavel` |
| `precoFrete` | número ≥ 0 | sim | Zero quer dizer frete por conta do vendedor |
| `quantidadeEstimada` | texto, até 100 | sim | Ex.: `Aprox. 50kg` |
| `observacoes` | texto | não | |
| `formasPagamento` | lista de `pix`, `dinheiro`, `cartao`, `boleto`, `transferencia` | não | |
| `materiais` | lista, ao menos 1 | sim | Itens abaixo |
| `materiais[].categoria` | `plastico`, `papel`, `papelao`, `vidro`, `metal`, `oleo`, `eletronico`, `organico`, `outro` | sim | |
| `materiais[].descricao` | texto, até 255 | sim | |
| `materiais[].quantidadeEstimadaKg` | número > 0 | não | Usado na sugestão de frete |
| `materiais[].precoPorKg` | número ≥ 0 | não | |
| `materiais[].fotos` | lista de textos (`data:image/jpeg`, `png` ou `webp` em base64) | sim | O anúncio precisa de ao menos 1 foto e aceita até 5, cada uma de até 2 MB |
| `materiais[].miniaturas` | lista de textos ou `null`, na mesma ordem das fotos | não | Miniatura de cada foto, de até 60 KB; a web e o aplicativo geram com cerca de 320 px |
| `disponibilidades` | lista, ao menos 1 | sim | Itens abaixo |
| `disponibilidades[].dia` | texto `AAAA-MM-DD` | sim | |
| `disponibilidades[].horaInicio`, `horaFim` | texto `HH:MM` | sim | |
| `disponibilidades[].tiposLogistica` | lista de `retirada`, `entrega_gerador`, `terceirizada`, ao menos 1 | sim | |
| `ativo` | booleano | não | |
| `compradorId` | inteiro | não | |

**Corpo de `PATCH /coletas/:id/status`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `action` | texto | sim | Ações abaixo |
| `motivo` | texto | não | Usado em `cancel` |

| Ação | De | Para | Restrição |
|---|---|---|---|
| `negotiate` | `disponivel` | `negociando` | |
| `approve` | `disponivel`, `negociando` | `agendada` | Recusada se a coleta já tem comprador (use o fluxo de `/compras`) |
| `start_transit` | `agendada` | `em_transito` | Exige pagamento em custódia |
| `complete` | `agendada`, `em_transito` | `finalizada` | Recusada se a coleta já tem comprador |
| `cancel` | `disponivel`, `negociando`, `agendada` | `cancelada` | Recusada com pagamento em custódia (use a desistência ou a recusa em `/compras`) |

**Corpo de `POST /coletas/:id/disponibilidades`:**
`{ "disponibilidades": [ { "dia", "horaInicio", "horaFim", "tiposLogistica": [...] } ] }`, com as mesmas regras de
`POST /coletas`.

### 4.6 Frete (`/frete`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| POST | `/frete/sugestao` | login | Sugere o preço do frete a partir dos materiais. Não grava nada; responde 200 |

**Corpo**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `materiais` | lista, ao menos 1 | sim | |
| `materiais[].categoria` | mesmas categorias de `POST /coletas` | sim | |
| `materiais[].quantidadeEstimadaKg` | número > 0 | não | Sem peso, o serviço assume um padrão e avisa |
| `cepOrigem` | texto `00000-000` | não | Registrado na memória de cálculo |
| `quantidadeEstimada` | texto, até 100 | não | Quando traz kg, t ou g, pesa os materiais sem peso próprio |

### 4.7 Compras e negociação (`/compras`)

Todas exigem login (guard no controller). `:coletaId` é o id da coleta; `:negociacaoId` é o id de uma proposta.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| POST | `/compras/:coletaId/aceitar` | login (não pode ser o vendedor) | Compra pelo preço fixo (`fixo` ou `fixo_negociavel`). A coleta vai para `negociando` e fica reservada por 30 minutos |
| POST | `/compras/:coletaId/proposta` | login (não pode propor na própria coleta, salvo a contraproposta do vendedor) | Envia proposta de preço, contraproposta ou nova rodada. Máximo de 5 rodadas |
| PATCH | `/compras/negociacao/:negociacaoId/aceitar` | login (a parte que não propôs) | Aceita a proposta ou a contraproposta |
| PATCH | `/compras/negociacao/:negociacaoId/recusar` | login (a parte que não propôs) | Recusa a proposta ou a contraproposta |
| GET | `/compras/negociacao/:negociacaoId/rodadas` | login (participante da negociação) | Histórico da negociação, rodada a rodada |
| GET | `/compras/minhas-propostas` | login | Propostas que o usuário fez |
| GET | `/compras/propostas-recebidas` | login | Propostas recebidas nas coletas do usuário |
| POST | `/compras/:coletaId/agendar` | login (comprador da coleta) | Reserva uma janela de disponibilidade |
| PATCH | `/compras/:coletaId/desistir` | login (comprador da coleta) | Desiste da compra enquanto a coleta está em `negociando` |
| PATCH | `/compras/:coletaId/responder-compra` | login (vendedor da coleta) | Aceita ou recusa a compra |
| PATCH | `/compras/:coletaId/logistica` | login (comprador da coleta) | Escolhe a modalidade de entrega |
| PATCH | `/compras/:coletaId/finalizar-entrega` | login (comprador da coleta) | Confirma o recebimento com foto; a coleta vira `finalizada` e o valor sai da custódia |
| GET | `/compras/:coletaId/transacao` | login (participante da coleta) | Valores da transação |

**Corpos**

| Rota | Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|---|
| `proposta` | `valorProposto` | número > 0 | sim | |
| | `justificativa` | texto | não | |
| | `negociacaoPaiId` | inteiro | não | Proposta a que esta responde (contraproposta ou nova rodada) |
| `agendar` | `disponibilidadeId` | inteiro | sim | |
| | `tipoLogistica` | texto | não | |
| `responder-compra` | `aceitar` | booleano | sim | |
| | `motivo` | texto | não | |
| `logistica` | `tipoLogistica` | `retirada`, `entrega_gerador` ou `terceirizada` | sim | |
| `finalizar-entrega` | `fotos` | lista de textos (data URL) | sim | Ao menos 1; cada uma até 2 MB |
| | `quantidadeRealKg` | número | não | |
| | `observacoes` | texto | não | |

`aceitar` e `desistir` não têm corpo.

### 4.8 Pagamentos (`/pagamentos`)

O provedor de pagamento ativo é o simulado. A API não recebe número de cartão: o cartão é escolhido entre os
cartões de teste publicados em `GET /pagamentos/provedor`.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/pagamentos/provedor` | público | Descreve o provedor ativo: meios aceitos, cartões de teste e o aviso de simulação |
| POST | `/pagamentos/:coletaId` | login (comprador da coleta) | Abre a cobrança da compra |
| GET | `/pagamentos/:coletaId` | login (comprador, vendedor ou transportadora da coleta) | Consulta o pagamento da coleta |
| POST | `/pagamentos/:pagamentoId/confirmar-simulado` | login (comprador do pagamento) | Confirma o Pix simulado |
| PATCH | `/pagamentos/:pagamentoId/cancelar` | login (comprador do pagamento) | Cancela uma cobrança que ainda aguarda pagamento |

Atenção ao parâmetro: as rotas de abrir e consultar usam o id da **coleta**; as de confirmar e cancelar usam o id do
**pagamento**.

**Corpo de `POST /pagamentos/:coletaId`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `meio` | `pix`, `credito` ou `debito` | sim | Precisa estar entre os meios do provedor ativo |
| `cartaoTeste` | `aprovado`, `recusado_saldo`, `recusado_fraude` ou `sem_resposta` | depende | Obrigatório quando `meio` não é `pix` |
| `parcelas` | inteiro de 1 a 12 | não | |

**Corpo de `POST /pagamentos/:pagamentoId/confirmar-simulado`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `resultado` | `aprovado` ou `recusado` | não | Padrão `aprovado` |

### 4.9 Transporte (`/transporte`)

Todas exigem login e o papel `transportadora` (`JwtAuthGuard`, `RolesGuard` e `@Roles('transportadora')`).
`:propostaId` é o id de um pedido de transporte.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/transporte/disponiveis` | papel `transportadora` | Pedidos de transporte pendentes de outros solicitantes |
| PATCH | `/transporte/:propostaId/aceitar-fixo` | papel `transportadora` (não pode ser o solicitante) | Aceita o transporte pelo preço fixo |
| GET | `/transporte/minhas-propostas` | papel `transportadora` | Transportes da transportadora |

### 4.10 Rota do dia (`/rota`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/rota/minha` | login | Paradas do dia do usuário ("A Minha Rota") |

**Query:** `dia` no formato `AAAA-MM-DD`. Sem ele, vale o dia de hoje em America/Sao_Paulo. Formato inválido: 400.

Entram as coletas `agendada` ou `em_transito` em que o usuário é a transportadora, o comprador que retira
(`retirada`) ou o vendedor que entrega (`entrega_gerador`).

### 4.11 Documentos (`/documentos`)

NF-e e MTR da compra, emitidos pelo provedor de documentos ativo.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/documentos/provedor` | público | Descreve o provedor de documentos ativo e o aviso que acompanha os documentos |
| GET | `/documentos/:coletaId` | login (comprador, vendedor ou transportadora da coleta) | Lista os documentos da compra |
| GET | `/documentos/item/:documentoId` | login (participante da coleta) | Conteúdo do documento (XML da NF-e ou JSON do MTR) em JSON, junto com `simulado` e `aviso` |
| GET | `/documentos/item/:documentoId/pdf` | login (participante da coleta) | O impresso em **PDF** (`application/pdf`, baixado como anexo, sem cache) |
| POST | `/documentos/:coletaId/reemitir` | login (comprador ou vendedor da coleta) | Manda emitir os documentos de novo |

### 4.12 Mensagens e chat (`/mensagens`)

Todas exigem login. Só o vendedor, o comprador e a transportadora da coleta acessam a conversa.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/mensagens/conversas` | login | Lista as conversas do usuário |
| GET | `/mensagens/anexo/:mensagemId` | login (participante) | Conteúdo do anexo de uma mensagem (data URL da imagem) |
| GET | `/mensagens/:coletaId/novas` | login (participante) | Mensagens novas desde um id (polling). Até 100 por chamada; não marca como lida |
| GET | `/mensagens/:coletaId` | login (participante) | Abre a conversa e marca como lida (a busca não marca) |
| POST | `/mensagens/:coletaId/lida` | login (participante) | Marca a conversa como lida |
| POST | `/mensagens/:coletaId` | login (participante) | Envia mensagem com texto, imagem ou os dois |

**Query**

| Rota | Parâmetro | Observação |
|---|---|---|
| `GET /mensagens/:coletaId/novas` | `depoisDe` | Inteiro ≥ 0; último id que o cliente já tem. Ausente vale 0 |
| `GET /mensagens/:coletaId` | `q` | Busca no texto, até 200 caracteres |

`GET /mensagens/:coletaId` devolve as 500 mensagens mais recentes da conversa; `truncado: true` indica que a
conversa tem mais mensagens que essas.

**Corpo de `POST /mensagens/:coletaId`** (ao menos `texto` ou `anexo`)

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `texto` | texto, até 5000 | não | |
| `anexo` | objeto | não | Campos abaixo |
| `anexo.tipo` | `image/jpeg`, `image/png` ou `image/webp` | sim, se houver anexo | |
| `anexo.nome` | texto, 1 a 200 | sim, se houver anexo | |
| `anexo.conteudo` | texto (data URL em base64) | sim, se houver anexo | Até 2 MB decodificados |

### 4.13 Notificações (`/notificacoes`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/notificacoes` | login | As 50 notificações mais recentes e `unreadCount` (não lidas) |
| PATCH | `/notificacoes/mark-read` | login | Marca todas como lidas e devolve quantas mudaram |

### 4.14 Preferências (`/preferencias`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/preferencias` | login | Preferências da própria conta |
| PATCH | `/preferencias` | login | Altera só os blocos enviados; o que não vier é preservado |

**Corpo de `PATCH /preferencias`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `aparencia` | objeto | não | Até 2048 caracteres em JSON. `tema`, se vier, é `claro`, `escuro` ou `sistema`. Outras chaves são gravadas como vieram |
| `notificacoes` | objeto `{ categoria: booleano }` | não | Categorias: `negocio`, `pagamento`, `transporte`, `documento`, `mensagem`, `sistema`. Categoria desconhecida, valor não booleano ou `sistema: false` são recusados com 400 |

### 4.15 Logs do navegador (`/logs`)

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| POST | `/logs/navegador` | público | O front relata erros do navegador. Token é opcional e só identifica quem usava. Responde sempre 204 |

**Corpo:** `{ "eventos": [ ... ] }`, até 20 eventos por envio e 60 por IP por minuto. Evento fora destas regras é
descartado.

| Campo do evento | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `tipo` | `tela`, `erro_js`, `promessa`, `rede`, `servico_externo`, `recurso` ou `carregamento` | sim | |
| `mensagem` | texto, até 500 | sim | |
| `detalhe` | texto, até 4000 | não | |
| `url`, `pagina` | texto | não | |
| `metodo` | texto, até 10 | não | |
| `status` | inteiro de 0 a 999 | não | |
| `tela` | texto, até 100 | não | |
| `versao` | texto, até 30 | não | |
| `ocorrencias` | inteiro de 1 a 10.000 | não | Padrão 1 |
| `ocorridoEm` | data ISO | não | Fora dos últimos 7 dias, vale a hora do recebimento |

## 5 Administração (`/admin`)

Todas as rotas exigem o papel `admin`: `JwtAuthGuard`, `RolesGuard` e `@Roles('admin')` ficam na classe inteira.
As exportações, a abertura de documentos fiscais, as alterações de conta e a sincronização de pedidos são gravadas
na trilha de auditoria com o nome de quem fez.

### 5.1 Rotas

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | `/admin/acesso` | papel `admin` | Confirma que o token vale como administrador: `{ admin: true, usuario: { id, nome } }` |
| GET | `/admin/torre` | papel `admin` | Visão geral: contadores (pedidos ativos, em trânsito, usuários online nos últimos 5 minutos, requisições, erros 5xx, p95), mapa, eventos e séries |
| GET | `/admin/pedidos` | papel `admin` | Lista os pedidos numerados (`PED-000012`), **paginada**, com contagem por status |
| GET | `/admin/pedidos/exportar` | papel `admin` | Exporta os pedidos filtrados em **CSV** |
| POST | `/admin/pedidos/sincronizar` | papel `admin` | Sincroniza os pedidos agora e devolve o resultado |
| GET | `/admin/pedidos/:id` | papel `admin` | Detalhe de um pedido |
| GET | `/admin/pedidos/:id/documentos/:documentoId` | papel `admin` | Conteúdo de um documento do pedido (XML ou JSON), com o aviso de simulação |
| GET | `/admin/pedidos/:id/documentos/:documentoId/pdf` | papel `admin` | O documento em **PDF** (DANFE ou MTR impresso) |
| GET | `/admin/anuncios` | papel `admin` | Lista as coletas (anúncios), com ou sem compra, **paginada** |
| GET | `/admin/anuncios/exportar` | papel `admin` | Exporta os anúncios filtrados em **CSV** |
| GET | `/admin/anuncios/:id` | papel `admin` | Detalhe de um anúncio |
| GET | `/admin/contas` | papel `admin` | Lista as contas, **paginada**, com totais por situação e por papel |
| GET | `/admin/contas/:id` | papel `admin` | Detalhe de uma conta |
| PATCH | `/admin/contas/:id/situacao` | papel `admin` | Suspende ou reativa uma conta |
| PATCH | `/admin/contas/:id/papeis` | papel `admin` | Troca os papéis de uma conta, inclusive `admin` |
| GET | `/admin/logs/api` | papel `admin` | Chamadas à API registradas, **paginada** |
| GET | `/admin/logs/api/resumo` | papel `admin` | Resumo das chamadas à API |
| GET | `/admin/logs/api/exportar` | papel `admin` | Exporta as chamadas filtradas em **CSV** |
| GET | `/admin/logs/navegador` | papel `admin` | Erros relatados pelo navegador, **paginada** |
| GET | `/admin/logs/navegador/exportar` | papel `admin` | Exporta os erros do navegador em **CSV** |
| GET | `/admin/logs/processos` | papel `admin` | Linha do tempo de eventos por processo |
| GET | `/admin/auditoria` | papel `admin` | Trilha de auditoria, **paginada** |
| GET | `/admin/auditoria/resumo` | papel `admin` | Resumo da trilha (contagem por ação, ações de administradores) |
| GET | `/admin/auditoria/exportar` | papel `admin` | Exporta a trilha filtrada em **CSV** |
| GET | `/admin/saude` | papel `admin` | Saúde do servidor: latência do banco e atividade das últimas 24 horas |
| GET | `/admin/financeiro` | papel `admin` | Painel financeiro do período (somente leitura) |
| GET | `/admin/ajustes` | papel `admin` | Configuração em vigor (taxas, prazos, limites, papéis editáveis, ambiente). Somente leitura |

### 5.2 Paginação e exportação

- **Paginação:** `pagina` (padrão 1) e `tamanho` (máximo 200). A resposta traz `pagina`, `tamanho` e `total`.

| Lista | `tamanho` padrão |
|---|---|
| `/admin/pedidos`, `/admin/anuncios`, `/admin/contas` | 25 |
| `/admin/logs/api`, `/admin/logs/navegador`, `/admin/auditoria` | 50 |

- **Exportação:** as rotas `.../exportar` aceitam os mesmos filtros da lista (sem a paginação) e devolvem
  `text/csv; charset=utf-8` com o arquivo `<nome>-AAAA-MM-DD.csv`. Até 10.000 linhas para pedidos, anúncios e
  auditoria; até 20.000 para os logs.

### 5.3 Filtros (query)

Todos opcionais. `desde` e `ate` são datas ISO.

| Rota | Parâmetros |
|---|---|
| `/admin/pedidos` | `busca` (número do pedido como `PED-000012`, `#12` ou `12`, ou nome, e-mail, CNPJ ou razão social), `status` (`aguardando_agendamento`, `aguardando_aceite`, `aguardando_pagamento`, `aguardando_transportadora`, `pronto_para_coleta`, `em_transporte`, `concluido`, `cancelado`), `logistica` (`retirada`, `entrega_gerador`, `terceirizada`), `desde`, `ate`, `pagina`, `tamanho` |
| `/admin/anuncios` | `busca` (id da coleta ou nome ou e-mail de um participante), `status` (status da coleta), `logistica`, `usuarioId`, `desde`, `ate`, `pagina`, `tamanho` |
| `/admin/contas` | `busca`, `papel`, `situacao` (`ativas`, `suspensas` ou `todas`), `pagina`, `tamanho` |
| `/admin/logs/api` | `metodo`, `status` (`erro`, uma classe como `4xx`, ou um código como `404`), `rota`, `usuarioId`, `entidade`, `entidadeId`, `desde`, `ate`, `pagina`, `tamanho` |
| `/admin/logs/navegador` | `tipo`, `texto`, `tela`, `usuarioId`, `desde`, `ate`, `pagina`, `tamanho` |
| `/admin/logs/processos` | `processos` (lista separada por vírgula: `cadastro`, `oferta`, `negociacao`, `agendamento`, `compra`, `pagamento`, `transporte`, `entrega`, `documentos`, `avaliacao`, `administracao`), `coletaId`, `usuarioId`, `desde`, `ate`, `limite` (1 a 500, padrão 100) |
| `/admin/auditoria` | `acoes` (lista separada por vírgula: `criar`, `atualizar`, `deletar`, `login`, `logout`, `exportar`, `agendar`, `cancelar`, `aprovar`, `recusar`), `entidade`, `ator` (nome ou e-mail), `ip`, `desde`, `ate`, `apenasAdmin`, `apenasFalhas` (`true` ou `false`), `pagina`, `tamanho` |
| `/admin/financeiro` | `periodo`: `24h`, `7d`, `30d` ou `12m` (padrão `30d`) |

### 5.4 Corpos

**`PATCH /admin/contas/:id/situacao`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `ativo` | booleano | sim | `false` suspende, `true` reativa |
| `motivo` | texto, 5 a 300 | só para suspender | Vai para a trilha de auditoria |

O administrador não pode suspender nem reativar a própria conta (403), e a única conta de administrador ativa não
pode ser suspensa (400).

**`PATCH /admin/contas/:id/papeis`**

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `papeis` | lista de textos, até 10 | sim | Valores: `gerador`, `comprador`, `transportadora`, `cooperativa`, `empresa`, `coordenador`, `cooperado`, `admin`. Precisa de ao menos um papel que não seja `admin` |
| `motivo` | texto, até 300 | quando concede ou retira `admin` | Mínimo 5 caracteres nesse caso |

Ninguém retira o próprio acesso de administrador (403), o sistema não fica sem administrador ativo (400) e conta
suspensa não recebe `admin` (400).

## 6 Contagem de rotas e como manter

| Módulo | Rotas |
|---|---|
| Situação do servidor | 3 |
| Autenticação (`/auth`) | 3 |
| Usuários (`/users`) | 3 |
| Materiais (`/materiais`) | 1 |
| Coletas (`/coletas`) | 7 |
| Frete (`/frete`) | 1 |
| Compras e negociação (`/compras`) | 13 |
| Pagamentos (`/pagamentos`) | 5 |
| Transporte (`/transporte`) | 3 |
| Rota do dia (`/rota`) | 1 |
| Documentos (`/documentos`) | 5 |
| Mensagens (`/mensagens`) | 6 |
| Notificações (`/notificacoes`) | 2 |
| Preferências (`/preferencias`) | 2 |
| Logs do navegador (`/logs`) | 1 |
| Administração (`/admin`) | 27 |
| **Total** | **83** |

**Como manter.** Este arquivo é atualizado sempre que um `*.controller.ts`, um DTO, um guard ou o `main.ts` da pasta
`api/src` muda: rota nova, rota removida, regra de acesso, campo de corpo ou parâmetro de consulta. Confira também a
contagem acima. Um controller novo só passa a existir na API depois de registrado em `app.module.ts`.
