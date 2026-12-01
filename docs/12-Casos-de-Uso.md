# 12 Casos de Uso

Detalhamento dos fluxos do Rota Verde na versão entregue. Complementa `10-Requisitos-Funcionais.md`. Cada caso e cada passo foram conferidos no código em 30/11/2026; o desenvolvimento e os testes foram feitos na branch `Dev` (ambiente de desenvolvimento), e a `main` recebeu o mesmo código. As versões anteriores estão no histórico do repositório.

| Símbolo | Significado |
|---|---|
| ✅ | Fluxo operante |

> **Aviso para leitura automatizada:** os casos e os passos descrevem o comportamento do código conferido em 30/11/2026.

## Visão geral

| ID | Caso de uso | Ator principal | Situação |
|---|---|---|---|
| UC01 | Cadastrar-se na plataforma | A01, A02, A03 | ✅ |
| UC02 | Autenticar-se | Todos | ✅ |
| UC03 | Publicar oferta de resíduo | A01 | ✅ |
| UC04 | Descobrir ofertas disponíveis | A02, A03 | ✅ |
| UC05 | Comprar oferta a preço fixo | A02 | ✅ |
| UC06 | Negociar preço da oferta | A02, A01 | ✅ |
| UC07 | Agendar a coleta | A02 | ✅ |
| UC08 | Definir a logística da operação | A02 | ✅ |
| UC09 | Contratar o transporte | A03, A02 | ✅ |
| UC10 | Finalizar a entrega e apurar comissão | A02, A01 | ✅ |
| UC11 | Emitir a documentação da operação | Sistema | ✅ |
| UC12 | Seguir a rota do dia | A03, A02, A01, A05 | ✅ |
| UC13 | Consultar o histórico e exportar o relatório | A01, A02 | ✅ |
| UC14 | Administrar a plataforma | A06 | ✅ |

---


## UC01 — Cadastrar-se na plataforma

**Ator principal:** A01 Empresa Geradora, A02 Empresa Compradora, A03 Transportadora  
**Situação:** ✅  
**Requisitos atendidos:** RF01, RF04  
**Pré-condição:** Nenhuma — é o ponto de entrada  
**Pós-condição:** Conta criada, com perfil correspondente ao tipo escolhido, e usuário autenticado

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O usuário acessa a tela de cadastro | ✅ |
| 2 | No aplicativo, o usuário escolhe o tipo de participante; pela web, o cadastro é de pessoa física ou de empresa geradora | ✅ |
| 3 | O usuário informa nome, e-mail, senha e documento | ✅ |
| 4 | O sistema consulta o CEP e preenche o endereço | ✅ |
| 5 | O sistema converte o endereço em coordenadas geográficas, a partir do CEP, e as grava no cadastro | ✅ |
| 6 | O sistema valida a força da senha (ao menos 8 caracteres, uma maiúscula, um número e um caractere especial) e a unicidade de e-mail e documento | ✅ |
| 7 | O sistema cria a conta com os papéis do tipo escolhido | ✅ |
| 8 | O sistema autentica o usuário e o encaminha ao ambiente | ✅ |

### Fluxos alternativos e observações

- **2a** No aplicativo, tipo escolhido é transportadora ou compradora: o sistema cria os papéis correspondentes
- **5a** CEP sem posição encontrada: a conta é criada sem coordenadas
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
| 5 | O sistema registra o acesso na trilha de auditoria | ✅ |

### Fluxos alternativos e observações

- **3a** Credencial inválida: o sistema informa falha genérica, sem revelar se o e-mail existe
- **2a** Conta inativa: o acesso é negado
- Observação — O token vale por 7 dias; a conta suspensa pelo administrador perde o acesso na requisição seguinte (UC14)


## UC03 — Publicar oferta de resíduo

