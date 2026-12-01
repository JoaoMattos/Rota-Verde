# 3 Modelagem e diagramas arquiteturais: (Modelo C4)

O sistema **Rota Verde** é um marketplace de coleta de resíduos recicláveis que conecta geradores (empresas e pessoas físicas) a compradores (cooperativas, recicladoras e outras pessoas físicas), promovendo eficiência logística e impacto ambiental positivo. Suporta os modelos de negócio **B2B**, **B2C** e **C2C**.

> **Versão descrita:** sistema entregue, conferido no código em 30/11/2026.  
> **Responsáveis:**  
> - Pedro Gonzaga – Backend,Documentação e testes (API e integrações)  
> - João Matos – Frontend Web,Banco de dados,ORM e Mobile(Flutter)    



---

## Diagrama Geral da Solução (solucao_geral)

O diagrama representa a arquitetura do sistema Rota Verde, organizada em camadas que seguem o fluxo **da esquerda para a direita e de cima para baixo**, com **caixas maiores representando os ambientes principais**:

- **Interfaces (Usuário):** Aplicativo Mobile (Flutter (Dart)) e Web App (React), que permitem publicar e comprar ofertas, agendar coletas, seguir a rota do dia e consultar o histórico; o aplicativo exporta o relatório em PDF e CSV.  
- **Camada de Negócio (API):** Implementada em Node.js + NestJS, responsável por autenticação (JWT e papéis), coletas, compras, transporte, rota do dia, pagamentos, documentos e administração.  
- **Componentes Externos:** Prisma ORM, mapas do OpenStreetMap e serviços de CEP e geocodificação.  
- **Infraestrutura:** Banco de dados MySQL; API publicada na Render, interface web e banco na HostGator, com ambientes de desenvolvimento, homologação e produção.

```mermaid
graph LR
    subgraph INTERFACES["🖥️ Interfaces do Usuário"]
        direction TB
        WEB["Aplicação Web<br/>(React + Tailwind)"]
        MOBILE["Aplicativo Mobile<br/>(Flutter (Dart))"]
    end

    subgraph API["⚙️ Camada de Negócio (API)"]
        direction TB
        NEST["Servidor API<br/>(Node.js + NestJS)"]
        AUTH_S["Autenticação<br/>(JWT + papéis)"]
        COLETA_S["Coletas e Compras"]
        ROTA_S["Rota do Dia"]
        DOC_S["Pagamentos e Documentos"]
        ADMIN_S["Administração"]
    end

    subgraph EXTERNOS["🔌 Componentes Externos"]
        direction TB
        PRISMA["Prisma ORM"]
        MAPS["Mapas<br/>(OpenStreetMap)"]
        CEP["CEP e geocodificação<br/>(ViaCEP / AwesomeAPI /<br/>BrasilAPI / Nominatim)"]
    end

    subgraph INFRA["🏗️ Infraestrutura"]
        direction TB
        DB[("MySQL")]
        DEPLOY["Hospedagem<br/>(Render + HostGator)"]
    end

    WEB -->|HTTPS / REST| NEST
    MOBILE -->|HTTPS / REST| NEST
    WEB --> MAPS
    MOBILE --> MAPS
    NEST --> AUTH_S
    NEST --> COLETA_S
    NEST --> ROTA_S
    NEST --> DOC_S
    NEST --> ADMIN_S
    NEST --> PRISMA
    NEST --> CEP
    PRISMA --> DB
    NEST --> DEPLOY
```

---

## 3.1 Nível 1: Diagrama de Contexto (diagrama_contexto)

O diagrama apresenta uma visão geral do sistema Rota Verde como uma caixa central, destacando sua interação com atores humanos e sistemas externos.

