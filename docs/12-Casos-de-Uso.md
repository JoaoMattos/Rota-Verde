# 12 Casos de Uso

Detalhamento dos fluxos do Rota Verde, cobrindo o que já opera e o que ainda será construído. Complementa `10-Requisitos-Funcionais.md`.

| Símbolo | Significado |
|---|---|
| ✅ | Fluxo operante |
| 🟡 | Fluxo parcial |
| ⛔ | Fluxo especificado, sem implementação |

> **Aviso para leitura automatizada:** casos marcados 🟡 ou ⛔ descrevem comportamento pretendido, não existente. Passos individuais trazem a marcação quando divergem do estado do caso.

## Visão geral

| ID | Caso de uso | Ator principal | Situação |
|---|---|---|---|
| UC01 | Cadastrar-se na plataforma | A01, A02, A03 | 🟡 |
| UC02 | Autenticar-se | Todos | ✅ |
| UC03 | Recuperar a senha | Todos | 🟡 |
| UC04 | Publicar oferta de resíduo | A01 | 🟡 |
| UC05 | Descobrir ofertas disponíveis | A02, A03 | 🟡 |
| UC06 | Comprar oferta a preço fixo | A02 | ✅ |
| UC07 | Negociar preço da oferta | A02, A01 | ✅ |
| UC08 | Agendar a coleta | A02 | 🟡 |
| UC09 | Definir a logística da operação | A02 | 🟡 |
| UC10 | Contratar o transporte | A03, A02 | 🟡 |
| UC11 | Finalizar a entrega e apurar comissão | A01, A02 | ✅ |
| UC12 | Emitir a documentação da operação | Sistema | ⛔ |
| UC13 | Executar a rota de coleta em campo | A05, A06 | ⛔ |
| UC14 | Consultar indicadores consolidados | A01, A02 | ⛔ |
| UC15 | Avaliar o participante da operação | Todos | ⛔ |

---


## UC01 — Cadastrar-se na plataforma

**Ator principal:** A01 Empresa Geradora, A02 Empresa Compradora, A03 Transportadora  
**Situação:** 🟡  
**Requisitos atendidos:** RF01, RF14  
**Pré-condição:** Nenhuma — é o ponto de entrada  
**Pós-condição:** Conta criada, com perfil correspondente ao tipo escolhido, e usuário autenticado

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O usuário acessa a tela de cadastro | ✅ |
| 2 | O usuário escolhe o tipo de participante que deseja ser | ⛔ hoje só existem pessoa física e empresa |
| 3 | O usuário informa nome, e-mail, senha e documento | ✅ |
| 4 | O sistema consulta o CEP e preenche o endereço | ✅ |
| 5 | O sistema converte o endereço em coordenadas geográficas | ⛔ nunca são gravadas |
| 6 | O sistema valida a força da senha e a unicidade de e-mail e documento | 🟡 força validada só no navegador |
| 7 | O sistema registra o consentimento quanto ao tratamento de dados | ⛔ |
| 8 | O sistema cria a conta com os papéis do tipo escolhido | 🟡 só cria gerador |
| 9 | O sistema autentica o usuário e o encaminha ao ambiente | ✅ |

### Fluxos alternativos e observações

- **2a** Tipo escolhido é transportadora ou compradora: o sistema cria os papéis correspondentes — **não implementado**
- **6a** E-mail ou documento já cadastrado: o sistema informa o conflito e mantém o usuário na tela


## UC02 — Autenticar-se

**Ator principal:** Todos  
**Situação:** ✅  
**Requisitos atendidos:** RF02  
**Pré-condição:** Conta previamente criada e ativa  
**Pós-condição:** Usuário autenticado, com token de acesso válido

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O usuário informa e-mail e senha | ✅ |
| 2 | O sistema localiza a conta e verifica se está ativa | ✅ |
| 3 | O sistema compara a senha com o hash armazenado | ✅ |
| 4 | O sistema emite o token de acesso | ✅ |
| 5 | O sistema registra a sessão para permitir revogação | ⛔ |
| 6 | O sistema registra o acesso na trilha de auditoria | ⛔ |

### Fluxos alternativos e observações