**Ator principal:** A01 Empresa Geradora  
**Situação:** ✅  
**Requisitos atendidos:** RF07, RF09, RF10, RF11, RF12, RF13  
**Pré-condição:** Usuário autenticado com perfil de gerador  
**Pós-condição:** Oferta publicada e visível aos demais participantes

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O gerador acessa a tela de publicação | ✅ |
| 2 | O gerador anexa ao menos uma foto do resíduo | ✅ |
| 3 | O gerador informa tipo de material, quantidade aproximada e endereço | ✅ |
| 4 | O gerador escolhe o modelo de preço entre fixo, fixo com propostas e somente propostas | ✅ |
| 5 | O sistema bloqueia o campo de preço quando a escolha for somente propostas | ✅ |
| 6 | O gerador publica as janelas de data e hora disponíveis | ✅ |
| 7 | O gerador define, em cada janela, quem faz o transporte: transportadora (terceiro), o comprador ou ele mesmo | ✅ ver a seção 3.1 de `10-Requisitos-Funcionais.md` |
| 7.1 | O sistema calcula o frete sugerido e o gerador confirma o valor | ✅ |
| 8 | O gerador declara as formas de pagamento que aceita, e o sistema as grava na oferta | ✅ |
| 9 | O sistema publica a oferta e a exibe em Minhas solicitações de coletas | ✅ |

### Fluxos alternativos e observações

- **4a** Modelo somente propostas: a oferta nasce sem preço e só aceita negociação
- **2a** Nenhuma foto anexada: o sistema recusa a publicação
- **3a** Campo obrigatório ausente: o sistema recusa a publicação


## UC04 — Descobrir ofertas disponíveis

**Ator principal:** A02 Empresa Compradora, A03 Transportadora  
**Situação:** ✅  
**Requisitos atendidos:** RF14, RF15, RF16, RF17, RF18, RF19  
**Pré-condição:** Usuário autenticado  
**Pós-condição:** Participante identifica uma oferta de interesse

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O participante acessa o mapa de ofertas | ✅ |
| 2 | O sistema exibe um marcador por empresa, posicionado pelo CEP do endereço | ✅ na web; o aplicativo agrupa as ofertas próximas |
| 3 | O participante clica no marcador, que abre o painel da empresa | ✅ |
| 4 | O sistema exibe o catálogo de materiais e as condições da empresa | ✅ |
| 5 | O participante aplica filtros por categoria de material, região e volume | ✅ |
| 6 | O participante consulta o perfil público da empresa | ✅ |

### Fluxos alternativos e observações

- **2a** Empresa sem coordenadas: o marcador não é exibido


## UC05 — Comprar oferta a preço fixo

**Ator principal:** A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF20, RF24  
**Pré-condição:** Oferta publicada com modelo de preço fixo ou fixo com propostas  
**Pós-condição:** Oferta reservada ao comprador

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O comprador abre a oferta e aceita o preço anunciado | ✅ |
| 2 | O sistema verifica que o comprador não é o próprio gerador | ✅ |
| 3 | O sistema verifica que a oferta admite compra direta | ✅ |
| 4 | O sistema registra o comprador e o preço final | ✅ |
| 5 | O sistema notifica o gerador | ✅ |

### Fluxos alternativos e observações

- **2a** Comprador é o gerador: a operação é recusada
- **3a** Oferta já fechada com outro comprador: a compra é recusada


## UC06 — Negociar preço da oferta

**Ator principal:** A02 Empresa Compradora, A01 Empresa Geradora  
**Situação:** ✅  
**Requisitos atendidos:** RF21, RF22, RF23  
**Pré-condição:** Oferta publicada com modelo negociável  
**Pós-condição:** Proposta aceita, com preço final definido, ou negociação encerrada

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O comprador envia proposta de valor, com justificativa opcional | ✅ |
| 2 | O sistema registra a proposta com prazo de resposta de 48 horas | ✅ |
| 3 | O sistema notifica o gerador | ✅ |
| 4 | O gerador aceita, recusa ou contrapropõe outro valor | ✅ |
| 5 | Aceita: o sistema grava o preço final e recusa automaticamente as demais propostas pendentes | ✅ |
| 6 | O sistema notifica o comprador do resultado | ✅ |

### Fluxos alternativos e observações

- **4a** Recusada: o comprador decide se envia nova proposta
- **4b** Contraproposta: o sistema registra a rodada seguinte, vinculada à anterior, e notifica o comprador, que aceita, recusa ou envia nova proposta
- **4c** Nova proposta: o sistema registra a rodada seguinte, vinculada à anterior
- **2a** Prazo esgotado sem resposta: a proposta é marcada como expirada
- Observação — A negociação vai até cinco rodadas; na última, só cabe aceitar ou recusar. As rodadas aparecem em ordem para as duas partes