**Atores principais:**
- Empresa Geradora: publica ofertas de resíduo e acompanha as vendas.  
- Empresa Compradora: encontra ofertas no mapa, compra e paga.  
- Transportadora: aceita fretes e segue a rota do dia.  
- Pessoa Física (PF): gera e/ou compra resíduos sem vínculo com empresa (B2C/C2C).  
- Cooperativa: atua como compradora ou transportadora.  
- Cooperado: executa a coleta e registra o recebimento com foto.  
- Administrador: gerencia contas e permissões e acompanha a operação no painel.

**Sistemas externos:**
- Mapas (OpenStreetMap) para o mapa de ofertas e da rota do dia.  
- Serviços de CEP e geocodificação (ViaCEP, AwesomeAPI, BrasilAPI e Nominatim) para preencher o endereço e obter as coordenadas.

```mermaid
graph TB
    %% Atores Humanos
    EMP["👔 Empresa Geradora<br/>(Publica ofertas, acompanha as vendas)"]
    COMPRA["🛒 Empresa Compradora<br/>(Encontra ofertas, compra e paga)"]
    TRANSP["🚚 Transportadora<br/>(Aceita fretes, segue a rota do dia)"]
    COOP["🏭 Cooperativa<br/>(Atua como compradora ou transportadora)"]
    COOPERADO["👷 Cooperado<br/>(Executa a coleta, registra o recebimento)"]
    ADMIN["🔧 Administrador<br/>(Gerencia contas, acompanha a operação)"]
    PF["🧑 Pessoa Física<br/>(Gera e/ou compra resíduos — B2C/C2C)"]

    %% Sistema Central
    SISTEMA["🌿 Sistema Rota Verde<br/><br/>Plataforma de gestão de coleta<br/>de resíduos recicláveis<br/><br/>(NestJS + React + Flutter + MySQL)"]

    %% Sistemas Externos
    MAPAS["🗺️ Mapas<br/>(OpenStreetMap)<br/>Mapa de ofertas e da rota"]
    CEPSVC["📮 CEP e geocodificação<br/>(ViaCEP / AwesomeAPI / BrasilAPI / Nominatim)<br/>Endereço e coordenadas"]

    %% Conexões dos atores com o sistema
    EMP -->|"Publica ofertas<br/>Negocia e vende"| SISTEMA
    COMPRA -->|"Busca no mapa<br/>Compra e paga"| SISTEMA
    TRANSP -->|"Aceita fretes<br/>Segue a rota do dia"| SISTEMA
    COOP -->|"Compra ou transporta<br/>com os papéis da cooperativa"| SISTEMA
    COOPERADO -->|"Segue a rota do dia<br/>Registra a coleta com foto"| SISTEMA
    ADMIN -->|"Gerencia contas<br/>Acompanha o painel"| SISTEMA
    PF -->|"Gera/compra resíduos<br/>Acompanha coletas"| SISTEMA

    %% Conexões do sistema com externos
    SISTEMA -->|"Exibe o mapa de ofertas<br/>e o mapa da rota"| MAPAS
    SISTEMA -->|"Busca endereço por CEP<br/>Converte CEP em coordenadas"| CEPSVC
```

---

## 3.2 Nível 2: Diagrama de Contêiner (diagrama_conteiner)

O diagrama apresenta a arquitetura de software em alto nível do sistema Rota Verde, mostrando como as responsabilidades são distribuídas entre os contêineres e as tecnologias adotadas.

**Interfaces do Usuário:**
- Aplicação Web (React), carregada no navegador sem etapa de compilação.  
- Aplicativo Mobile (Flutter (Dart)) para dispositivos móveis.  
- Aplicação API: Núcleo da solução, implementado em Node.js + NestJS, expõe serviços via REST/HTTPS e concentra a lógica de negócio.

**Serviços e Integrações:**
- Banco de Dados: MySQL com ORM Prisma para persistência; as fotos, os anexos das mensagens e os documentos emitidos ficam no próprio banco.  
- Mapas: OpenStreetMap, com Leaflet na web e flutter_map no aplicativo.  
- CEP e geocodificação: ViaCEP para preencher o endereço; AwesomeAPI, BrasilAPI e Nominatim para obter as coordenadas.  
- Autenticação: Baseada em JWT, com os papéis do usuário conferidos pelo servidor a cada requisição.