- **3a** Credencial inválida: o sistema informa falha genérica, sem revelar se o e-mail existe
- **2a** Conta inativa: o acesso é negado


## UC03 — Recuperar a senha

**Ator principal:** Todos  
**Situação:** 🟡  
**Requisitos atendidos:** RF13  
**Pré-condição:** Conta previamente criada  
**Pós-condição:** Senha redefinida e código de recuperação invalidado

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O usuário solicita a recuperação informando o e-mail | ✅ |
| 2 | O sistema gera um código de seis dígitos com validade de 15 minutos | ✅ |
| 3 | O sistema envia o código ao e-mail informado | ⛔ o código é gerado e nunca enviado |
| 4 | O usuário informa o código recebido | ✅ |
| 5 | O sistema valida o código e o prazo | ✅ |
| 6 | O usuário define a nova senha e o sistema grava o novo hash | ✅ |

### Fluxos alternativos e observações

- **1a** E-mail inexistente: o sistema responde de forma idêntica, para não revelar cadastros
- **5a** Código expirado ou incorreto: o sistema recusa e permite nova tentativa
- Observação — O código reside apenas em memória do processo, sendo perdido a cada reinício — **limitação atual**


## UC04 — Publicar oferta de resíduo

**Ator principal:** A01 Empresa Geradora  
**Situação:** 🟡  
**Requisitos atendidos:** RF04, RF17, RF18, RF19, RF20, RF21  
**Pré-condição:** Usuário autenticado com perfil de gerador  
**Pós-condição:** Oferta publicada e visível aos demais participantes

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O gerador acessa a tela de publicação | ✅ |
| 2 | O gerador anexa ao menos uma foto do resíduo | ⛔ não há upload no sistema |
| 3 | O gerador informa tipo de material, quantidade aproximada e endereço | 🟡 sem obrigatoriedade verificada no servidor |
| 4 | O gerador escolhe o modelo de preço entre fixo, fixo com propostas e somente propostas | ⛔ |
| 5 | O sistema bloqueia o campo de preço quando a escolha for somente propostas | ⛔ |
| 6 | O gerador publica as janelas de data e hora disponíveis | 🟡 aceito pela API, não enviado pela interface |
| 7 | O gerador define, por janela, a modalidade de entrega admitida | ⛔ |
| 8 | O gerador declara as formas de pagamento que aceita | ⛔ |
| 9 | O sistema publica a oferta e a exibe em Minhas solicitações de coletas | ✅ |

### Fluxos alternativos e observações

- **4a** Modelo somente propostas: a oferta nasce sem preço e só aceita negociação
- **3a** Campo obrigatório ausente: o sistema recusa a publicação — **validação não implementada**


## UC05 — Descobrir ofertas disponíveis

**Ator principal:** A02 Empresa Compradora, A03 Transportadora  
**Situação:** 🟡  
**Requisitos atendidos:** RF08, RF09, RF22, RF23, RF24, RF25  
**Pré-condição:** Usuário autenticado  
**Pós-condição:** Participante identifica uma oferta de interesse

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O participante acessa o mapa de ofertas | ✅ |
| 2 | O sistema exibe um marcador por empresa, posicionado pelo endereço | ⛔ hoje o marcador é por oferta e as coordenadas são fixas |
| 3 | O participante clica no marcador, que se expande no próprio ponto | 🟡 em construção |
| 4 | O sistema exibe o catálogo de materiais e as condições da empresa | ⛔ o catálogo é por oferta, não consolidado |
| 5 | O participante aplica filtros por categoria, região e volume | 🟡 |
| 6 | O participante consulta o perfil público da empresa | 🟡 rota consumida está incorreta |

### Fluxos alternativos e observações

- **2a** Empresa sem coordenadas: o marcador não é exibido — **situação atual de todos os cadastros**


## UC06 — Comprar oferta a preço fixo

