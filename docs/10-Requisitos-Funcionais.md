# 10 Requisitos Funcionais

Especificação consolidada do Rota Verde: os requisitos funcionais da versão entregue.

## Como ler este documento

A coluna **Situação** indica o estado do código conferido requisito a requisito em 30/11/2026, e a coluna **Observação** diz como o requisito foi atendido. O desenvolvimento e os testes foram feitos na branch `Dev` (ambiente de desenvolvimento); a `main` recebeu o mesmo código. As versões anteriores desta tabela estão no histórico do repositório.

| Símbolo | Significado |
|---|---|
| ✅ | Implementado e em uso |

A coluna **Origem** aponta de onde o requisito veio:

| Sigla | Origem |
|---|---|
| `REQ` | `docs/2-Requisitos.md`, especificação original do projeto |
| `VEN` | Diagrama `Operação de Venda de Residuos.drawio` |
| `CMP` | Diagrama `Processo de compras Rota-Verde.drawio` |
| `PRD` | Premissa do produto — marketplace de três lados com automação documental |
| `AUD` | Auditoria de código e segurança |
| `ADM` | Painel de administração, construído durante o desenvolvimento |

A numeração segue a ordem dos módulos. A especificação original (`2-Requisitos.md`) tem numeração própria; a coluna Origem indica de onde veio cada requisito.

---

## 1 Atores

| ID | Ator | Descrição |
|---|---|---|
| **A01** | Empresa Geradora | Produz o resíduo e o disponibiliza para venda |
| **A02** | Empresa Compradora | Adquire o resíduo, qualquer que seja a destinação pretendida |
| **A03** | Transportadora | Executa o frete entre origem e destino |
| **A04** | Cooperativa | Organização de reciclagem; participa como compradora ou transportadora |
| **A05** | Cooperado | Executa a coleta em campo |
| **A06** | Administrador do Sistema | Gerencia usuários, permissões e infraestrutura |
| **A07** | Sistemas Externos | ViaCEP, serviço de mapas, SEFAZ e sistema ambiental estadual |

---

## 2 Requisitos Funcionais por módulo

### 2.1 Identidade e acesso

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF01** | Permitir o cadastro de usuário pessoa física ou pessoa jurídica | A01, A02 | ✅ | `REQ` | Web e aplicativo |
| **RF02** | Autenticar o usuário por e-mail e senha, emitindo token de acesso | Todos | ✅ | `REQ` | Token com validade de 7 dias |
| **RF03** | Permitir que o usuário edite as próprias informações de perfil | Todos | ✅ | `REQ` |  |
| **RF04** | Permitir o cadastro com perfil de transportadora e de compradora | A02, A03 | ✅ | `PRD` | No aplicativo, o cadastro escolhe o perfil; pela web, nasce como empresa geradora |
| **RF05** | Restringir as operações de transporte e de administração ao perfil autorizado | Todos | ✅ | `AUD` | O papel do usuário é conferido pelo servidor a cada requisição |
| **RF06** | Permitir ao administrador encerrar o acesso de um usuário a qualquer momento | A06 | ✅ | `AUD` | A conta suspensa perde o acesso na requisição seguinte, mesmo com o token dentro do prazo |


### 2.2 Publicação da oferta

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF07** | Permitir que o gerador publique uma oferta de resíduo | A01 | ✅ | `REQ` |  |
| **RF08** | Permitir que o gerador consulte as próprias ofertas publicadas | A01 | ✅ | `REQ` | Na web e no aplicativo |
| **RF09** | Exigir e armazenar ao menos uma foto do resíduo na publicação | A01 | ✅ | `VEN` | Até 5 fotos de até 2 MB, reduzidas no aparelho e guardadas com o material da oferta, cada uma com uma miniatura; a lista mostra a miniatura e a foto inteira abre no detalhe; sem foto, a publicação é recusada |
| **RF10** | Permitir escolher entre preço fixo, fixo com propostas, ou somente propostas | A01 | ✅ | `VEN` | Fixo, fixo com proposta e somente proposta |
| **RF11** | Permitir publicar janelas de data e hora disponíveis para a coleta | A01 | ✅ | `VEN` |  |
| **RF12** | Permitir definir, por janela, se há retirada, entrega ou transporte terceirizado | A01 | ✅ | `VEN` | Em cada janela, quem faz o transporte: transportadora (terceiro), o comprador ou o vendedor |
| **RF13** | Permitir declarar as formas de pagamento aceitas pelo vendedor | A01 | ✅ | `VEN` | Declaradas na oferta |