📍 **Origem dos mapas e das coordenadas:**  
Os mapas usam o **OpenStreetMap**, sem chave de acesso: **Leaflet** na web e **flutter_map** no aplicativo, que também aceita o Google Maps quando o build recebe a chave.  
As coordenadas são obtidas no servidor a partir do CEP, pela **AwesomeAPI**, com a **BrasilAPI** como reserva e o **Nominatim** (OpenStreetMap) quando o CEP não resolve.

```mermaid
graph TB
    subgraph USUARIO["👤 Usuários"]
        NAV["🌐 Navegador Web<br/>(Chrome, Edge)"]
        CEL["📱 Dispositivo Móvel<br/>(Android 7.0+ / iOS 14+)"]
    end

    subgraph FRONTEND["🖥️ Camada de Apresentação"]
        WEBAPP["Aplicação Web<br/>(React + Tailwind, sem etapa de compilação)<br/><br/>Compra, venda, transporte e mensagens<br/>Foco: gestão e administração"]
        MOBILEAPP["Aplicativo Mobile<br/>(Flutter (Dart))<br/><br/>As mesmas funções da web<br/>Foco: operação em campo"]
    end

    subgraph BACKEND_LAYER["⚙️ Camada de Negócio"]
        API_APP["Aplicação API<br/>(Node.js + NestJS)<br/><br/>Lógica de negócio,<br/>autenticação, rotas REST,<br/>notificações consultadas a cada 10 s"]
    end

    subgraph DADOS_LAYER["💾 Camada de Dados"]
        MYSQL[("Banco de Dados<br/>MySQL<br/><br/>Usuários, coletas, materiais,<br/>pagamentos, documentos, mensagens,<br/>fotos e registros")]
    end

    subgraph SERVICOS["🔌 Serviços Externos"]
        MAPA_SVC["Mapas<br/>(OpenStreetMap)<br/><br/>Mapa de ofertas e da rota do dia"]
        CEP_SVC["CEP e geocodificação<br/>(ViaCEP / AwesomeAPI /<br/>BrasilAPI / Nominatim)<br/><br/>Endereço e coordenadas"]
    end

    NAV -->|"HTTPS"| WEBAPP
    CEL -->|"HTTPS"| MOBILEAPP
    WEBAPP -->|"REST / HTTPS"| API_APP
    MOBILEAPP -->|"REST / HTTPS"| API_APP
    API_APP -->|"Prisma ORM"| MYSQL
    WEBAPP -->|"Mapa"| MAPA_SVC
    MOBILEAPP -->|"Mapa"| MAPA_SVC
    WEBAPP -->|"Busca por CEP"| CEP_SVC
    API_APP -->|"Coordenadas pelo CEP"| CEP_SVC
```

---

## 3.3 Nível 3: Componentes e Código (diagrama_componentes)

O contêiner **Aplicação API** é o núcleo da aplicação Rota Verde.  
Aqui são descritos seus componentes internos, a regra de negócio central e o modelo de código que implementa a arquitetura do sistema.

---

### ⚙️ Regras de Negócio
O processo de **coleta** inicia-se quando um **gerador** publica uma oferta de resíduo, com foto, preço e janelas de coleta, e define em cada janela quem faz o transporte.  
O **comprador** encontra a oferta no mapa, compra pelo preço anunciado ou negocia em rodadas, reserva uma janela e paga. O pagamento gera a nota fiscal e o manifesto de transporte, e o valor fica guardado até o comprador confirmar o recebimento com foto.  
Durante o processo:
- Quem faz o transporte (transportadora, comprador que retira ou vendedor que entrega) segue as paradas do dia em A Minha Rota;  
- As fotos, os anexos das mensagens e os documentos emitidos são gravados no banco;  
- As partes conversam na mensagem da coleta e recebem notificações; o histórico de operações e o volume do mês ficam disponíveis, com exportação em PDF e CSV no aplicativo.  

