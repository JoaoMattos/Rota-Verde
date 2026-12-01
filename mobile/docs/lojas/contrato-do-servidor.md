# O que o aplicativo espera do servidor

O aplicativo já traz prontas as partes que dependem do servidor, mas **só liga
cada uma quando o `GET /health` anuncia que o servidor a tem**. Este arquivo
é o contrato: quem for implementar a rota no servidor (`api/`) deve seguir o
que está aqui, e o app passa a funcionar sem nova versão.

**Estado em 29/10/2026:** na `Dev` (a API da Render) nada disto existe ainda.
O servidor está pronto no branch `feat/api-bloqueio-exclusao-dados` do GitHub
(commits `6c1436e` e `6154657`, 1005 testes), **sem PR e sem merge**. A seção
"Como o servidor responde" mais abaixo diz o que ele faz. O app não chama
nenhuma destas rotas antes de ler o recurso correspondente como `true`.

## `GET /health`

```json
{
  "status": "ok",
  "recursos": {
    "idempotencia": true,
    "exclusaoDeConta": true,
    "bloqueio": true,
    "exportacaoDeDados": true
  },
  "app": { "versaoMinima": "1.0.0" }
}
```

- Cada recurso só vale `true` quando a rota existe **e** funciona. Ausente ou
  `false` desliga a parte do app.
- O app guarda o último valor lido por endereço de servidor, para saber a
  resposta mesmo sem conexão.
- `app.versaoMinima` (`1.2.3`, três números): abaixo dela, o app mostra a tela
  "Atualização necessária" e não deixa usar. Um valor que não seja versão é
  ignorado.

## Recursos

| Recurso no `/health` | O que liga no app | Rotas | Estado |
|---|---|---|---|
| `idempotencia` | mensagens entram na fila sem sinal | cabeçalho `Idempotency-Key` em toda rota que escreve | feito em `feat/api-idempotencia` (não publicado) |
| `exclusaoDeConta` | formulário de excluir a conta | `DELETE /users/me` | feito em `feat/api-bloqueio-exclusao-dados` (não mesclado) |
| `bloqueio` | "Bloquear" na conversa e a lista em Privacidade | `/bloqueios` | feito no mesmo branch; **precisa da migração** `migration-bloqueio.sql` |
| `exportacaoDeDados` | "Exportar meus dados" em Privacidade | `GET /users/me/dados` | feito no mesmo branch (não mesclado) |

### `DELETE /users/me`

- Corpo: `{ "senha": "…" }`. A senha é pedida de novo para que uma sessão
  esquecida aberta não apague a conta.
- **Senha errada responde `403`, nunca `401`**: o app lê `401` como sessão
  vencida e desloga a pessoa.
- Sucesso: `204` (ou `200`). O app sai da conta em seguida.
- O que acontece com os dados (apagar, anonimizar, guardar o que a lei manda
  guardar de documento fiscal e pagamento) é decisão jurídica e precisa estar
  igual à política de privacidade publicada.

### `/bloqueios`

Pedido pela Apple (diretriz 1.2) para todo app com conteúdo de outras pessoas.

- `GET /bloqueios` → `{ "data": [{ "usuarioId": 2, "nome": "…", "bloqueadoEm":
  "2026-10-20T15:00:00.000Z" }] }`: só os bloqueios de quem chama.
- `POST /bloqueios` `{ "usuarioId": 2, "coletaId": 11 }` → `201`. `coletaId` é
  opcional (a conversa de onde a pessoa bloqueou, para a auditoria). Bloquear
  quem já está bloqueado responde sucesso do mesmo jeito. Bloquear a si mesmo é
  `400`.
- `DELETE /bloqueios/:usuarioId` → `204`.

O texto do app promete três coisas, e o servidor tem de cumpri-las:

1. As mensagens novas da pessoa bloqueada **não chegam** a quem bloqueou, e a
   conversa **sai** de `GET /mensagens/conversas` dela.
2. **Compras e entregas em andamento não são canceladas**: o bloqueio é só de
   mensagem.
3. A pessoa bloqueada **não é avisada**.

Além disso: o bloqueio entra na trilha de auditoria, e a equipe precisa de um
jeito de ver quem foi bloqueado por muita gente (a Apple espera resposta a
denúncias em até 24 horas).

### `GET /users/me/dados`

Exportação dos dados pessoais da conta (LGPD, art. 18, portabilidade).

- Resposta: um JSON (objeto) com o que o servidor guarda **sobre a pessoa**:
  cadastro e endereço, coletas em que participa, propostas, mensagens que
  enviou, pagamentos (valores como o servidor guarda), notificações,
  preferências e consentimentos.
- **Sem** hash de senha, tokens nem dados de outras pessoas além do mínimo
  (o nome da outra parte numa negociação).
- O app entrega o arquivo como veio (`rota-verde-meus-dados-AAAA-MM-DD.json`)
  à folha de compartilhamento do sistema, sem converter valores.
- Sugestão de limite: uma exportação por minuto por conta.

## Como o servidor responde (`feat/api-bloqueio-exclusao-dados`)

**`GET /health`** anuncia os três recursos e `app.versaoMinima`.
`bloqueio` só é `true` depois de a migração rodar (o código pode subir antes,
sem quebrar nada). `APP_VERSAO_MINIMA=1.2.0` na Render barra versões abaixo
dela; sem a variável ninguém é barrado. `APP_RECURSOS_DESLIGADOS=exclusaoDeConta`
(nomes separados por vírgula) tira um recurso do anúncio sem mexer no código.

