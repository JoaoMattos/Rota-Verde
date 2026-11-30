# 10 Requisitos Funcionais

Especificação consolidada do Rota Verde, cobrindo **o que já está implementado** e **o que ainda será construído**.

## Como ler este documento

A coluna **Situação** indica o estado do código conferido requisito a requisito em 30/11/2026, e a coluna **Observação** diz o que falta ou como o requisito foi atendido. O desenvolvimento e os testes foram feitos na branch `Dev` (ambiente de desenvolvimento); a `main` recebeu o mesmo código, com as datas originais dos commits. A versão anterior desta tabela, de 04/09/2026, está no histórico do repositório.

| Símbolo | Significado |
|---|---|
| ✅ | Implementado e em uso |
| 🧪 | Simulado — funciona de ponta a ponta, mas sem valor legal |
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

> **Aviso para leitura automatizada:** a coluna Situação descreve o estado **atual** do código. Requisitos marcados 🟡 ou ⛔ não estão prontos, e os marcados 🧪 não têm valor legal — não os trate como funcionalidades existentes.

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

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF01** | Permitir o cadastro de usuário pessoa física ou pessoa jurídica | A01, A02 | ✅ | `REQ` | Web e aplicativo |
| **RF02** | Autenticar o usuário por e-mail e senha, emitindo token de acesso | Todos | ✅ | `REQ` | Token com validade de 7 dias |
| **RF03** | Permitir que o usuário edite as próprias informações de perfil | Todos | ✅ | `REQ` | A web deixa editar o e-mail, mas a API não grava essa mudança |
| **RF13** | Permitir a recuperação de senha por código enviado ao e-mail | Todos | 🟡 | `REQ` | O código de seis dígitos é gerado e conferido, mas não é enviado por e-mail |
| **RF14** | Permitir o cadastro com perfil de transportadora e de compradora | A02, A03 | ✅ | `PRD` | No aplicativo; pela web, o cadastro nasce como empresa geradora |
| **RF15** | Restringir cada operação ao perfil autorizado a executá-la | Todos | 🟡 | `AUD` | Os módulos de transporte e de administração conferem o papel; publicar e comprar exigem só o login |
| **RF16** | Permitir a revogação de sessão ativa e o encerramento remoto de acesso | A07 | 🟡 | `AUD` | O administrador suspende a conta; não há revogação de uma sessão específica |


### 2.2 Publicação da oferta

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF04** | Permitir que o gerador publique uma oferta de resíduo | A01 | ✅ | `REQ` |  |
| **RF05** | Permitir que o gerador consulte as próprias ofertas publicadas | A01 | ✅ | `REQ` | No aplicativo; a web lista as 20 ofertas mais recentes |
| **RF17** | Exigir e armazenar ao menos uma foto do resíduo na publicação | A01 | ⛔ | `VEN` | Não há envio de foto na publicação |
| **RF18** | Permitir escolher entre preço fixo, fixo com propostas, ou somente propostas | A01 | ✅ | `VEN` | Fixo, fixo com proposta e somente proposta |
| **RF19** | Permitir publicar janelas de data e hora disponíveis para a coleta | A01 | ✅ | `VEN` |  |
| **RF20** | Permitir definir, por janela, se há retirada, entrega ou transporte terceirizado | A01 | ✅ | `VEN` | Em cada janela, quem faz o transporte: transportadora (terceiro), o comprador ou o vendedor |
| **RF21** | Permitir declarar as formas de pagamento aceitas pelo vendedor | A01 | 🟡 | `VEN` | A declaração é gravada, mas o pagamento simulado oferece sempre Pix e cartões |


### 2.3 Descoberta da oferta

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF08** | Permitir a consulta da lista de coletas disponíveis | A02, A03, A06 | ✅ | `REQ` | A web lê as 20 coletas mais recentes |
| **RF09** | Permitir a consulta dos detalhes de uma coleta | A02, A03, A06 | ✅ | `REQ` |  |
| **RF22** | Exibir as ofertas em mapa geolocalizado | A02, A03 | ✅ | `PRD` | OpenStreetMap, com a posição obtida pelo CEP |
| **RF23** | Representar cada empresa por um marcador expansível com seu catálogo | A02 | ✅ | `PRD` | Na web, um marcador por empresa; o aplicativo agrupa as ofertas próximas (cerca de 100 m) |
| **RF24** | Permitir filtrar ofertas por categoria de material, região e volume | A02, A03 | 🟡 | `PRD` | Os filtros rodam no navegador, e o de região usa o último trecho do endereço, que pode ser o número do imóvel |
| **RF25** | Permitir consultar o perfil público de outro participante | Todos | ✅ | `REQ` | As avaliações aparecem vazias, porque RF53 não foi implementado |