Essas regras garantem **rastreabilidade, eficiência e transparência** em todo o fluxo logístico da coleta.

---

### 🧱 Componentes Principais

```mermaid
graph TB
    subgraph INTERFACES["🖥️ Interfaces do Usuário (acessam a mesma API)"]
        WEB_C["Aplicação Web (ReactJS)<br/>Compra, venda, transporte e mensagens<br/>Foco: gestão e administração"]
        MOB_C["Aplicativo Mobile (Flutter (Dart))<br/>As mesmas funções da web<br/>Relatórios em PDF e CSV<br/>Foco: operação em campo no dia a dia"]
    end

    subgraph API_COMPONENTES["⚙️ Aplicação API (Node.js + NestJS) — Componentes Internos"]
        subgraph CONTROLADORES["📥 Controladores (Recebem as requisições HTTP)"]
            AUTH_CTRL["Controlador de Autenticação e Usuários<br/>Login, cadastro, perfil e troca de senha"]
            COLETA_CTRL["Controladores de Coletas e Frete<br/>Publicar, listar e detalhar ofertas,<br/>janelas de coleta e frete sugerido"]
            NEGOC_CTRL["Controlador de Compras<br/>Compra direta, propostas e contrapropostas,<br/>agendamento, logística e recebimento"]
            TRANSP_CTRL["Controlador de Transporte<br/>Fretes abertos e aceite do frete"]
            ROTA_CTRL["Controlador da Rota do Dia<br/>Paradas do dia de quem transporta"]
            PAG_CTRL["Controladores de Pagamentos e Documentos<br/>Pagamento, NF-e, MTR e DANFE"]
            CHAT_CTRL["Controlador de Mensagens<br/>Conversa entre as partes da coleta"]
            NOTIF_CTRL["Controlador de Notificações<br/>Avisos consultados a cada 10 s"]
            ADMIN_CTRL["Controlador de Administração<br/>Torre, pedidos, contas, dinheiro,<br/>logs, auditoria, saúde e ajustes"]
        end

        subgraph SERVICOS_INT["🧠 Serviços (Lógica de Negócio)"]
            AUTH_SVC["Serviço de Autenticação<br/>JWT, bcrypt, papéis conferidos a cada requisição"]
            COLETA_SVC["Serviço de Coletas<br/>Regras de status, validações"]
            NEGOC_SVC["Serviço de Compras<br/>Propostas com prazo de 48h, reserva da janela,<br/>logística e comissão"]
            LOGIST_SVC["Serviço de Transporte<br/>Solicitação e aceite do frete"]
            ROTA_SVC["Serviço da Rota do Dia<br/>Ordena as paradas do dia por horário e proximidade"]
            PAG_SVC["Serviços de Pagamentos e Documentos<br/>Valor guardado até o recebimento,<br/>emissão da NF-e e do MTR"]
            MSG_SVC["Serviço de Mensagens e Notificações<br/>Conversa da coleta e avisos"]
            ADMIN_SVC["Serviços de Administração<br/>Consultas, exportação em CSV,<br/>trilha de auditoria"]
            GEO_SVC["Serviço de Geocodificação<br/>Coordenadas a partir do CEP"]
        end
    end

    subgraph EXTERNOS_C["🔌 Componentes Externos"]
        PRISMA_C["Prisma ORM<br/>Acesso ao banco de dados"]
        CEP_COMP["CEP e geocodificação<br/>(AwesomeAPI / BrasilAPI / Nominatim)<br/>Coordenadas pelo CEP"]
    end

    subgraph BANCO["💾 Banco de Dados"]
        DB_C[("MySQL<br/>Tabelas: usuario, empresa, coleta,<br/>material, disponibilidade, negociacao,<br/>pagamento, transacao, documento,<br/>pedido, mensagem, notificacao, logs")]
    end

    %% Ambas interfaces acessam TODOS os controladores pela mesma API
    WEB_C -->|"REST / HTTPS"| AUTH_CTRL
    WEB_C -->|"REST / HTTPS"| COLETA_CTRL
    MOB_C -->|"REST / HTTPS"| AUTH_CTRL
    MOB_C -->|"REST / HTTPS"| COLETA_CTRL

    %% Controladores delegam para Serviços
    AUTH_CTRL --> AUTH_SVC
    COLETA_CTRL --> COLETA_SVC
    NEGOC_CTRL --> NEGOC_SVC
    TRANSP_CTRL --> LOGIST_SVC
    ROTA_CTRL --> ROTA_SVC
    PAG_CTRL --> PAG_SVC
    CHAT_CTRL --> MSG_SVC
    NOTIF_CTRL --> MSG_SVC
    ADMIN_CTRL --> ADMIN_SVC

    %% Serviços acessam componentes externos
    AUTH_SVC --> PRISMA_C
    AUTH_SVC --> GEO_SVC
    COLETA_SVC --> PRISMA_C
    COLETA_SVC --> GEO_SVC
    NEGOC_SVC --> PRISMA_C
    LOGIST_SVC --> PRISMA_C
    ROTA_SVC --> PRISMA_C
    PAG_SVC --> PRISMA_C
    MSG_SVC --> PRISMA_C
    ADMIN_SVC --> PRISMA_C
    GEO_SVC --> CEP_COMP

    %% Prisma acessa o banco
    PRISMA_C --> DB_C
```