**`DELETE /users/me`** — *anonimiza*, não apaga a linha (as chaves estrangeiras
em cascata levariam o histórico financeiro e fiscal):

- Sai: nome, e-mail, CPF/CNPJ, telefone, endereço, coordenadas, foto, "sobre",
  certificados, documentos do perfil, preferências, senha, notificações, sessões,
  controle de leitura das conversas, bloqueios dos dois lados e IP/navegador dos
  consentimentos. O cadastro passa a se chamar "Usuário removido" e o e-mail
  fica livre para um novo cadastro.
- Fica: coletas, negociações, pagamentos, transações, pedidos, documentos,
  mensagens do chat, avaliações, trilha de auditoria e registro de acessos.
- Senha errada: **403** (`Senha incorreta`). 5 erros em 15 minutos: **429**.
- **409** com texto pronto para a tela quando há compra/venda/entrega em
  andamento, pagamento em custódia ou rota em andamento, e para conta de
  administração. Anúncios ainda sem comprador são cancelados junto.
- Sucesso: **204**. O token deixa de valer na hora (a API confere `ativo` no
  banco a cada requisição).

**`/bloqueios`**: `GET` → `{ data: [{ usuarioId, nome, bloqueadoEm }] }`; `POST`
`{ usuarioId, coletaId? }` → 201 (repetir é sucesso; a si mesmo é 400; pessoa
inexistente é 404; `coletaId` de conversa que a pessoa não integra é 400);
`DELETE /bloqueios/:usuarioId` → 204. Sem a tabela as três respondem **503**.
O chat esconde de quem bloqueou o que a pessoa bloqueada escreve (conversa,
polling, não lidas, prévia, anexo e "visto"), mantém as linhas do sistema, e a
conversa sai da lista quando todas as outras partes foram bloqueadas. Quem foi
bloqueado continua enviando e não percebe nada. `GET /admin/bloqueios?minimo=3`
lista quem foi bloqueado por muita gente.

**`GET /users/me/dados`**: JSON com conta, empresa, preferências,
consentimentos, coletas, negociações, propostas de frete, mensagens enviadas,
pagamentos, transações, pedidos, resumo dos documentos, avaliações,
notificações, bloqueios e os últimos 200 acessos. Traz `truncado` (tipos
cortados no teto de linhas) e `naoIncluido` (hash de senha, fotos, conteúdo de
anexos e de documentos fiscais, dados de Pix, dados de terceiros). **429** se
pedir duas vezes em um minuto.

## Rotas da versão final do TCC (30/11/2026), sem recurso no `/health`

Escritas junto com a API no ramo `feat/requisitos-do-tcc`. Ao contrário das de
cima, **não passam por um recurso do `/health`**: o app as chama direto, e um
servidor que ainda não as tem responde 404, que a tela trata como "não foi
possível carregar" (rota do dia), "histórico indisponível" (rodadas) ou a
mensagem da recusa (contraproposta). O detalhe de cada campo está em
`lib/core/api/README.md`.

| Requisito | O que liga no app | Rotas |
|---|---|---|
| RF23, contraproposta em rodadas (até 5) | "Contrapropor" na proposta recebida; "Aceitar", "Recusar" e "Nova proposta" na contraproposta, em Comprar; histórico das rodadas nos dois lados | `POST /compras/:coletaId/proposta` com `negociacaoPaiId`; `PATCH /compras/negociacao/:id/aceitar` e `/recusar` respondidos por quem não propôs; `contraproposta` e `maxRodadas` em `GET /compras/minhas-propostas` e `/propostas-recebidas`; **nova** `GET /compras/negociacao/:id/rodadas` |
| Quem faz o transporte (decisão do dono do projeto) | "Quem faz o transporte?" por horário no cadastro; "Você tem transporte próprio?" e o total que muda na hora no checkout | `modosTransporte` e `previaFechamento` em `GET /coletas` e `/coletas/:id`; as três listas exatas de `tiposLogistica` em `POST /coletas`; 400 em `agendar` e `logistica` fora da janela |
| RF32, A Minha Rota | aba Rota (transportadora) abre na rota do dia; "A minha rota" em Mais para quem compra e busca ou vende e entrega | **nova** `GET /rota/minha?dia=AAAA-MM-DD` |

Os três modos de transporte são combinações de `tiposLogistica` da janela, sem
campo novo: transportadora = `['terceirizada']`, comprador = `['retirada',
'terceirizada']`, vendedor = `['entrega_gerador']`. Combinação antiga vai para
o modo de maior semelhança de Jaccard, com empate na ordem terceiro, comprador,
vendedor; a mesma função existe no app (`ModoDeTransporte.maisProximo`), na API
e na web. No checkout, só as três combinações exatas usam a pergunta nova; as
antigas continuam com a lista de modalidades de antes.

## O que o app ainda não tem por falta de rota ou de decisão

Não há contrato aqui porque falta decidir antes: check-in com foto e GPS (rota
e lugar para guardar a foto), push (serviço de envio e rota de token), foto do
local e do perfil (onde guardar arquivos), número do pedido para o comprador e
endereço de entrega. Estão em `Pendências e Decisões` no cofre do projeto. A
contraproposta do vendedor, que estava nesta lista, entrou em 30/11/2026
(acima).
