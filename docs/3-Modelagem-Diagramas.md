# 3 Modelagem e diagramas arquiteturais: (Modelo C4)

O sistema **Rota Verde** é um marketplace de coleta de resíduos recicláveis que conecta geradores (empresas e pessoas físicas) a compradores (cooperativas, recicladoras e outras pessoas físicas), promovendo eficiência logística e impacto ambiental positivo. Suporta os modelos de negócio **B2B**, **B2C** e **C2C**.

> **Sprint atual:** Implementação do módulo de coletas, relatórios ESG e integração com mapas.  
> **Responsáveis:**  
> - Pedro Gonzaga – Backend (API e integrações)  
> - João Matos – Frontend Web  
> - Igor Lio – Mobile (Flutter)  
> - Arthur Eduardo – Banco de dados e ORM  
> - Pedro Cortez – Documentação e testes

---

## Diagrama Geral da Solução (solucao_geral)

O diagrama representa a arquitetura proposta para o sistema Rota Verde, organizada em camadas que seguem o fluxo **da esquerda para a direita e de cima para baixo**, com **caixas maiores representando os ambientes principais**:

- **Interfaces (Usuário):** Aplicativo Mobile (Flutter (Dart)) e Web App (React), que permitem agendamento de coletas, visualização de rotas e relatórios.  
- **Camada de Negócio (API):** Implementada em Node.js + NestJS, responsável por autenticação (JWT + RBAC), gestão de rotas, coletas e relatórios ESG.  
- **Componentes Externos:** Integrações com Prisma ORM, serviços de e-mail, SDK de mapas (Google Maps/Mapbox) e armazenamento em nuvem (S3/R2).  
- **Infraestrutura:** Banco de dados PostgreSQL e deploy em plataformas cloud (Vercel/Railway).

```mermaid
graph LR
    subgraph INTERFACES["🖥️ Interfaces do Usuário"]
        direction TB
        WEB["Aplicação Web<br/>(React + Vite + Tailwind)"]
        MOBILE["Aplicativo Mobile<br/>(Flutter (Dart))"]
    end

    subgraph API["⚙️ Camada de Negócio (API)"]
        direction TB
        NEST["Servidor API<br/>(Node.js + NestJS)"]
        AUTH_S["Autenticação<br/>(JWT + RBAC)"]
        COLETA_S["Gestão de Coletas"]
        ROTA_S["Gestão de Rotas"]
        RELAT_S["Relatórios ESG"]
    end

    subgraph EXTERNOS["🔌 Componentes Externos"]
        direction TB
        PRISMA["Prisma ORM"]
        EMAIL_C["Serviço de Email<br/>(Resend/SendGrid)"]
        MAPS["SDK de Mapas<br/>(Google Maps / Leaflet)"]
        STORAGE["Armazenamento<br/>(S3 / Cloudflare R2)"]
    end

    subgraph INFRA["🏗️ Infraestrutura"]
        direction TB
        PG[("PostgreSQL 16<br/>+ PostGIS")]
        REDIS[("Redis 7<br/>(Cache + Filas)")]
        DEPLOY["Deploy em Nuvem<br/>(Vercel + Railway)"]
    end

    WEB -->|HTTPS / REST| NEST
    MOBILE -->|HTTPS / REST| NEST
    NEST --> AUTH_S
    NEST --> COLETA_S
    NEST --> ROTA_S
    NEST --> RELAT_S
    NEST --> PRISMA
    NEST --> EMAIL_C
    NEST --> MAPS
    NEST --> STORAGE
    PRISMA --> PG
    NEST --> REDIS
    NEST --> DEPLOY
```

---

## 3.1 Nível 1: Diagrama de Contexto (diagrama_contexto)

O diagrama apresenta uma visão geral do sistema Rota Verde como uma caixa central, destacando sua interação com atores humanos e sistemas externos.

**Atores principais:**
- Empresa Geradora: agenda coletas e acessa relatórios ESG.  
- Pessoa Física (PF): gera e/ou compra resíduos sem vínculo com empresa (B2C/C2C).  
- Cooperativa: organiza rotas e recebe solicitações.  
- Cooperado: executa coletas e registra materiais.  
- Coordenador: gerencia tarefas e planeja rotas.  
- Administrador: controla usuários e permissões.

**Sistemas externos:**
- Serviço de Mapas (Google Maps/Mapbox) para geolocalização e rotas.  
- Armazenamento de Evidências (S3/R2) para fotos e comprovantes.  
- Serviço de Autenticação para login seguro (JWT + RBAC).