## UC07 — Agendar a coleta

**Ator principal:** A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF25, RF11  
**Pré-condição:** Preço definido, por aceite direto ou negociação  
**Pós-condição:** Janela reservada e operação agendada

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema apresenta as janelas publicadas pelo gerador | ✅ |
| 2 | O sistema exibe, em cada janela, quem faz o transporte | ✅ |
| 3 | O comprador escolhe uma janela | ✅ |
| 4 | O sistema reserva a janela e a vincula ao comprador | ✅ |
| 5 | O sistema atualiza a operação para agendada | ✅ |
| 6 | O sistema notifica ambas as partes | ✅ |

### Fluxos alternativos e observações

- **1a** Nenhuma janela publicada: o agendamento fica indisponível
- **3a** Janela já reservada por outro participante: o sistema recusa e solicita nova escolha


## UC08 — Definir a logística da operação

**Ator principal:** A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF26, RF27, RF28  
**Pré-condição:** Operação agendada  
**Pós-condição:** Modalidade de entrega definida

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema lê quem faz o transporte na janela escolhida | ✅ |
| 2 | Transportadora (terceiro) ou vendedor: o sistema define a modalidade e dispensa a escolha | ✅ |
| 3 | Comprador: o sistema pergunta "Você tem transporte próprio?" | ✅ |
| 4 | Sim: retirada, e o frete calculado não entra no total. Não: transporte por terceiro, e o frete entra no total | ✅ |
| 5 | Transporte por terceiro: depois do pagamento, o sistema cria a solicitação de frete com o preço calculado na oferta | ✅ |
| 6 | O sistema registra a modalidade na operação | ✅ |

### Fluxos alternativos e observações

- **2a** Vendedor transporta: o frete entra no total e vai para o vendedor, sem comissão de transporte e sem solicitação para terceiro
- **4a** Transporte próprio do comprador: o fluxo segue direto para a finalização
- **5a** Terceiro contratado: o fluxo prossegue em UC09
- Observação — Ofertas publicadas antes de 30/11/2026, com outras combinações de modalidade por janela, seguem com a escolha entre as modalidades da janela


## UC09 — Contratar o transporte

**Ator principal:** A03 Transportadora, A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF29, RF30, RF31  
**Pré-condição:** Solicitação de frete criada, com modalidade terceirizada  
**Pós-condição:** Transportadora designada para a operação

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | A transportadora consulta as solicitações de frete abertas | ✅ tela Transportes, na web e no aplicativo |
| 2 | O sistema oculta as solicitações criadas pela própria transportadora | ✅ |
| 3 | A transportadora aceita o frete pelo preço calculado na oferta | ✅ |
| 4 | Aceito, o sistema vincula a transportadora à operação e notifica as partes | ✅ |
| 5 | Durante a espera, o comprador prossegue com um indicador minimizado | ✅ |

### Fluxos alternativos e observações

- Observação — O cadastro como transportadora é feito pelo aplicativo. A transportadora acompanha os fretes abertos na tela Transportes


## UC10 — Finalizar a entrega e apurar comissão

**Ator principal:** A02 Empresa Compradora, A01 Empresa Geradora  
**Situação:** ✅  
**Requisitos atendidos:** RF33, RF34, RF35, RF36  
**Pré-condição:** Operação agendada ou em trânsito, com o pagamento confirmado  
**Pós-condição:** Operação concluída e transação registrada

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O comprador confirma o recebimento, com ao menos uma foto do material | ✅ |
| 2 | O sistema verifica que quem confirma é o comprador da operação | ✅ |
| 3 | No aplicativo, o comprador informa a quantidade real recebida, em quilogramas, e o sistema a registra | ✅ |
| 4 | O sistema marca a operação como finalizada | ✅ |
| 5 | O sistema libera ao vendedor o valor guardado desde o pagamento | ✅ |
| 6 | O sistema mantém a transação registrada com a comissão apurada no pagamento: 1% sobre a compra, 1% sobre a venda e 1% sobre o frete, este só quando o transporte é de terceiro | ✅ |
| 7 | O sistema notifica o vendedor e registra a conclusão na conversa da operação | ✅ |