> **📌 Sobre as Interfaces (Web e Mobile):**
>
> | Interface | Funcionalidades | Foco principal |
> |-----------|----------------|----------------|
> | **Web (React)** | Cadastro, coletas, mapa, agendamento, negociação, transporte, rota do dia, histórico, chat e painel de administração | Gestão, visão geral e administração |
> | **Mobile (Flutter (Dart))** | As mesmas da Web, com o relatório exportável em PDF e CSV | Operação em campo: rota do dia, foto do recebimento e quantidade real recebida |
>
> Ambas acessam **a mesma API** com os mesmos endpoints. A diferença é sobretudo de **foco de uso** (quem usa no escritório vs quem usa na rua); o cadastro com escolha do tipo de participante, a quantidade real recebida e a exportação do relatório ficam no aplicativo.

---

#### **API (Node.js + NestJS)**
Estruturada com base no padrão **Controlador-Serviço**, seguindo princípios RESTful:
- **Controladores:**  
  - `AuthController` e `UsersController` – cadastro, login, perfil e troca de senha.  
  - `ColetasController` – publica, lista e detalha as ofertas e as janelas de coleta.  
  - `ComprasController` – compra direta, negociação, agendamento, logística e confirmação do recebimento.  
  - `TransporteController` e `RotaController` – fretes abertos e rota do dia.  
  - `PagamentosController` e `DocumentosController` – pagamento e emissão da NF-e e do MTR.  
  - `AdminController` – painel de administração.  
- **Serviços:**  
  - `AuthService` – implementa autenticação (JWT e bcrypt).  
  - `ColetasService` e `ComprasService` – contêm a lógica de negócio das coletas e das compras.  
  - `RotaService` – ordena as paradas do dia de quem transporta.

#### **Componentes Externos**
- **Prisma ORM:** persistência de dados no banco relacional.  
- **Mapas (OpenStreetMap):** Leaflet na web e flutter_map no aplicativo.  
- **CEP e geocodificação:** ViaCEP para o endereço; AwesomeAPI, BrasilAPI e Nominatim para as coordenadas.  
- **Arquivos:** as fotos, os anexos das mensagens e os documentos emitidos ficam gravados no próprio banco.  

