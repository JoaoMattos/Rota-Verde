# 10 Requisitos Funcionais

Especificação consolidada do Rota Verde, cobrindo **o que já está implementado** e **o que ainda será construído**.

## Como ler este documento

A coluna **Situação** indica o estado na branch `Dev`, que é a mais avançada do repositório:

| Símbolo | Significado |
|---|---|
| ✅ | Implementado e em uso |
| 🟡 | Parcial — existe em alguma camada, mas não ponta a ponta |
| ⛔ | Especificado, sem implementação |

A coluna **Origem** aponta de onde o requisito veio:

| Sigla | Origem |
|---|---|
| `REQ` | `docs/2-Requisitos.md`, especificação original do projeto |
| `VEN` | Diagrama `Operação de Venda de Residuos.drawio` |
| `CMP` | Diagrama `Processo de compras Rota-Verde.drawio` |
| `PRD` | Premissa do produto — marketplace de três lados com automação documental |
| `AUD` | Auditoria de código e segurança |

Requisitos de RF01 a RF13 preservam a numeração original para manter rastreabilidade com a documentação anterior. De RF14 em diante são acréscimos desta consolidação.

> **Aviso para leitura automatizada:** a coluna Situação descreve o estado **atual** do código. Requisitos marcados 🟡 ou ⛔ não estão prontos — não os trate como funcionalidades existentes.

---

## 1 Atores

| ID | Ator | Descrição |
|---|---|---|
| **A01** | Empresa Geradora | Produz o resíduo e o disponibiliza para venda |
| **A02** | Empresa Compradora | Adquire o resíduo, qualquer que seja a destinação pretendida |
| **A03** | Transportadora | Executa o frete entre origem e destino |
| **A04** | Cooperativa | Organização de reciclagem; participa como compradora ou transportadora |
| **A05** | Coordenador de Cooperativa | Planeja rotas e distribui tarefas entre cooperados |
| **A06** | Cooperado | Executa a coleta em campo |
| **A07** | Administrador do Sistema | Gerencia usuários, permissões e infraestrutura |
| **A08** | Sistemas Externos | ViaCEP, serviço de mapas, SEFAZ, sistema ambiental estadual, e-mail, armazenamento de arquivos |

---

## 2 Requisitos Funcionais por módulo


### 2.1 Identidade e acesso

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF01** | Permitir o cadastro de usuário pessoa física ou pessoa jurídica | A01, A02 | ✅ | `REQ` |
| **RF02** | Autenticar o usuário por e-mail e senha, emitindo token de acesso | Todos | ✅ | `REQ` |
| **RF03** | Permitir que o usuário edite as próprias informações de perfil | Todos | ✅ | `REQ` |
| **RF13** | Permitir a recuperação de senha por código enviado ao e-mail | Todos | 🟡 | `REQ` |
| **RF14** | Permitir o cadastro com perfil de transportadora e de compradora | A02, A03 | ⛔ | `PRD` |
| **RF15** | Restringir cada operação ao perfil autorizado a executá-la | Todos | ⛔ | `AUD` |
| **RF16** | Permitir a revogação de sessão ativa e o encerramento remoto de acesso | A07 | ⛔ | `AUD` |


### 2.2 Publicação da oferta

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF04** | Permitir que o gerador publique uma oferta de resíduo | A01 | ✅ | `REQ` |
| **RF05** | Permitir que o gerador consulte as próprias ofertas publicadas | A01 | ✅ | `REQ` |
| **RF17** | Exigir e armazenar ao menos uma foto do resíduo na publicação | A01 | ⛔ | `VEN` |
| **RF18** | Permitir escolher entre preço fixo, fixo com propostas, ou somente propostas | A01 | ⛔ | `VEN` |
| **RF19** | Permitir publicar janelas de data e hora disponíveis para a coleta | A01 | 🟡 | `VEN` |
| **RF20** | Permitir definir, por janela, se há retirada, entrega ou transporte terceirizado | A01 | ⛔ | `VEN` |
| **RF21** | Permitir declarar as formas de pagamento aceitas pelo vendedor | A01 | ⛔ | `VEN` |


### 2.3 Descoberta da oferta

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF08** | Permitir a consulta da lista de coletas disponíveis | A02, A03, A06 | ✅ | `REQ` |
| **RF09** | Permitir a consulta dos detalhes de uma coleta | A02, A03, A06 | ✅ | `REQ` |
| **RF22** | Exibir as ofertas em mapa geolocalizado | A02, A03 | 🟡 | `PRD` |
| **RF23** | Representar cada empresa por um marcador expansível com seu catálogo | A02 | ⛔ | `PRD` |
| **RF24** | Permitir filtrar ofertas por categoria de material, região e volume | A02, A03 | 🟡 | `PRD` |
| **RF25** | Permitir consultar o perfil público de outro participante | Todos | 🟡 | `REQ` |


### 2.4 Negociação e compra

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF26** | Permitir a compra direta quando a oferta tiver preço fixo | A02 | ✅ | `CMP` |
| **RF27** | Permitir o envio de proposta de preço em oferta negociável | A02 | ✅ | `CMP` |
| **RF28** | Permitir ao gerador aceitar ou recusar uma proposta recebida | A01 | ✅ | `CMP` |
| **RF29** | Permitir contraproposta, registrando as rodadas da negociação | A01, A02 | ✅ | `CMP` |
| **RF06** | Registrar a confirmação da operação entre as partes | A01 | ✅ | `REQ` |
| **RF30** | Permitir ao comprador reservar uma das janelas publicadas | A02 | ✅ | `CMP` |
| **RF31** | Expirar automaticamente a reserva não concluída no prazo | Sistema | ✅ | `CMP` |