**Ator principal:** A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF26, RF06, RF31  
**Pré-condição:** Oferta publicada com modelo de preço fixo ou fixo com propostas  
**Pós-condição:** Oferta reservada ao comprador, com prazo para conclusão

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O comprador abre a oferta e aceita o preço anunciado | ✅ |
| 2 | O sistema verifica que o comprador não é o próprio gerador | ✅ |
| 3 | O sistema verifica que a oferta admite compra direta | ✅ |
| 4 | O sistema registra o comprador e o preço final | ✅ |
| 5 | O sistema define prazo de 30 minutos para conclusão | ✅ |
| 6 | O sistema notifica o gerador | ✅ |

### Fluxos alternativos e observações

- **2a** Comprador é o gerador: a operação é recusada
- **5a** Prazo esgotado sem conclusão: a oferta retorna à condição de disponível e o comprador é notificado
- Observação — Dois compradores conseguem aceitar a mesma oferta, e o segundo substitui o primeiro sem aviso — **defeito conhecido**


## UC07 — Negociar preço da oferta

**Ator principal:** A02 Empresa Compradora, A01 Empresa Geradora  
**Situação:** ✅  
**Requisitos atendidos:** RF27, RF28, RF29  
**Pré-condição:** Oferta publicada com modelo negociável  
**Pós-condição:** Proposta aceita, com preço final definido, ou negociação encerrada

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O comprador envia proposta de valor, com justificativa opcional | ✅ |
| 2 | O sistema registra a proposta com prazo de resposta de 48 horas | ✅ |
| 3 | O sistema notifica o gerador | ✅ |
| 4 | O gerador aceita ou recusa a proposta | ✅ |
| 5 | Aceita: o sistema grava o preço final e recusa automaticamente as demais propostas pendentes | ✅ |
| 6 | O sistema notifica o comprador do resultado | ✅ |

### Fluxos alternativos e observações

- **4a** Recusada: o comprador decide se envia nova proposta
- **4b** Nova proposta: o sistema registra a rodada seguinte, vinculada à anterior
- **2a** Prazo esgotado sem resposta: a proposta é marcada como expirada
- Observação — O código limita a negociação a cinco rodadas; o diagrama não prevê limite — **divergência a resolver**


## UC08 — Agendar a coleta

**Ator principal:** A02 Empresa Compradora  
**Situação:** 🟡  
**Requisitos atendidos:** RF30, RF19  
**Pré-condição:** Preço definido, por aceite direto ou negociação  
**Pós-condição:** Janela reservada e operação agendada

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema apresenta as janelas publicadas pelo gerador | 🟡 depende de UC04, passo 6 |
| 2 | O sistema exibe, por janela, a modalidade de entrega admitida | ⛔ |
| 3 | O comprador escolhe uma janela | ✅ |
| 4 | O sistema reserva a janela e a vincula ao comprador | ✅ |
| 5 | O sistema atualiza a operação para agendada | ✅ |
| 6 | O sistema notifica ambas as partes | ✅ |

### Fluxos alternativos e observações

- **1a** Nenhuma janela publicada: o agendamento fica indisponível — **situação atual, pois a interface não publica janelas**
- **3a** Janela já reservada por outro participante: o sistema recusa e solicita nova escolha


## UC09 — Definir a logística da operação

**Ator principal:** A02 Empresa Compradora  
**Situação:** 🟡  
**Requisitos atendidos:** RF32, RF33, RF34  
**Pré-condição:** Operação agendada  
**Pós-condição:** Modalidade de entrega definida

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema verifica se a janela escolhida admite apenas uma modalidade | ⛔ |
| 2 | Modalidade única: o sistema a define e dispensa a escolha | ⛔ |
| 3 | Mais de uma modalidade: o comprador escolhe entre retirada e entrega | ✅ |
| 4 | Escolhida a entrega, o comprador indica se transporta ou contrata terceiro | ✅ |
| 5 | Contratando terceiro, o sistema cria a solicitação de frete | ✅ |
| 6 | O sistema registra a modalidade na operação | ✅ |

### Fluxos alternativos e observações

- **4a** Transporte próprio: o fluxo segue direto para a finalização
- **5a** Terceiro contratado: o fluxo prossegue em UC10


## UC10 — Contratar o transporte