### 2.4 Negociação e compra

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF26** | Permitir a compra direta quando a oferta tiver preço fixo | A02 | ✅ | `CMP` | Termina no pagamento simulado |
| **RF27** | Permitir o envio de proposta de preço em oferta negociável | A02 | ✅ | `CMP` |  |
| **RF28** | Permitir ao gerador aceitar ou recusar uma proposta recebida | A01 | ✅ | `CMP` |  |
| **RF29** | Permitir contraproposta, registrando as rodadas da negociação | A01, A02 | ✅ | `CMP` | O vendedor contrapropõe; o comprador aceita, recusa ou faz nova proposta, até cinco rodadas, registradas em ordem |
| **RF06** | Registrar a confirmação da operação entre as partes | A01 | ✅ | `REQ` |  |
| **RF30** | Permitir ao comprador reservar uma das janelas publicadas | A02 | ✅ | `CMP` |  |
| **RF31** | Expirar automaticamente a reserva não concluída no prazo | Sistema | 🟡 | `CMP` | Não há agendador: a reserva vencida só expira quando alguém abre a oferta |


### 2.5 Logística e execução

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF32** | Permitir a escolha do tipo de entrega da operação | A02 | ✅ | `CMP` | Quando o transporte é do comprador, o fechamento da compra pergunta se ele tem transporte próprio |
| **RF33** | Dispensar a escolha quando a janela já definir a modalidade | Sistema | ✅ | `CMP` | Quando o transporte é da transportadora ou do vendedor, não há escolha |
| **RF34** | Criar automaticamente a solicitação de frete quando terceirizada | Sistema | ✅ | `CMP` | Com o preço do frete calculado na publicação da oferta |
| **RF35** | Permitir à transportadora consultar as solicitações de frete abertas | A03 | ✅ | `CMP` | Exige o papel de transportadora |
| **RF36** | Permitir à transportadora aceitar frete de preço fixo | A03 | ✅ | `CMP` | É a forma de contratar o frete: o preço vem calculado da oferta |
| **RF37** | Permitir à transportadora enviar proposta de valor de frete | A03 | ⛔ | `CMP` | Fora da regra de negócio: o frete a terceiro tem preço calculado na oferta, e a transportadora o aceita (RF36). A API só aceita proposta de valor em frete negociável, que o fluxo não cria |
| **RF38** | Permitir ao solicitante aceitar ou recusar a proposta de frete | A02 | ⛔ | `CMP` | Existe só na API, para o frete negociável de RF37; nenhuma tela usa |
| **RF39** | Permitir que o fluxo prossiga enquanto se aguarda o aceite do frete | A02 | ✅ | `CMP` | A compra segue com um aviso minimizado enquanto o frete não é aceito |
| **RF07** | Permitir atribuir coletas agendadas a uma rota de coleta | A05 | ⛔ | `REQ` |  |
| **RF40** | Disponibilizar ao cooperado a rota do dia com as paradas ordenadas | A06 | ✅ | `REQ` | A Minha Rota: as paradas do dia em sequência, com o contato de cada empresa, para quem transporta (transportadora, comprador que retira, vendedor que entrega) |
| **RF41** | Registrar check-in e check-out com foto, horário e coordenadas | A06 | ⛔ | `REQ` |  |
| **RF10** | Permitir marcar a coleta como realizada | A02, A06 | ✅ | `REQ` | O comprador confirma o recebimento, com foto |
| **RF12** | Registrar a quantidade real coletada, em quilogramas | A06 | 🟡 | `REQ` | Opcional, só no aplicativo, e gravado no primeiro material da oferta |


### 2.6 Financeiro e documentação

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF42** | Calcular a comissão da plataforma sobre compra, venda e frete | Sistema | ✅ | `CMP` | 1% sobre a compra, pago pelo comprador; 1% retido do vendedor; 1% sobre o frete só quando o transporte é de terceiro |
| **RF43** | Permitir a consulta da transação aos participantes da operação | A01, A02, A03 | ✅ | `CMP` | Na web, a consulta é do comprador |
| **RF44** | Emitir automaticamente a nota fiscal da operação | Sistema | 🧪 | `PRD` | NF-e no leiaute oficial, com chave de 44 dígitos, sem assinatura digital nem transmissão à SEFAZ; DANFE com a marca de documento sem valor fiscal |
| **RF45** | Emitir os documentos de acompanhamento do transporte de resíduos | Sistema | 🧪 | `PRD` | MTR no formato do sistema de Minas Gerais, sem transmissão ao órgão ambiental |
| **RF46** | Armazenar e disponibilizar os documentos emitidos para download | Todos | ✅ | `PRD` | Download do XML e do PDF dos documentos simulados |