### 2.5 Logística e execução

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF32** | Permitir a escolha do tipo de entrega da operação | A02 | ✅ | `CMP` |
| **RF33** | Dispensar a escolha quando a janela já definir a modalidade | Sistema | ⛔ | `CMP` |
| **RF34** | Criar automaticamente a solicitação de frete quando terceirizada | Sistema | ✅ | `CMP` |
| **RF35** | Permitir à transportadora consultar as solicitações de frete abertas | A03 | 🟡 | `CMP` |
| **RF36** | Permitir à transportadora aceitar frete de preço fixo | A03 | 🟡 | `CMP` |
| **RF37** | Permitir à transportadora enviar proposta de valor de frete | A03 | 🟡 | `CMP` |
| **RF38** | Permitir ao solicitante aceitar ou recusar a proposta de frete | A02 | 🟡 | `CMP` |
| **RF39** | Permitir que o fluxo prossiga enquanto se aguarda o aceite do frete | A02 | ⛔ | `CMP` |
| **RF07** | Permitir atribuir coletas agendadas a uma rota de coleta | A05 | ⛔ | `REQ` |
| **RF40** | Disponibilizar ao cooperado a rota do dia com as paradas ordenadas | A06 | ⛔ | `REQ` |
| **RF41** | Registrar check-in e check-out com foto, horário e coordenadas | A06 | ⛔ | `REQ` |
| **RF10** | Permitir marcar a coleta como realizada | A02, A06 | ✅ | `REQ` |
| **RF12** | Registrar a quantidade real coletada, em quilogramas | A06 | 🟡 | `REQ` |


### 2.6 Financeiro e documentação

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF42** | Calcular a comissão da plataforma sobre compra, venda e frete | Sistema | ✅ | `CMP` |
| **RF43** | Permitir a consulta da transação aos participantes da operação | A01, A02, A03 | ✅ | `CMP` |
| **RF44** | Emitir automaticamente a nota fiscal da operação | Sistema | ⛔ | `PRD` |
| **RF45** | Emitir os documentos de acompanhamento do transporte de resíduos | Sistema | ⛔ | `PRD` |
| **RF46** | Armazenar e disponibilizar os documentos emitidos para download | Todos | ⛔ | `PRD` |


### 2.7 Comunicação

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF47** | Permitir a troca de mensagens entre os participantes de uma operação | Todos | ✅ | `REQ` |
| **RF48** | Encaminhar o usuário diretamente à conversa da operação concluída | A01, A02 | ⛔ | `CMP` |
| **RF49** | Notificar o usuário sobre eventos relevantes da operação | Todos | ✅ | `CMP` |
| **RF50** | Entregar notificações sem exigir recarregamento da página | Todos | ⛔ | `CMP` |


### 2.8 Indicadores e reputação

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF11** | Permitir a consulta do histórico de operações | A01, A02 | 🟡 | `REQ` |
| **RF51** | Consolidar indicadores ambientais e financeiros por competência | A01, A02 | ⛔ | `REQ` |
| **RF52** | Permitir a exportação do relatório consolidado | A01, A02 | ⛔ | `REQ` |
| **RF53** | Permitir a avaliação mútua entre participantes após a operação | Todos | ⛔ | `REQ` |


### 2.9 Conformidade e auditoria

| ID | Requisito | Ator | Situação | Origem |
|---|---|---|---|---|
| **RF54** | Registrar o consentimento do usuário quanto ao tratamento de dados | Todos | ⛔ | `AUD` |
| **RF55** | Registrar em trilha auditável as operações realizadas no sistema | Sistema | ⛔ | `AUD` |
| **RF56** | Permitir a exclusão lógica de cadastro preservando o histórico contábil | A07 | 🟡 | `AUD` |


---

## 3 Panorama de implementação

| Situação | Quantidade | Percentual |
|---|---|---|
| ✅ Implementado | 21 | 38% |
| 🟡 Parcial | 12 | 21% |
| ⛔ Não implementado | 23 | 41% |
| **Total** | **56** | **100%** |

Os 21 requisitos implementados incluem os módulos de negociação, compra e cálculo de comissão, que existem **somente na branch `Dev`** e ainda não foram promovidos para produção.

## 4 Requisitos críticos ainda não atendidos

| RF | Requisito | Por que é crítico |
|---|---|---|
| RF44, RF45 | Emissão automática de documentos | É a proposta de valor central do produto |
| RF14, RF15 | Perfil de transportadora e autorização por papel | Sem eles, o terceiro lado do marketplace não opera |
| RF17 | Foto obrigatória do resíduo | Sem upload de arquivo, a publicação fica incompleta |
| RF19, RF20 | Janelas de disponibilidade com modalidade | Bloqueiam o agendamento previsto no processo de compra |
| RF07, RF40, RF41 | Rotas e registro em campo | Sem eles não há rastreabilidade física nem base para os indicadores |
| RF54, RF55 | Consentimento e auditoria | Exigência legal, hoje sem nenhuma implementação |

## 5 Documentos relacionados

- `2-Requisitos.md` — especificação original, mantida por rastreabilidade
- `11-Requisitos-Nao-Funcionais.md`
- `12-Casos-de-Uso.md`
- `8-Diagramas-de-Processos.md`
- `Operação de Venda de Residuos.drawio` e `Processo de compras Rota-Verde.drawio`