**Ator principal:** A03 Transportadora, A02 Empresa Compradora  
**Situação:** 🟡  
**Requisitos atendidos:** RF35, RF36, RF37, RF38, RF39  
**Pré-condição:** Solicitação de frete criada, com modalidade terceirizada  
**Pós-condição:** Transportadora designada para a operação

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | A transportadora consulta as solicitações de frete abertas | 🟡 serviço pronto, sem tela |
| 2 | O sistema oculta as solicitações criadas pela própria transportadora | ✅ |
| 3 | Frete de preço fixo: a transportadora aceita o valor anunciado | 🟡 |
| 4 | Frete negociável: a transportadora envia proposta de valor e prazo | 🟡 |
| 5 | O solicitante aceita ou recusa a proposta recebida | 🟡 |
| 6 | Aceita, o sistema vincula a transportadora à operação e notifica as partes | ✅ |
| 7 | Durante a espera, o comprador prossegue com um indicador minimizado | ⛔ |

### Fluxos alternativos e observações

- **5a** Recusada: a transportadora pode enviar nova proposta
- **1a** Nenhuma transportadora responde: comportamento não especificado — **decisão pendente**
- Observação — Não há como se cadastrar como transportadora — **impede o caso de uso por completo**


## UC11 — Finalizar a entrega e apurar comissão

**Ator principal:** A01 Empresa Geradora, A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF10, RF12, RF42, RF43  
**Pré-condição:** Operação agendada ou em trânsito  
**Pós-condição:** Operação concluída e transação registrada

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | Comprador ou gerador confirma a conclusão da entrega | ✅ |
| 2 | O sistema verifica que quem confirma participa da operação | ✅ |
| 3 | O sistema registra a quantidade real coletada | 🟡 grava apenas no primeiro material |
| 4 | O sistema marca a operação como finalizada | ✅ |
| 5 | O sistema apura 1% sobre a compra, 1% sobre a venda e 1% sobre o frete | ⛔ o código ainda aplica 2% + 2% + 1% |
| 6 | O sistema registra a transação com os valores apurados | ✅ |
| 7 | O sistema notifica as partes | ✅ |
| 8 | O sistema aciona a emissão documental | ⛔ ver UC12 |

### Fluxos alternativos e observações

- **2a** Usuário sem vínculo com a operação: a confirmação é recusada
- **1a** Status incompatível: a finalização é recusada
- Observação — A comissão é registrada de forma escritural; não há cobrança, pois nenhum meio de pagamento está integrado


## UC12 — Emitir a documentação da operação

**Ator principal:** Sistema, A08 Sistemas Externos  
**Situação:** ⛔  
**Requisitos atendidos:** RF44, RF45, RF46  
**Pré-condição:** Operação finalizada, com valores apurados  
**Pós-condição:** Documentos emitidos, armazenados e disponíveis às partes

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema reúne os dados da operação, das partes e dos materiais | ⛔ |
| 2 | O sistema valida a completude dos dados fiscais dos participantes | ⛔ campos fiscais não existem no cadastro |
| 3 | O sistema solicita a emissão da nota fiscal ao provedor | ⛔ |
| 4 | O sistema solicita a emissão do documento de acompanhamento do transporte | ⛔ |
| 5 | O sistema armazena os documentos retornados | ⛔ não há armazenamento de arquivos |
| 6 | O sistema disponibiliza os documentos para download | ⛔ |
| 7 | O sistema registra a emissão na trilha de auditoria | ⛔ |

### Fluxos alternativos e observações

- **2a** Dados fiscais incompletos: a emissão é suspensa e as partes são notificadas
- **3a** Provedor indisponível: o sistema reprograma a tentativa
- Observação — Caso de uso integralmente pendente. Depende de levantamento regulatório, pois as regras dos documentos ambientais variam por unidade federativa


## UC13 — Executar a rota de coleta em campo