### Fluxos alternativos e observações

- **2a** Quem confirma não é o comprador: a confirmação é recusada
- **1a** Status incompatível ou pagamento não confirmado: a finalização é recusada
- **1b** Nenhuma foto anexada: a confirmação é recusada
- Observação — A emissão documental acontece ao fim do pagamento (UC11)


## UC11 — Emitir a documentação da operação

**Ator principal:** Sistema, A07 Sistemas Externos  
**Situação:** ✅  
**Requisitos atendidos:** RF37, RF38, RF39  
**Pré-condição:** Pagamento da operação confirmado, com valores apurados  
**Pós-condição:** Documentos emitidos, armazenados e disponíveis às partes

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O sistema reúne os dados da operação, das partes e dos materiais | ✅ |
| 2 | O sistema valida a completude dos dados fiscais dos participantes | ✅ os dados que faltam são apontados como pendência da emissão |
| 3 | O sistema gera a nota fiscal pelo provedor de documentos do sistema: NF-e no leiaute oficial, com a chave de 44 dígitos | ✅ |
| 4 | O sistema gera, pelo mesmo provedor, o documento de acompanhamento do transporte: MTR no formato do sistema de Minas Gerais | ✅ |
| 5 | O sistema armazena os documentos retornados | ✅ o XML fica guardado; o DANFE em PDF é gerado do XML a cada pedido |
| 6 | O sistema disponibiliza os documentos para download | ✅ XML e PDF, na web e no aplicativo |
| 7 | O sistema registra a emissão na trilha de auditoria | ✅ eventos de cada documento |

### Fluxos alternativos e observações

- **2a** Dados fiscais incompletos: os dados que faltam ficam registrados como pendência do documento, e as partes são notificadas do resultado da emissão
- **3a** Falha na emissão: o documento fica registrado como não emitido, as partes são notificadas e podem pedir nova emissão pelo card da compra
- Observação — O provedor de documentos é escolhido pela configuração; o adotado é o provedor simulado descrito no TCC (seção 5.3.3), e a troca de provedor não muda as regras de negócio


## UC12 — Seguir a rota do dia

**Ator principal:** Quem faz o transporte: A03 Transportadora, A02 Empresa Compradora que retira o material, A01 Empresa Geradora que o entrega, A05 Cooperado  
**Situação:** ✅  
**Requisitos atendidos:** RF32, RF33, RF34  
**Pré-condição:** Operações agendadas para a data, com a pessoa definida como responsável pelo transporte  
**Pós-condição:** Paradas do dia percorridas e recebimento confirmado pelo comprador

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | Quem faz o transporte abre A Minha Rota, que mostra o dia de hoje e permite escolher outro dia | ✅ na web e no aplicativo |
| 2 | O sistema reúne as coletas agendadas do dia em que a pessoa faz o transporte: a transportadora, nos fretes que aceitou; o comprador, nas que retira com transporte próprio; o vendedor, nas que entrega | ✅ |
| 3 | O sistema ordena as paradas pela hora da janela combinada e, no mesmo horário, pela mais próxima da anterior, com a entrega sempre depois da retirada da mesma coleta | ✅ |
| 4 | O sistema exibe as paradas em sequência, com horário, endereço, materiais, distância em linha reta até a parada anterior e o contato da outra empresa da coleta | ✅ |
| 5 | No aplicativo, a transportadora confirma a retirada da carga e inicia a viagem, e a operação passa a em trânsito | ✅ |
| 6 | Na entrega, o comprador confirma o recebimento com foto e, no aplicativo, informa a quantidade real recebida | ✅ ver UC10 |

### Fluxos alternativos e observações

- **2a** Nenhuma coleta no dia: o sistema informa que não há paradas e permite escolher outro dia
- Observação — O telefone e o e-mail do contato abrem a ligação e o e-mail; na web, a parada também leva à conversa da operação


## UC13 — Consultar o histórico e exportar o relatório