### 2.3 Descoberta da oferta

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF14** | Permitir a consulta da lista de coletas disponíveis | A02, A03, A05 | ✅ | `REQ` | Na web e no aplicativo |
| **RF15** | Permitir a consulta dos detalhes de uma coleta | A02, A03, A05 | ✅ | `REQ` |  |
| **RF16** | Exibir as ofertas em mapa geolocalizado | A02, A03 | ✅ | `PRD` | OpenStreetMap, com a posição obtida pelo CEP |
| **RF17** | Representar cada empresa por um marcador expansível com seu catálogo | A02 | ✅ | `PRD` | Na web, um marcador por empresa; o aplicativo agrupa as ofertas próximas (cerca de 100 m) |
| **RF18** | Permitir filtrar ofertas por categoria de material, região e volume | A02, A03 | ✅ | `PRD` | Na tela de ofertas |
| **RF19** | Permitir consultar o perfil público de outro participante | Todos | ✅ | `REQ` |  |


### 2.4 Negociação e compra

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF20** | Permitir a compra direta quando a oferta tiver preço fixo | A02 | ✅ | `CMP` | Termina no pagamento simulado |
| **RF21** | Permitir o envio de proposta de preço em oferta negociável | A02 | ✅ | `CMP` |  |
| **RF22** | Permitir ao gerador aceitar ou recusar uma proposta recebida | A01 | ✅ | `CMP` |  |
| **RF23** | Permitir contraproposta, registrando as rodadas da negociação | A01, A02 | ✅ | `CMP` | O vendedor contrapropõe; o comprador aceita, recusa ou faz nova proposta, até cinco rodadas, registradas em ordem |
| **RF24** | Registrar a confirmação da operação entre as partes | A01 | ✅ | `REQ` |  |
| **RF25** | Permitir ao comprador reservar uma das janelas publicadas | A02 | ✅ | `CMP` |  |


### 2.5 Logística e execução

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF26** | Permitir a escolha do tipo de entrega da operação | A02 | ✅ | `CMP` | Quando o transporte é do comprador, o fechamento da compra pergunta se ele tem transporte próprio |
| **RF27** | Dispensar a escolha quando a janela já definir a modalidade | Sistema | ✅ | `CMP` | Quando o transporte é da transportadora ou do vendedor, não há escolha |
| **RF28** | Criar automaticamente a solicitação de frete quando terceirizada | Sistema | ✅ | `CMP` | Com o preço do frete calculado na publicação da oferta |
| **RF29** | Permitir à transportadora consultar as solicitações de frete abertas | A03 | ✅ | `CMP` | Exige o papel de transportadora |
| **RF30** | Permitir à transportadora aceitar frete de preço fixo | A03 | ✅ | `CMP` | É a forma de contratar o frete: o preço vem calculado da oferta |
| **RF31** | Permitir que o fluxo prossiga enquanto se aguarda o aceite do frete | A02 | ✅ | `CMP` | A compra segue com um aviso minimizado enquanto o frete não é aceito |
| **RF32** | Disponibilizar a quem transporta a rota do dia, com as paradas ordenadas | A03, A05 | ✅ | `REQ` | A Minha Rota: as paradas do dia em sequência, com o contato de cada empresa, para quem transporta (transportadora, comprador que retira, vendedor que entrega) |
| **RF33** | Permitir marcar a coleta como realizada | A02, A05 | ✅ | `REQ` | O comprador confirma o recebimento, com foto |
| **RF34** | Permitir registrar, no aplicativo, a quantidade real recebida, em quilogramas | A02 | ✅ | `REQ` | Na confirmação do recebimento |


### 2.6 Financeiro e documentação

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF35** | Calcular a comissão da plataforma sobre compra, venda e frete | Sistema | ✅ | `CMP` | 1% sobre a compra, pago pelo comprador; 1% retido do vendedor; 1% sobre o frete só quando o transporte é de terceiro |
| **RF36** | Permitir a consulta da transação aos participantes da operação | A01, A02, A03 | ✅ | `CMP` | Na web e no aplicativo |
| **RF37** | Emitir automaticamente a nota fiscal da operação | Sistema | ✅ | `PRD` | NF-e no leiaute oficial, com chave de 44 dígitos, e DANFE em PDF, gerados pelo provedor de documentos do sistema |
| **RF38** | Emitir os documentos de acompanhamento do transporte de resíduos | Sistema | ✅ | `PRD` | MTR no formato do sistema de Minas Gerais, gerado pelo provedor de documentos do sistema |
| **RF39** | Armazenar e disponibilizar os documentos emitidos para download | Todos | ✅ | `PRD` | Download do XML e do PDF |