**Ator principal:** A05 Coordenador, A06 Cooperado  
**Situação:** ⛔  
**Requisitos atendidos:** RF07, RF40, RF41, RF12  
**Pré-condição:** Operações agendadas para a data  
**Pós-condição:** Rota concluída, com evidências e quantidades registradas

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O coordenador cria a rota do dia e a atribui a um cooperado | ⛔ |
| 2 | O coordenador ordena as paradas e o sistema estima distância e duração | ⛔ |
| 3 | O sistema notifica o cooperado | ⛔ |
| 4 | O cooperado inicia a rota | ⛔ |
| 5 | Em cada parada, registra chegada com foto e coordenadas | ⛔ |
| 6 | Registra a quantidade real de cada material coletado | ⛔ |
| 7 | Registra saída com foto e coordenadas | ⛔ |
| 8 | O sistema conclui a rota ao final das paradas | ⛔ |

### Fluxos alternativos e observações

- Observação — Caso de uso integralmente pendente. As entidades de rota e parada estão modeladas no esquema e não possuem nenhuma implementação
- **5a** Sem sinal no local: o registro deveria admitir sincronização posterior — comportamento não especificado


## UC14 — Consultar indicadores consolidados

**Ator principal:** A01 Empresa Geradora, A02 Empresa Compradora  
**Situação:** ⛔  
**Requisitos atendidos:** RF11, RF51, RF52  
**Pré-condição:** Operações finalizadas no período  
**Pós-condição:** Indicadores apresentados e passíveis de exportação

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O participante seleciona a competência desejada | ⛔ a tela atual não filtra por período |
| 2 | O sistema consolida quantidade coletada, número de operações e receita | ⛔ hoje calculado no navegador |
| 3 | O sistema estima o impacto ambiental evitado | ⛔ |
| 4 | O sistema apresenta os indicadores | 🟡 versão simplificada existente |
| 5 | O participante exporta o relatório | ⛔ |

### Fluxos alternativos e observações

- **2a** Sem operações no período: o sistema informa a ausência de dados
- Observação — Depende de RF12, pois a quantidade real coletada é a base de todo o cálculo


## UC15 — Avaliar o participante da operação

**Ator principal:** Todos  
**Situação:** ⛔  
**Requisitos atendidos:** RF53, RF25  
**Pré-condição:** Operação finalizada  
**Pós-condição:** Avaliação registrada e refletida no perfil público

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema convida as partes a avaliar após a conclusão | ⛔ |
| 2 | O participante atribui nota e comentário opcional | ⛔ |
| 3 | O sistema registra a avaliação vinculada à operação | ⛔ |
| 4 | O sistema apresenta as avaliações no perfil público | 🟡 a consulta já retorna as dez últimas, sempre vazias |

### Fluxos alternativos e observações

- Observação — A leitura das avaliações já existe no serviço de perfil; falta o registro


---

## Rastreabilidade

| Caso de uso | Requisitos atendidos | Processo de origem |
|---|---|---|
| UC01 a UC03 | RF01, RF02, RF03, RF13, RF14 | Cadastro e autenticação |
| UC04 | RF04, RF17 a RF21 | Operação de Venda |
| UC05 | RF08, RF09, RF22 a RF25 | Descoberta no mapa |
| UC06, UC07 | RF06, RF26 a RF29, RF31 | Operação de Compra |
| UC08, UC09 | RF19, RF30, RF32 a RF34 | Operação de Compra |
| UC10 | RF35 a RF39 | Sub-fluxo de transporte |
| UC11 | RF10, RF12, RF42, RF43 | Operação de Compra |
| UC12 | RF44 a RF46 | Premissa do produto |
| UC13 | RF07, RF12, RF40, RF41 | Especificação original |
| UC14, UC15 | RF11, RF51 a RF53, RF25 | Especificação original |

## Panorama

| Situação | Casos de uso |
|---|---|
| ✅ Operante | 4 |
| 🟡 Parcial | 7 |
| ⛔ Pendente | 4 |
| **Total** | **15** |

Os quatro casos operantes concentram-se na negociação e na apuração financeira, construídos na branch `Dev` e ainda não promovidos para produção. Os quatro pendentes — documentação, rota em campo, indicadores e avaliação — respondem por boa parte da proposta de valor do produto.

## Documentos relacionados

- `10-Requisitos-Funcionais.md`
- `11-Requisitos-Nao-Funcionais.md`
- `8-Diagramas-de-Processos.md`
- `Operação de Venda de Residuos.drawio` e `Processo de compras Rota-Verde.drawio`