#### **Dados**
- **Banco de Dados MySQL** – modelo relacional com tabelas `usuario`, `empresa`, `coleta`, `material`, `disponibilidade`, `negociacao`, `pagamento`, `transacao`, `documento`, `pedido`, `mensagem` e `notificacao`, entre outras.

---

### 💻 Estrutura de Código — Nível 4: Diagrama ER (diagrama_ER)

O modelo de dados é implementado com **Prisma ORM** e segue a relação entre as principais entidades:

- **Usuário:** possui papéis (`gerador`, `comprador`, `transportadora`, `cooperativa`, `empresa`, `coordenador`, `cooperado`, `admin`).  
- **Coleta:** possui data, status e localização.  
- **Material:** armazena tipo, peso, categoria e as fotos do resíduo.  
- **Rota:** tabela do esquema que liga um cooperado a pontos de coleta; a rota do dia (A Minha Rota) é montada a partir das coletas agendadas, sem gravar nesta tabela.  
- **Relatório ESG:** tabela do esquema para totais mensais; o histórico e o volume do mês são calculados a partir das coletas, sem gravar nesta tabela.  

```mermaid
erDiagram
    USUARIO {
        int id PK "Identificador único"
        string nome_completo "Nome do usuário"
        string email "Email único"
        string senha_hash "Senha criptografada"
        string cpf "CPF - Pessoa Física (opcional)"
        string cnpj "CNPJ - Pessoa Jurídica (opcional)"
        string telefone "Telefone"
        string endereco "Endereço completo"
        string cep "CEP"
        float latitude "Latitude"
        float longitude "Longitude"
        json roles "Papéis: gerador | comprador | transportadora | cooperativa | empresa | coordenador | cooperado | admin"
        int empresa_id "FK para empresa (OPCIONAL - nulo para PF)"
        boolean ativo "Conta ativa"
        datetime criado_em "Data de criação"
    }

    EMPRESA {
        int id PK "Identificador único"
        string razao_social "Razão social"
        string cnpj "CNPJ único"
        enum tipo "geradora | cooperativa | compradora | transportadora"
        string endereco "Endereço"
        string certificados "Certificados ambientais"
        datetime criado_em "Data de criação"
    }

    COLETA {
        int id PK "Identificador único"
        int gerador_id FK "Quem disponibilizou (PF ou PJ)"
        int comprador_id FK "Quem comprou (PF ou PJ) - OPCIONAL"
        int transportadora_id FK "Quem transporta - OPCIONAL"
        enum status "disponivel | negociando | agendada | em_transito | finalizada | cancelada"
        enum modelo_preco "fixo | fixo_negociavel | negociavel"
        decimal preco_sugerido "Preço inicial"
        decimal preco_final "Preço acordado"
        string endereco_origem "Endereço de origem"
        enum tipo_logistica "retirada | entrega_gerador | terceirizada"
        json fotos "Fotos do recebimento"
        datetime agendada_para "Data agendada"
        datetime finalizada_em "Data de finalização"
    }

    MATERIAL {
        int id PK "Identificador único"
        int coleta_id FK "Coleta associada"
        enum categoria "plastico | papel | papelao | vidro | metal | oleo | eletronico | organico | outro"
        string descricao "Descrição do material"
        decimal quantidade_estimada_kg "Peso estimado"
        decimal quantidade_real_kg "Peso real recebido"
        decimal preco_por_kg "Preço por quilo"
        json fotos "Fotos do resíduo"
    }

    DISPONIBILIDADE {
        int id PK "Identificador único"
        int coleta_id FK "Coleta associada"
        date dia "Dia disponível"
        time hora_inicio "Horário de início"
        time hora_fim "Horário de fim"
        json tipos_logistica "Quem faz o transporte na janela"
        boolean reservado "Janela reservada"
        boolean confirmado "Reserva confirmada"
    }

    NEGOCIACAO {
        int id PK "Identificador único"
        int coleta_id FK "Coleta negociada"
        int proponente_id FK "Quem propôs (PF ou PJ)"
        decimal valor_proposto "Valor da proposta"
        enum status "pendente | aceita | recusada | expirada | contra_proposta"
        int rodada "Rodada da negociação"
        datetime expira_em "Prazo de resposta de 48h"
    }

    ROTA {
        int id PK "Identificador único"
        int cooperado_id FK "Cooperado da rota"
        int coordenador_id FK "Responsável pela rota"
        date data_rota "Data da rota"
        enum status "planejada | em_andamento | concluida | cancelada"
        decimal distancia_total_km "Distância total"
    }

    RELATORIO_ESG {
        int id PK "Identificador único"
        int empresa_id FK "Empresa do relatório (OPCIONAL para PF)"
        int usuario_id FK "Usuário do relatório (para PF sem empresa)"
        int mes "Mês de referência"
        int ano "Ano de referência"
        decimal total_kg_coletado "Total em kg"
        decimal co2_evitado_kg "CO2 evitado"
        int total_coletas "Número de coletas"
        decimal receita_total "Receita gerada"
    }

    %% === RELACIONAMENTOS ===

    %% Empresa é OPCIONAL para o usuário (vínculo pode ser nulo)
    %% PF sem empresa: empresa_id = nulo
    %% PJ ou funcionário: empresa_id preenchido
    EMPRESA |o--o{ USUARIO : "pode ter funcionários (vínculo opcional)"

    %% Qualquer USUARIO pode gerar coleta (PF ou PJ)
    USUARIO ||--o{ COLETA : "gera coleta (PF ou PJ)"

    %% Qualquer USUARIO pode comprar coleta (PF ou PJ)
    USUARIO ||--o{ COLETA : "compra coleta (PF ou PJ)"

    COLETA ||--o{ MATERIAL : "contém materiais"
    COLETA ||--o{ DISPONIBILIDADE : "tem horários disponíveis"
    COLETA ||--o{ NEGOCIACAO : "recebe propostas de preço"
    USUARIO ||--o{ ROTA : "cooperado da rota"
    EMPRESA |o--o{ RELATORIO_ESG : "totais mensais (se PJ)"
    USUARIO |o--o{ RELATORIO_ESG : "totais mensais (se PF)"
```