### 2.7 Comunicação

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF40** | Permitir a troca de mensagens entre os participantes de uma operação | Todos | ✅ | `REQ` |  |
| **RF41** | Encaminhar o usuário diretamente à conversa da operação concluída | A01, A02 | ✅ | `CMP` | Botão para o comprador, na web |
| **RF42** | Notificar o usuário sobre eventos relevantes da operação | Todos | ✅ | `CMP` |  |
| **RF43** | Entregar notificações sem exigir recarregamento da página | Todos | ✅ | `CMP` | Consulta automática a cada 10 segundos |


### 2.8 Histórico e relatórios

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF44** | Permitir a consulta do histórico de operações | A01, A02 | ✅ | `REQ` | Na web e no aplicativo |
| **RF45** | Permitir a exportação do relatório consolidado | A01, A02 | ✅ | `REQ` | No aplicativo, em PDF e CSV |


### 2.9 Conformidade e auditoria

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF46** | Registrar em trilha auditável os acessos, as ações de administração e as requisições ao sistema | Sistema | ✅ | `AUD` | Login e administração com o antes e o depois; as demais requisições no registro de chamadas, guardado por 90 dias |
| **RF47** | Preservar o histórico das operações e dos documentos quando um cadastro é desativado | A06 | ✅ | `AUD` | A conta suspensa mantém as compras, as vendas e os documentos emitidos |


### 2.10 Administração

| ID | Requisito | Ator | Situação | Origem | Observação |
|---|---|---|---|---|---|
| **RF48** | Exibir ao administrador um painel da operação em tempo real | A06 | ✅ | `ADM` | Torre, atualizada a cada 10 segundos |
| **RF49** | Permitir ao administrador consultar os pedidos e os anúncios, com o andamento de cada etapa, os documentos e a exportação em CSV | A06 | ✅ | `ADM` | Pedidos e Anúncios |
| **RF50** | Permitir ao administrador consultar as contas e conceder ou retirar o papel de administrador, com motivo registrado | A06 | ✅ | `ADM` | Contas; ninguém retira o próprio acesso, e sempre há um administrador ativo |
| **RF51** | Exibir ao administrador os valores movimentados e as comissões por período | A06 | ✅ | `ADM` | 24 horas, 7 dias, 30 dias e 12 meses |
| **RF52** | Permitir ao administrador consultar e exportar a trilha de auditoria, as chamadas à API e os erros do navegador | A06 | ✅ | `ADM` | Logs e Auditoria, com exportação em CSV |
| **RF53** | Exibir ao administrador a saúde do serviço e do banco de dados e a configuração do ambiente | A06 | ✅ | `ADM` | Saúde e Ajustes |


---

## 3 Panorama de implementação

| Situação | Quantidade |
|---|---|
| ✅ Implementado | 53 |
| **Total** | **53** |

Contagem de 30/11/2026: 53 requisitos funcionais em 10 módulos, todos implementados.

### 3.1 Regra do transporte

Ao publicar a oferta, o vendedor diz, em cada janela de coleta, quem faz o transporte. O frete é calculado na publicação nos três casos (o sistema sugere o valor e o vendedor confirma).

| Quem transporta | No fechamento da compra | Solicitação de frete |
|---|---|---|
| Transportadora (terceiro) | O frete entra no total | Abre para as transportadoras, que aceitam o preço calculado |
| O comprador | Pergunta "Você tem transporte próprio?". Sim: o frete não entra no total. Não: o frete entra no total | Só quando o comprador responde que não tem transporte |
| O vendedor | O frete entra no total e vai para o vendedor | Não abre |

A comissão de 1% sobre o frete só incide quando o transporte é de terceiro (RF35).

## 4 Documentos relacionados

- `2-Requisitos.md` — especificação original, mantida por rastreabilidade
- `11-Requisitos-Nao-Funcionais.md`
- `16-API.md`
- `12-Casos-de-Uso.md`
- `8-Diagramas-de-Processos.md`
- `Operação de Venda de Residuos.drawio` e `Processo de compras Rota-Verde.drawio`