```mermaid
graph TB
    %% Atores Humanos
    EMP["👔 Empresa Geradora<br/>(Agenda coletas, acessa relatórios ESG)"]
    COOP["🏭 Cooperativa<br/>(Organiza rotas, recebe solicitações)"]
    COOPERADO["👷 Cooperado<br/>(Executa coletas, registra materiais)"]
    COORD["📋 Coordenador<br/>(Gerencia tarefas, planeja rotas)"]
    ADMIN["🔧 Administrador<br/>(Controla usuários e permissões)"]
    PF["🧑 Pessoa Física<br/>(Gera e/ou compra resíduos — B2C/C2C)"]

    %% Sistema Central
    SISTEMA["🌿 Sistema Rota Verde<br/><br/>Plataforma de gestão de coleta<br/>de resíduos recicláveis<br/><br/>(Node.js + NestJS + React)"]

    %% Sistemas Externos
    MAPAS["🗺️ Serviço de Mapas<br/>(Google Maps / Leaflet / OSRM)<br/>Geolocalização e rotas"]
    ARMAZENA["📁 Armazenamento de Evidências<br/>(Amazon S3 / Cloudflare R2)<br/>Fotos e comprovantes"]
    AUTENT["🔐 Serviço de Autenticação<br/>(JWT + RBAC)<br/>Login seguro"]
    EMAILSVC["📧 Serviço de Email<br/>(Resend / SendGrid)<br/>Notificações automáticas"]
    CEPSVC["📮 Serviço de CEP<br/>(ViaCEP)<br/>Busca de endereços"]

    %% Conexões dos atores com o sistema
    EMP -->|"Agenda coletas<br/>Visualiza relatórios"| SISTEMA
    COOP -->|"Recebe solicitações<br/>Gerencia cooperados"| SISTEMA
    COOPERADO -->|"Executa coletas<br/>Registra materiais"| SISTEMA
    COORD -->|"Cria rotas<br/>Atribui tarefas"| SISTEMA
    ADMIN -->|"Gerencia usuários<br/>Configura sistema"| SISTEMA
    PF -->|"Gera/compra resíduos<br/>Acompanha coletas"| SISTEMA

    %% Conexões do sistema com externos
    SISTEMA -->|"Calcula rotas<br/>Geocodifica endereços"| MAPAS
    SISTEMA -->|"Salva fotos<br/>Armazena documentos"| ARMAZENA
    SISTEMA -->|"Valida tokens<br/>Controla acesso"| AUTENT
    SISTEMA -->|"Envia confirmações<br/>Recuperação de senha"| EMAILSVC
    SISTEMA -->|"Busca endereço<br/>por CEP"| CEPSVC
```

---

## 3.2 Nível 2: Diagrama de Contêiner (diagrama_conteiner)

O diagrama apresenta a arquitetura de software em alto nível do sistema Rota Verde, mostrando como as responsabilidades são distribuídas entre os contêineres e as tecnologias adotadas.

**Interfaces do Usuário:**
- Aplicação Web (React SPA) acessada via navegador.  
- Aplicativo Mobile (Flutter (Dart)) para dispositivos móveis.  
- Aplicação API: Núcleo da solução, implementado em Node.js + NestJS, expõe serviços via REST/HTTPS e concentra a lógica de negócio.

**Serviços e Integrações:**
- Banco de Dados: PostgreSQL com ORM Prisma para persistência.  
- Armazenamento de Evidências: Amazon S3 / Cloudflare R2 para fotos e documentos.  
- Serviço de Mapas: Google Maps / Mapbox para geolocalização e rotas.  
- Autenticação: Baseada em JWT + RBAC para controle de acesso seguro.