> **⚠️ Importante — Modelos de Negócio Suportados:**
>
> | Modelo | Exemplo | Como funciona no banco |
> |--------|---------|----------------------|
> | **B2B** (Empresa → Empresa) | Indústria vende sucata para recicladora | Gerador com `empresa_id` preenchido → Comprador com `empresa_id` preenchido |
> | **B2C** (Empresa → Pessoa) | Cooperativa coleta de pessoa física | Gerador com `empresa_id = nulo` (PF) → Comprador com `empresa_id` preenchido |
> | **C2C** (Pessoa → Pessoa) | Vizinho vende PET para outro vizinho | Gerador com `empresa_id = nulo` → Comprador com `empresa_id = nulo` |
>
> O campo `empresa_id` no USUARIO é **sempre opcional (pode ser nulo)**. Uma pessoa física (CPF) pode usar o sistema normalmente sem vínculo com nenhuma empresa.

---

## Referência: Imagens Originais

> As imagens PNG originais permanecem na pasta `docs/images/` como referência histórica do projeto inicial.  
> Os diagramas Mermaid acima descrevem o sistema entregue, em português.

| Diagrama | Arquivo Original | Versão Mermaid |
|----------|-----------------|----------------|
| Solução Geral | `images/solucao_geral.png` | Diagrama Geral da Solução (acima) |
| Contexto (Nível 1) | `images/diagrama_contexto.png` | Seção 3.1 |
| Contêiner (Nível 2) | `images/diagrama_conteiner.png` | Seção 3.2 |
| Componentes (Nível 3) | `images/diagrama_componentes.png` | Seção 3.3 |
| Entidade-Relacionamento (Nível 4) | `images/diagrama_ER.png` | Seção 3.3 (Diagrama ER) |