**Ator principal:** A01 Empresa Geradora, A02 Empresa Compradora  
**Situação:** ✅  
**Requisitos atendidos:** RF44, RF45  
**Pré-condição:** Operações registradas para o participante  
**Pós-condição:** Histórico apresentado e relatório exportado

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O participante consulta o histórico de operações | ✅ na web e no aplicativo |
| 2 | No aplicativo, o participante escolhe o mês ou todo o período | ✅ |
| 3 | O sistema soma os quilos e o número de coletas do período escolhido | ✅ |
| 4 | O sistema apresenta o histórico e o volume do período | ✅ |
| 5 | O participante exporta o relatório | ✅ PDF e CSV, no aplicativo |

### Fluxos alternativos e observações

- **3a** Sem operações no período: o sistema informa a ausência de dados
- Observação — O volume usa a quantidade real registrada no recebimento (RF34) e, quando ela não foi informada, a quantidade aproximada da oferta


## UC14 — Administrar a plataforma

**Ator principal:** A06 Administrador do Sistema  
**Situação:** ✅  
**Requisitos atendidos:** RF06, RF48, RF49, RF50, RF51, RF52, RF53  
**Pré-condição:** Usuário autenticado com o papel de administrador  
**Pós-condição:** Operação acompanhada e ações de administração registradas na trilha de auditoria

### Fluxo principal

| # | Passo | Situação |
|---|---|---|
| 1 | O administrador entra no sistema, e o painel de administração abre na Torre | ✅ na web e no aplicativo |
| 2 | A Torre mostra a operação em tempo real, atualizada a cada 10 segundos | ✅ |
| 3 | Em Pedidos e Anúncios, o administrador consulta cada operação, com o andamento de cada etapa e os documentos emitidos, e exporta a lista em CSV | ✅ |
| 4 | Em Contas, o administrador consulta as contas, suspende ou reativa o acesso, ajusta os papéis de operação e concede ou retira o papel de administrador, com motivo obrigatório | ✅ |
| 5 | O sistema registra cada ação sobre uma conta na trilha de auditoria, com o antes, o depois, o motivo e quem a fez | ✅ |
| 6 | Em Dinheiro, o administrador consulta os valores movimentados e as comissões por período: 24 horas, 7 dias, 30 dias ou 12 meses | ✅ |
| 7 | Em Logs e Auditoria, o administrador consulta as chamadas à API, os erros do navegador e a trilha de auditoria, e os exporta em CSV | ✅ |
| 8 | Em Saúde e Ajustes, o administrador confere a saúde do serviço e do banco de dados e a configuração do ambiente | ✅ |

### Fluxos alternativos e observações

- **4a** Conta suspensa: o acesso dela termina na requisição seguinte, mesmo com o token dentro do prazo
- **4b** Conceder ou retirar o papel de administrador sem motivo: o sistema recusa
- **4c** O administrador tenta suspender a própria conta ou retirar o próprio papel de administrador: o sistema recusa
- **4d** A ação deixaria o sistema sem nenhum administrador ativo: o sistema recusa
- Observação — Quem não tem o papel de administrador não acessa o painel: o servidor confere o papel a cada requisição (RF05)


---

## Rastreabilidade

| Caso de uso | Requisitos atendidos | Processo de origem |
|---|---|---|
| UC01, UC02 | RF01 a RF04 | Cadastro e autenticação |
| UC03 | RF07, RF09 a RF13 | Operação de Venda |
| UC04 | RF14 a RF19 | Descoberta no mapa |
| UC05, UC06 | RF20 a RF24 | Operação de Compra |
| UC07, UC08 | RF11, RF25 a RF28 | Operação de Compra |
| UC09 | RF29 a RF31 | Sub-fluxo de transporte |
| UC10 | RF33 a RF36 | Operação de Compra |
| UC11 | RF37 a RF39 | Premissa do produto |
| UC12 | RF32 a RF34 | Especificação original |
| UC13 | RF44, RF45 | Especificação original |
| UC14 | RF06, RF48 a RF53 | Painel de administração |

## Panorama

| Situação | Casos de uso |
|---|---|
| ✅ Operante | 14 |
| **Total** | **14** |

Contagem de 30/11/2026: 14 casos de uso, todos operantes.

## Documentos relacionados

- `10-Requisitos-Funcionais.md`
- `11-Requisitos-Nao-Funcionais.md`
- `8-Diagramas-de-Processos.md`
- `Operação de Venda de Residuos.drawio` e `Processo de compras Rota-Verde.drawio`