📍 **Origem da API de Mapas:**  
Foi utilizada a **Google Maps Platform**, com as APIs **Directions API** (rotas) e **Geocoding API** (endereços).  
A chave foi obtida via [Google Cloud Console – API Key Maps Platform](https://console.cloud.google.com/google/maps-apis).

```mermaid
graph TB
    subgraph USUARIO["👤 Usuários"]
        NAV["🌐 Navegador Web<br/>(Chrome, Edge, Firefox)"]
        CEL["📱 Dispositivo Móvel<br/>(Android 8+ / iOS 12+)"]
    end

    subgraph FRONTEND["🖥️ Camada de Apresentação"]
        WEBAPP["Aplicação Web<br/>(React + Vite + Tailwind)<br/><br/>Todas as funcionalidades<br/>Foco: gestão, relatórios, admin"]
        MOBILEAPP["Aplicativo Mobile<br/>(Flutter (Dart))<br/><br/>Todas as funcionalidades<br/>Foco: operação em campo"]
    end

    subgraph BACKEND_LAYER["⚙️ Camada de Negócio"]
        API_APP["Aplicação API<br/>(Node.js + NestJS)<br/><br/>Lógica de negócio,<br/>autenticação, rotas REST"]
        WEBSOCKET["Servidor WebSocket<br/>(Socket.io)<br/><br/>Chat em tempo real,<br/>notificações push"]
    end

    subgraph DADOS_LAYER["💾 Camada de Dados"]
        POSTGRES[("Banco de Dados<br/>PostgreSQL 16 + PostGIS<br/><br/>Usuários, coletas, rotas,<br/>materiais, relatórios")]
        REDIS_C[("Cache e Filas<br/>Redis 7<br/><br/>Sessões, reservas de slots,<br/>filas de processamento")]
    end

    subgraph SERVICOS["🔌 Serviços Externos"]
        S3["Armazenamento de Arquivos<br/>(S3 / Cloudflare R2)<br/><br/>Fotos, evidências, documentos"]
        MAPA_SVC["Serviço de Mapas<br/>(Google Maps / Leaflet)<br/><br/>Rotas e geocodificação"]
        EMAIL_SVC["Serviço de Email<br/>(Resend / SendGrid)<br/><br/>Emails transacionais"]
        CEP_SVC["Serviço de CEP<br/>(ViaCEP)<br/><br/>Busca de endereços"]
    end

    NAV -->|"HTTPS"| WEBAPP
    CEL -->|"HTTPS"| MOBILEAPP
    WEBAPP -->|"REST / HTTPS"| API_APP
    WEBAPP -->|"WebSocket"| WEBSOCKET
    MOBILEAPP -->|"REST / HTTPS"| API_APP
    MOBILEAPP -->|"WebSocket"| WEBSOCKET
    API_APP -->|"Prisma ORM"| POSTGRES
    API_APP -->|"Cache / Pub-Sub"| REDIS_C
    API_APP -->|"Upload de arquivos"| S3
    API_APP -->|"Geocodificação / Rotas"| MAPA_SVC
    API_APP -->|"Envio de emails"| EMAIL_SVC
    API_APP -->|"Busca por CEP"| CEP_SVC
    WEBSOCKET -->|"Pub/Sub"| REDIS_C
```

---

## 3.3 Nível 3: Componentes e Código (diagrama_componentes)

O contêiner **Aplicação API** é o núcleo da aplicação Rota Verde.  
Aqui são descritos seus componentes internos, a regra de negócio central e o modelo de código que implementa a arquitetura do sistema.

---

### ⚙️ Regras de Negócio
O processo de **coleta** inicia-se quando uma **empresa geradora** solicita o recolhimento de materiais recicláveis.  
A **cooperativa** recebe a solicitação, define a rota ideal (usando a API do Google Maps) e a atribui a um **cooperado**, responsável pela execução da coleta.  
Durante o processo:
- O cooperado atualiza o status via aplicativo mobile;  
- As evidências (fotos e comprovantes) são salvas em nuvem;  
- O sistema gera indicadores ESG (ambientais, sociais e de governança) para relatórios de sustentabilidade.  

Essas regras garantem **rastreabilidade, eficiência e transparência** em todo o fluxo logístico da coleta.

---

### 🧱 Componentes Principais

```mermaid
graph TB
    subgraph INTERFACES["🖥️ Interfaces do Usuário (acessam a mesma API)"]
        WEB_C["Aplicação Web (ReactJS)<br/>Todas as funcionalidades<br/>Foco: gestão, relatórios, visão geral"]
        MOB_C["Aplicativo Mobile (Flutter (Dart))<br/>Todas as funcionalidades<br/>Foco: operação em campo no dia a dia"]
    end

    subgraph API_COMPONENTES["⚙️ Aplicação API (Node.js + NestJS) — Componentes Internos"]
        subgraph CONTROLADORES["📥 Controladores (Recebem as requisições HTTP)"]
            AUTH_CTRL["Controlador de Autenticação<br/>Login, cadastro, recuperação de senha"]
            COLETA_CTRL["Controlador de Coletas<br/>Criar, editar, listar, agendar coletas"]
            AGENDA_CTRL["Controlador de Agendamento<br/>Slots de horário, reserva temporária"]
            NEGOC_CTRL["Controlador de Negociação<br/>Propostas, contra-propostas de preço"]
            ROTA_CTRL["Controlador de Rotas<br/>Criar rotas, atribuir a cooperados"]
            TRANSP_CTRL["Controlador de Transportadoras<br/>Orçamentos de frete, aceite"]
            RELAT_CTRL["Controlador de Relatórios<br/>Gerar relatórios ESG, exportar PDF/CSV"]
            CHAT_CTRL["Controlador de Chat<br/>Mensagens entre partes da coleta"]
            NOTIF_CTRL["Controlador de Notificações<br/>Alertas em tempo real"]
        end

        subgraph SERVICOS_INT["🧠 Serviços (Lógica de Negócio)"]
            AUTH_SVC["Serviço de Autenticação<br/>JWT, bcrypt, controle de acesso (RBAC)"]
            COLETA_SVC["Serviço de Coletas<br/>Regras de status, validações"]
            AGENDA_SVC["Serviço de Agendamento<br/>Reserva de slots, expiração 10min"]
            NEGOC_SVC["Serviço de Negociação<br/>Propostas, expiração automática 48h"]
            ROTA_SVC["Serviço de Rotas<br/>Otimização de percurso, atribuição"]
            RELAT_SVC["Serviço de Relatórios<br/>Cálculo automático de métricas ESG"]
            LOGIST_SVC["Serviço de Logística<br/>Check-in/out, GPS, divergências"]
        end
    end

    subgraph EXTERNOS_C["🔌 Componentes Externos"]
        PRISMA_C["Prisma ORM<br/>Acesso ao banco de dados"]
        EMAIL_COMP["Serviço de Email<br/>(Resend / SendGrid)<br/>Notificações automáticas"]
        MAPS_COMP["Serviço de Mapas<br/>(Google Maps / OSRM / Leaflet)<br/>Rotas e geocodificação"]
        S3_COMP["Armazenamento em Nuvem<br/>(S3 / Cloudflare R2)<br/>Fotos e documentos"]
        CEP_COMP["Serviço de CEP<br/>(ViaCEP)<br/>Busca de endereços"]
    end

    subgraph BANCO["💾 Banco de Dados"]
        PG_C[("PostgreSQL 16 + PostGIS<br/>Tabelas: usuarios, empresas, coletas,<br/>materiais, disponibilidades, negociacoes,<br/>rotas, relatorios_esg, mensagens")]
        REDIS_C[("Redis 7<br/>Cache de sessões, reservas<br/>de slots, filas de tarefas")]
    end

    %% Ambas interfaces acessam TODOS os controladores pela mesma API
    WEB_C -->|"REST / HTTPS + WebSocket"| AUTH_CTRL
    WEB_C -->|"REST / HTTPS + WebSocket"| COLETA_CTRL
    MOB_C -->|"REST / HTTPS + WebSocket"| AUTH_CTRL
    MOB_C -->|"REST / HTTPS + WebSocket"| COLETA_CTRL

    %% Controladores delegam para Serviços
    AUTH_CTRL --> AUTH_SVC
    COLETA_CTRL --> COLETA_SVC
    AGENDA_CTRL --> AGENDA_SVC
    NEGOC_CTRL --> NEGOC_SVC
    ROTA_CTRL --> ROTA_SVC
    TRANSP_CTRL --> LOGIST_SVC
    RELAT_CTRL --> RELAT_SVC
    CHAT_CTRL --> COLETA_SVC
    NOTIF_CTRL --> AUTH_SVC

    %% Serviços acessam componentes externos
    AUTH_SVC --> PRISMA_C
    AUTH_SVC --> EMAIL_COMP
    COLETA_SVC --> PRISMA_C
    COLETA_SVC --> S3_COMP
    AGENDA_SVC --> REDIS_C
    NEGOC_SVC --> PRISMA_C
    ROTA_SVC --> MAPS_COMP
    RELAT_SVC --> PRISMA_C
    LOGIST_SVC --> MAPS_COMP
    LOGIST_SVC --> S3_COMP

    %% Prisma acessa o banco
    PRISMA_C --> PG_C
```

> **📌 Sobre as Interfaces (Web e Mobile):**
>
> | Interface | Funcionalidades | Foco principal |
> |-----------|----------------|----------------|
> | **Web (React)** | Todas — cadastro, coletas, mapa, agendamento, negociação, relatórios, chat | Gestão, visão geral, relatórios, administração |
> | **Mobile (Flutter (Dart))** | Todas — as mesmas da Web | Operação em campo: check-in/out, rotas do dia, GPS, fotos |
>
> Ambas acessam **a mesma API** com os mesmos endpoints. A diferença é apenas de **foco de uso** (quem usa no escritório vs quem usa na rua), não de funcionalidade.

---

#### **API (Node.js + NestJS)**
Estruturada com base no padrão **Controlador-Serviço**, seguindo princípios RESTful:
- **Controladores:**  
  - `AutenticacaoControlador` – gerencia autenticação e login.  
  - `ColetaControlador` – cria, edita e exclui coletas.  
  - `RelatorioControlador` – gera relatórios ESG.  
- **Serviços:**  
  - `AutenticacaoServico` – implementa autenticação (JWT/OAuth).  
  - `ColetaServico` – contém lógica de negócio das coletas.  
  - `RelatorioServico` – manipula dados e estatísticas ambientais.

#### **Componentes Externos**
- **Prisma ORM:** persistência de dados no banco relacional.  
- **Componente de Email:** envio de notificações automáticas.  
- **SDK de Mapas (Google Maps):** rotas e geolocalização.  
- **Armazenamento S3/R2:** armazenamento de imagens e comprovantes.  

#### **Dados**
- **Banco de Dados PostgreSQL** – modelo relacional com tabelas `usuarios`, `coletas`, `materiais`, `rotas` e `relatorios`.

---

### 💻 Estrutura de Código — Nível 4: Diagrama ER (diagrama_ER)

O modelo de dados é implementado com **Prisma ORM** e segue a relação entre as principais entidades:

- **Usuário:** possui papéis (`empresa`, `cooperativa`, `cooperado`, `coordenador`, `administrador`).  
- **Coleta:** possui data, status e localização.  
- **Material:** armazena tipo, peso e categoria.  
- **Rota:** vincula cooperados e pontos de coleta.  
- **Relatório:** consolida métricas ESG.  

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
        enum papel "gerador | comprador | cooperado | coordenador | transportadora | admin"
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
        datetime criada_em "Data de criação"
    }

    COLETA {
        int id PK "Identificador único"
        int gerador_id FK "Quem disponibilizou (PF ou PJ)"
        int comprador_id FK "Quem comprou (PF ou PJ) - OPCIONAL"
        enum status "disponivel | negociando | agendada | em_transito | finalizada | cancelada"
        enum modelo_preco "fixo | negociavel"
        decimal preco_sugerido "Preço inicial"
        decimal preco_final "Preço acordado"
        string endereco_origem "Endereço de origem"
        enum tipo_logistica "retirada | entrega_gerador | terceirizada"
        datetime agendada_para "Data agendada"
        datetime finalizada_em "Data de finalização"
    }

    MATERIAL {
        int id PK "Identificador único"
        int coleta_id FK "Coleta associada"
        enum categoria "plastico | papel | papelao | vidro | metal | oleo | eletronico"
        string descricao "Descrição do material"
        decimal quantidade_estimada_kg "Peso estimado"
        decimal quantidade_real_kg "Peso real coletado"
        decimal preco_por_kg "Preço por quilo"
    }

    DISPONIBILIDADE {
        int id PK "Identificador único"
        int coleta_id FK "Coleta associada"
        date dia "Dia disponível"
        time hora_inicio "Horário de início"
        time hora_fim "Horário de fim"
        boolean reservado "Slot reservado"
        boolean confirmado "Reserva confirmada"
    }

    NEGOCIACAO {
        int id PK "Identificador único"
        int coleta_id FK "Coleta negociada"
        int proponente_id FK "Quem propôs (PF ou PJ)"
        decimal valor_proposto "Valor da proposta"
        enum status "pendente | aceita | recusada | expirada"
        datetime expira_em "Expira em 48h"
    }

    ROTA {
        int id PK "Identificador único"
        int cooperado_id FK "Cooperado responsável"
        int coordenador_id FK "Coordenador que criou"
        date data_rota "Data da rota"
        enum status "planejada | em_andamento | concluida"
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
    USUARIO ||--o{ ROTA : "executa como cooperado"
    EMPRESA |o--o{ RELATORIO_ESG : "gera relatório mensal (se PJ)"
    USUARIO |o--o{ RELATORIO_ESG : "gera relatório mensal (se PF)"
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

> As imagens PNG originais permanecem na pasta `docs/images/` como referência histórica.  
> Os diagramas Mermaid acima são a versão atualizada e em português dos mesmos.

| Diagrama | Arquivo Original | Versão Mermaid |
|----------|-----------------|----------------|
| Solução Geral | `images/solucao_geral.png` | Diagrama Geral da Solução (acima) |
| Contexto (Nível 1) | `images/diagrama_contexto.png` | Seção 3.1 |
| Contêiner (Nível 2) | `images/diagrama_conteiner.png` | Seção 3.2 |
| Componentes (Nível 3) | `images/diagrama_componentes.png` | Seção 3.3 |
| Entidade-Relacionamento (Nível 4) | `images/diagrama_ER.png` | Seção 3.3 (Diagrama ER) |