### 2.7 Comunicação

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF47** | Permitir a troca de mensagens entre os participantes de uma operação | Todos | ✅ | `REQ` |  |
| **RF48** | Encaminhar o usuário diretamente à conversa da operação concluída | A01, A02 | ✅ | `CMP` | Botão para o comprador, na web |
| **RF49** | Notificar o usuário sobre eventos relevantes da operação | Todos | ✅ | `CMP` | A transportadora não é avisada quando surge frete novo |
| **RF50** | Entregar notificações sem exigir recarregamento da página | Todos | ✅ | `CMP` | Consulta automática a cada 10 segundos |


### 2.8 Indicadores e reputação

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF11** | Permitir a consulta do histórico de operações | A01, A02 | ✅ | `REQ` | No aplicativo, por usuário; a web mostra as 20 coletas mais recentes, sem filtrar por usuário |
| **RF51** | Consolidar indicadores ambientais e financeiros por competência | A01, A02 | 🟡 | `REQ` | O aplicativo soma os quilos do mês; não há CO₂ nem valores, e a web não separa por mês |
| **RF52** | Permitir a exportação do relatório consolidado | A01, A02 | ✅ | `REQ` | Só no aplicativo, em PDF e CSV |
| **RF53** | Permitir a avaliação mútua entre participantes após a operação | Todos | ⛔ | `REQ` |  |


### 2.9 Conformidade e auditoria

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF54** | Registrar o consentimento do usuário quanto ao tratamento de dados | Todos | ⛔ | `AUD` |  |
| **RF55** | Registrar em trilha auditável as operações realizadas no sistema | Sistema | 🟡 | `AUD` | O antes e o depois só são gravados no login e na administração; o resto fica no registro de requisições, por 90 dias |
| **RF56** | Permitir a exclusão lógica de cadastro preservando o histórico contábil | A07 | 🟡 | `AUD` | Só a suspensão pelo administrador; a data de exclusão nunca é gravada |


---

## 3 Panorama de implementação

| Situação | Quantidade | Percentual |
|---|---|---|
| ✅ Implementado | 37 | 66% |
| 🧪 Simulado | 2 | 4% |
| 🟡 Parcial | 10 | 18% |
| ⛔ Não implementado | 7 | 12% |
| **Total** | **56** | **100%** |

Contagem de 30/11/2026. Em 04/09/2026, quando esta especificação foi consolidada, eram 21 implementados, 12 parciais e 23 não implementados; o aplicativo móvel ainda não tinha sido iniciado, e a emissão de documentos não existia.

### 3.1 Regra do transporte

Ao publicar a oferta, o vendedor diz, em cada janela de coleta, quem faz o transporte. O frete é calculado na publicação nos três casos (o sistema sugere o valor e o vendedor confirma).

| Quem transporta | No fechamento da compra | Solicitação de frete |
|---|---|---|
| Transportadora (terceiro) | O frete entra no total | Abre para as transportadoras, que aceitam o preço calculado |
| O comprador | Pergunta "Você tem transporte próprio?". Sim: o frete não entra no total. Não: o frete entra no total | Só quando o comprador responde que não tem transporte |
| O vendedor | O frete entra no total e vai para o vendedor | Não abre |

A comissão de 1% sobre o frete só incide quando o transporte é de terceiro (RF42).

## 4 Requisitos ainda não atendidos

| RF | Requisito | Situação |
|---|---|---|
| RF44, RF45 | Emissão dos documentos com valor legal | Simulada; depende do certificado digital da empresa e do credenciamento na SEFAZ e no órgão ambiental |
| RF17 | Foto obrigatória do resíduo | Não implementado |
| RF07, RF41 | Rotas montadas pelo coordenador e registro em campo | Não implementados |
| RF37, RF38 | Proposta de valor de frete pela transportadora | Fora da regra de negócio adotada (seção 3.1) |
| RF53 | Avaliação mútua | Não implementado |
| RF54 | Consentimento para tratamento de dados | Não implementado |
| RF13, RF15, RF16, RF21, RF24, RF31, RF12, RF51, RF55, RF56 | Parciais | O que falta está na coluna Observação |

## 5 Documentos relacionados

- `2-Requisitos.md` — especificação original, mantida por rastreabilidade
- `11-Requisitos-Nao-Funcionais.md`
- `12-Casos-de-Uso.md`
- `8-Diagramas-de-Processos.md`
- `Operação de Venda de Residuos.drawio` e `Processo de compras Rota-Verde.drawio`
