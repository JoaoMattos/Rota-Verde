# 8 Diagramas de Processos — Rota Verde

> **Atenção — o processo de compra foi reescrito em 13/09/2026.**
> A descrição vigente está em [13-Processo-de-Compra-Vigente](13-Processo-de-Compra-Vigente.md),
> com diagrama em `docs/Processo de compras Rota-Verde.drawio`.
> Onde este documento divergir daquele, vale aquele.

> Documento com todos os fluxos de processos do sistema Rota Verde, incluindo funcionalidades atuais e futuras planejadas.

---

## Glossário de Atores

| Ator | Descrição |
|------|-----------|
| **Gerador** | Dono da coleta — pessoa física (PF) ou empresa (PJ) que possui resíduos recicláveis para vender/disponibilizar |
| **Comprador** | Pessoa física (PF) ou empresa (PJ) compradora de resíduos (cooperativa, recicladora, indústria ou pessoa interessada) |
| **Cooperado** | Trabalhador da cooperativa que executa coletas em campo |
| **Coordenador** | Gerente da cooperativa que organiza rotas e tarefas |
| **Transportadora** | Empresa terceirizada de coleta/entrega de resíduos |
| **Sistema** | Plataforma Rota Verde (backend + automações) |

> **Modelos de negócio suportados:** B2B (Empresa → Empresa), B2C (Empresa → Pessoa) e C2C (Pessoa → Pessoa). Uma pessoa física (CPF) pode ser gerador E comprador simultaneamente, sem vínculo com empresa.

---

## 1. Processo de Cadastro e Autenticação

```mermaid
flowchart TD
    A[Usuário acessa a plataforma] --> B{Possui conta?}
    B -->|Não| C[Clica em Cadastrar]
    B -->|Sim| D[Clica em Entrar]
    
    C --> E{Tipo de usuário?}
    E -->|Pessoa Física| F[Preenche: Nome, CPF, Email, Senha, CEP, Endereço]
    E -->|Empresa Geradora| G[Preenche: Razão Social, CNPJ, Email, Senha, CEP, Endereço]
    E -->|Cooperativa/Compradora| H[Preenche: Nome, CNPJ, Email, Senha, CEP, Endereço, Tipo de Material]
    E -->|Transportadora| I[Preenche: Nome, CNPJ, Email, Senha, Área de Atuação, Veículos]
    
    F --> J[Validação de dados + CEP via ViaCEP]
    G --> J
    H --> J
    I --> J
    
    J --> K{Dados válidos?}
    K -->|Não| L[Exibe erro específico]
    L --> C
    K -->|Sim| M[Cria conta + Geocodifica endereço]
    M --> N[Envia email de confirmação]
    N --> O[Conta ativa — Redireciona ao Workspace]
    
    D --> P[Informa Email + Senha]
    P --> Q{Credenciais válidas?}
    Q -->|Não| R[Exibe erro: Credenciais inválidas]
    R --> D
    Q -->|Sim| S[Gera token JWT + Inicia sessão]
    S --> T[Redireciona ao Workspace por role]
    
    T --> U{Sessão expirada? 8h}
    U -->|Sim| V[Força logout + Redireciona ao login]
    U -->|Não| W[Mantém sessão ativa]
```

---

## 2. Processo de Registro de Coleta (Gerador cadastra resíduos)

```mermaid
flowchart TD
    A[Gerador acessa Workspace] --> B[Clica em 'Cadastrar Resíduo']
    B --> C[Seleciona tipo de material]
    C --> D[Informa quantidade estimada em kg]
    D --> E[Adiciona fotos/evidências do material]
    E --> F[Informa observações]
    
    F --> G{Modelo de venda?}
    G -->|Preço Fixo| H[Sistema calcula preço baseado na tabela de materiais]
    G -->|Negociável| I[Gerador define preço inicial sugerido]
    I --> J[Habilita flag 'Aceita Contra-Proposta']
    
    H --> K[Define disponibilidade de entrega]
    J --> K
    
    K --> L{Tipo de disponibilidade?}
    L -->|Ponto de Retirada| M[Gerador marca endereço como ponto fixo de retirada]
    L -->|Entrega pelo Gerador| N[Gerador define dias e horários disponíveis para entregar]
    L -->|Ambos| O[Marca ponto de retirada + Define horários de entrega]
    
    N --> P[Interface estilo 'passagem aérea': calendário + slots de horário]
    O --> P
    M --> Q[Coleta publicada no marketplace]
    P --> Q
    
    Q --> R[Sistema notifica compradores da região]
    R --> S[Coleta aparece no mapa com status 'Disponível']
```

---

## 3. Processo de Agendamento (Estilo Passagem Aérea)

```mermaid
flowchart TD
    A[Comprador visualiza coleta disponível no mapa/lista] --> B[Clica em 'Ver Detalhes']
    B --> C[Visualiza: Material, Quantidade, Preço, Fotos, Localização]
    
    C --> D{Tipo de logística disponível?}
    D -->|Ponto de Retirada| E[Comprador agenda data/hora para buscar]
    D -->|Entrega pelo Gerador| F[Comprador seleciona slot disponível do Gerador]
    D -->|Solicitar Transportadora| G[Sistema lista transportadoras disponíveis na região]
    
    E --> H[Interface de calendário com slots livres]
    F --> H
    
    H --> I[Comprador seleciona dia + horário]
    I --> J{Slot ainda disponível?}
    J -->|Não| K[Exibe: Horário indisponível, escolha outro]
    K --> H
    J -->|Sim| L[Reserva temporária do slot por 10 min]
    
    G --> M[Transportadoras recebem proposta]
    M --> N[Transportadora aceita e informa preço do frete]
    N --> O[Comprador aprova frete]
    O --> L
    
    L --> P{Modelo de preço?}
    P -->|Preço Fixo| Q[Confirma agendamento + Gera ordem de coleta]
    P -->|Negociável| R[Vai para processo de negociação]
    
    Q --> S[Notifica Gerador: Coleta agendada para dia X às Yh]
    S --> T[Status muda para 'Agendada']
    T --> U[Aparece na rota do Cooperado/Transportadora]
```

---

## 4. Processo de Negociação de Preço

```mermaid
flowchart TD
    A[Comprador visualiza coleta com flag 'Negociável'] --> B[Vê preço sugerido pelo Gerador]
    B --> C{Aceita preço?}
    C -->|Sim| D[Confirma compra pelo preço sugerido]
    C -->|Não| E[Comprador envia contra-proposta]
    
    E --> F[Informa novo valor + justificativa opcional]
    F --> G[Sistema notifica Gerador: Nova proposta recebida]
    
    G --> H{Gerador avalia proposta}
    H -->|Aceita| I[Negociação fechada pelo valor da contra-proposta]
    H -->|Recusa| J[Gerador pode enviar contra-contra-proposta]
    H -->|Ignora por 48h| K[Proposta expira automaticamente]
    
    J --> L[Comprador recebe nova proposta]
    L --> M{Comprador avalia}
    M -->|Aceita| I
    M -->|Recusa| N[Negociação encerrada sem acordo]
    M -->|Nova proposta| E
    
    K --> N
    
    I --> O[Sistema gera ordem de compra com valor acordado]
    O --> P[Vai para processo de agendamento]
    
    D --> O
```

---

## 5. Processo de Logística (Entrega / Retirada / Terceirizada)

```mermaid
flowchart TD
    A[Ordem de coleta confirmada e agendada] --> B{Quem faz a logística?}
    
    B -->|Retirada pelo Comprador| C[Comprador envia próprio entregador]
    B -->|Entrega pelo Gerador| D[Gerador leva até endereço do Comprador]
    B -->|Transportadora Terceirizada| E[Transportadora designada executa]
    
    C --> F[Entregador do Comprador recebe rota no app]
    D --> G[Gerador recebe confirmação de endereço de entrega]
    E --> H[Transportadora recebe ordem + rota otimizada]
    
    F --> I[Check-in no local: GPS + Foto]
    G --> I
    H --> I
    
    I --> J[Confere material: tipo, quantidade, qualidade]
    J --> K{Material confere com o cadastro?}
    K -->|Sim| L[Registra coleta: peso real, fotos, assinatura digital]
    K -->|Não| M[Registra divergência + Notifica partes]
    M --> N{Divergência aceita?}
    N -->|Sim| L
    N -->|Não| O[Coleta cancelada/devolvida + Penalidade]
    
    L --> P[Check-out: Confirma saída do local]
    P --> Q[Status muda para 'Em Trânsito']
    Q --> R[Entrega no destino: Check-in final]
    R --> S[Comprador confirma recebimento]
    S --> T[Status muda para 'Finalizada']
    T --> U[Dispara processo de relatório ESG]
```

---

## 6. Processo de Finalização e Relatório ESG (Automático)

> Relatórios ESG funcionam tanto para empresas (PJ) quanto para pessoas físicas (PF) sem vínculo com empresa. Para PJ, o relatório é vinculado via `empresa_id`. Para PF, via `usuario_id`.

```mermaid
flowchart TD
    A[Coleta finalizada com sucesso] --> B[Sistema registra dados finais]
    B --> C[Calcula métricas automaticamente]
    
    C --> D[Peso real coletado em kg]
    C --> E[CO₂ evitado baseado no tipo de material]
    C --> F[Distância percorrida na rota]
    C --> G[Tempo total da operação]
    C --> H[Valor financeiro da transação]
    
    D --> I[Atualiza dashboard do Gerador]
    D --> J[Atualiza dashboard do Comprador]
    D --> K[Atualiza dashboard da Cooperativa]
    
    I --> L["Gerador vê: Total vendido, Receita, Impacto ambiental<br/>(PF ou PJ)"]
    J --> M["Comprador vê: Total comprado, Economia, Indicadores ESG<br/>(PF ou PJ)"]
    K --> N[Cooperativa vê: Produtividade, Rotas, Volume por cooperado]
    
    L --> O["Relatório mensal ESG gerado automaticamente<br/>(via empresa_id para PJ ou usuario_id para PF)"]
    M --> O
    N --> O
    
    O --> P[Exportável em PDF/CSV]
    O --> Q[Disponível para auditorias]
    O --> R[Alimenta selo 'Empresa Sustentável' ou 'Cidadão Sustentável']
```

---

## 7. Processo de Propostas para Transportadoras

```mermaid
flowchart TD
    A[Comprador ou Gerador solicita transporte terceirizado] --> B[Sistema identifica transportadoras na região]
    B --> C[Envia proposta com detalhes: origem, destino, material, peso, data]
    
    C --> D[Transportadoras recebem notificação]
    D --> E{Transportadora interessada?}
    E -->|Não| F[Ignora proposta]
    E -->|Sim| G[Transportadora envia orçamento: valor + prazo]
    
    G --> H[Solicitante recebe orçamentos]
    H --> I{Múltiplos orçamentos?}
    I -->|Sim| J[Compara preços e avaliações das transportadoras]
    I -->|Não| K[Avalia único orçamento]
    
    J --> L{Aceita algum?}
    K --> L
    L -->|Sim| M[Confirma transportadora + Gera ordem de transporte]
    L -->|Não| N[Pode solicitar novos orçamentos ou cancelar]
    
    M --> O[Transportadora recebe confirmação]
    O --> P[Integra na rota do motorista]
    P --> Q[Segue processo de logística normal]
```

---

## 8. Diagrama Geral — Todos os Processos Integrados

> **Web e Mobile acessam a mesma API** com as mesmas funcionalidades. A diferença é apenas de foco de uso: Web para gestão/relatórios/administração, Mobile para operação em campo no dia a dia.
>
> **PF (Pessoa Física)** pode ser gerador E comprador simultaneamente, sem vínculo com empresa (modelos B2C e C2C).

```mermaid
flowchart TD
    %% ENTRADA
    START["Usuário acessa Rota Verde<br/>(Web ou Mobile — mesmas funcionalidades)"] --> AUTH{Autenticado?}
    AUTH -->|Não| CADASTRO[1. Cadastro / Login]
    AUTH -->|Sim| WORKSPACE[Workspace por Role]
    CADASTRO --> WORKSPACE
    
    %% WORKSPACE POR ROLE
    WORKSPACE --> ROLE{Qual role?}
    ROLE -->|"Gerador (PF ou PJ)"| GER_DASH[Dashboard Gerador]
    ROLE -->|"Comprador (PF ou PJ)"| COMP_DASH[Dashboard Comprador]
    ROLE -->|Cooperado| COOP_DASH[Dashboard Cooperado]
    ROLE -->|Transportadora| TRANS_DASH[Dashboard Transportadora]
    ROLE -->|Coordenador| COORD_DASH[Dashboard Coordenador]
    
    %% FLUXO DO GERADOR
    GER_DASH --> REG_COL[2. Registrar Coleta]
    REG_COL --> DEF_PRECO{Preço Fixo ou Negociável?}
    DEF_PRECO -->|Fixo| PUBLICA[Publica no Marketplace]
    DEF_PRECO -->|Negociável| PUBLICA
    REG_COL --> DEF_DISP[Define Disponibilidade: Dias/Horários/Ponto Retirada]
    DEF_DISP --> PUBLICA
    
    %% FLUXO DO COMPRADOR (PF ou PJ)
    COMP_DASH --> BUSCA[Busca coletas no mapa/lista]
    BUSCA --> DETALHES[Visualiza detalhes da coleta]
    DETALHES --> NEGOC{Negociável?}
    NEGOC -->|Sim| PROPOSTA[4. Processo de Negociação]
    NEGOC -->|Não| AGENDA[3. Agendamento - Seleciona slot]
    PROPOSTA --> ACORDO{Acordo?}
    ACORDO -->|Sim| AGENDA
    ACORDO -->|Não| BUSCA
    
    %% AGENDAMENTO
    AGENDA --> LOGISTICA{Quem transporta?}
    LOGISTICA -->|Comprador busca| ROTA_COMP[Rota para entregador do Comprador]
    LOGISTICA -->|Gerador entrega| ROTA_GER[Gerador recebe endereço]
    LOGISTICA -->|Terceirizada| PROP_TRANS[7. Proposta para Transportadoras]
    PROP_TRANS --> ROTA_TRANS[Transportadora recebe rota]
    
    %% EXECUÇÃO
    ROTA_COMP --> EXECUCAO[5. Execução da Coleta]
    ROTA_GER --> EXECUCAO
    ROTA_TRANS --> EXECUCAO
    
    EXECUCAO --> CHECKIN[Check-in: GPS + Foto]
    CHECKIN --> CONFERE[Confere material]
    CONFERE --> CHECKOUT[Check-out + Em Trânsito]
    CHECKOUT --> ENTREGA[Entrega no destino]
    ENTREGA --> CONFIRMA[Comprador confirma recebimento]
    
    %% FINALIZAÇÃO
    CONFIRMA --> FINALIZA[Coleta Finalizada]
    FINALIZA --> RELATORIO["6. Relatório ESG Automático<br/>(PJ via empresa_id ou PF via usuario_id)"]
    RELATORIO --> DASH_UPDATE[Atualiza Dashboards de todos]
    
    %% COOPERADO/COORDENADOR
    COOP_DASH --> VER_ROTAS[Visualiza rotas atribuídas]
    VER_ROTAS --> EXECUCAO
    COORD_DASH --> GERENCIA[Gerencia cooperados + Atribui rotas]
    GERENCIA --> VER_ROTAS
    
    %% TRANSPORTADORA
    TRANS_DASH --> VER_PROPOSTAS[Visualiza propostas recebidas]
    VER_PROPOSTAS --> PROP_TRANS
```

---

## 9. Modelo de Banco de Dados Sugerido (Entidades Principais)

> **Modelos de negócio:** B2B, B2C e C2C. O campo `empresa_id` no USUARIO é **sempre opcional** (pode ser nulo). PF pode ser gerador E comprador sem empresa.

```mermaid
erDiagram
    USUARIO {
        int id PK
        string nome_completo
        string email UK
        string senha_hash
        string cpf UK
        string cnpj UK
        string telefone
        string endereco
        string cep
        string numero
        float latitude
        float longitude
        enum role "gerador|comprador|cooperado|coordenador|transportadora|admin"
        int empresa_id FK "OPCIONAL - nulo para PF sem empresa"
        datetime criado_em
        datetime atualizado_em
        boolean ativo
    }
    
    EMPRESA {
        int id PK
        string razao_social
        string cnpj UK
        string endereco
        float latitude
        float longitude
        enum tipo "geradora|cooperativa|compradora|transportadora"
        string certificados
        datetime criada_em
    }
    
    COLETA {
        int id PK
        int gerador_id FK "PF ou PJ"
        int comprador_id FK "PF ou PJ - OPCIONAL"
        int transportadora_id FK
        enum status "disponivel|negociando|agendada|em_transito|finalizada|cancelada"
        enum modelo_preco "fixo|negociavel"
        decimal preco_sugerido
        decimal preco_final
        string endereco_origem
        float lat_origem
        float lng_origem
        string endereco_destino
        float lat_destino
        float lng_destino
        enum tipo_logistica "retirada|entrega_gerador|terceirizada"
        text observacoes
        datetime criada_em
        datetime agendada_para
        datetime finalizada_em
    }
    
    MATERIAL {
        int id PK
        int coleta_id FK
        string tipo
        decimal quantidade_estimada_kg
        decimal quantidade_real_kg
        decimal preco_por_kg
        string fotos
    }
    
    DISPONIBILIDADE {
        int id PK
        int coleta_id FK
        date dia
        time hora_inicio
        time hora_fim
        boolean reservado
        int reservado_por FK
        datetime reservado_em
    }
    
    NEGOCIACAO {
        int id PK
        int coleta_id FK
        int proponente_id FK "PF ou PJ"
        decimal valor_proposto
        text justificativa
        enum status "pendente|aceita|recusada|expirada"
        datetime criada_em
        datetime expira_em
    }
    
    PROPOSTA_TRANSPORTE {
        int id PK
        int coleta_id FK
        int transportadora_id FK
        decimal valor_frete
        string prazo_estimado
        enum status "pendente|aceita|recusada"
        datetime criada_em
    }
    
    ROTA {
        int id PK
        int cooperado_id FK
        int coordenador_id FK
        date data_rota
        enum status "planejada|em_andamento|concluida"
        float distancia_total_km
        text pontos_ordenados
    }
    
    ROTA_COLETA {
        int id PK
        int rota_id FK
        int coleta_id FK
        int ordem
        datetime checkin_em
        datetime checkout_em
        string foto_checkin
        string foto_checkout
        float lat_checkin
        float lng_checkin
    }
    
    RELATORIO_ESG {
        int id PK
        int empresa_id FK "OPCIONAL - nulo para PF"
        int usuario_id FK "OPCIONAL - para PF sem empresa"
        int mes
        int ano
        decimal total_kg_coletado
        decimal co2_evitado_kg
        decimal distancia_total_km
        int total_coletas
        decimal receita_total
        datetime gerado_em
    }
    
    NOTIFICACAO {
        int id PK
        int usuario_id FK
        string tipo
        string mensagem
        boolean lida
        datetime criada_em
    }
    
    MENSAGEM {
        int id PK
        int coleta_id FK
        int remetente_id FK
        text texto
        datetime enviada_em
    }
    
    AVALIACAO {
        int id PK
        int coleta_id FK
        int avaliador_id FK
        int avaliado_id FK
        int nota
        text comentario
        datetime criada_em
    }

    USUARIO ||--o{ COLETA : "gera (PF ou PJ)"
    USUARIO ||--o{ COLETA : "compra (PF ou PJ)"
    EMPRESA |o--o{ USUARIO : "vínculo opcional"
    COLETA ||--o{ MATERIAL : "contém"
    COLETA ||--o{ DISPONIBILIDADE : "tem_slots"
    COLETA ||--o{ NEGOCIACAO : "recebe_propostas"
    COLETA ||--o{ PROPOSTA_TRANSPORTE : "solicita_frete"
    COLETA ||--o{ MENSAGEM : "possui_chat"
    ROTA ||--o{ ROTA_COLETA : "inclui"
    EMPRESA |o--o{ RELATORIO_ESG : "gera_relatorio (se PJ)"
    USUARIO |o--o{ RELATORIO_ESG : "gera_relatorio (se PF)"
    COLETA ||--o{ AVALIACAO : "recebe_avaliacao"
    USUARIO ||--o{ NOTIFICACAO : "recebe"
```

---

## 10. Rotas de API Sugeridas para Desenvolvimento

### APIs Internas (Backend Rota Verde)

| Rota da API | O que faz | Prioridade |
|-------------|-----------|------------|
| `POST /autenticacao/cadastrar` | Cadastra um novo usuário no sistema | Alta |
| `POST /autenticacao/entrar` | Faz login e retorna token de acesso | Alta |
| `POST /autenticacao/esqueci-senha` | Envia código de recuperação por email | Média |
| `GET /coletas` | Lista coletas disponíveis (com filtros por região, material, status) | Alta |
| `POST /coletas` | Cria uma nova coleta de resíduos | Alta |
| `PATCH /coletas/:id/status` | Atualiza o status da coleta (ex: disponível → agendada) | Alta |
| `GET /coletas/:id/disponibilidade` | Mostra os horários livres para agendamento | Alta |
| `POST /coletas/:id/agendar` | Reserva um horário de agendamento (slot) | Alta |
| `POST /coletas/:id/negociar` | Envia uma proposta de preço ao gerador | Alta |
| `PATCH /negociacoes/:id` | Aceita ou recusa uma proposta de preço | Alta |
| `POST /coletas/:id/proposta-transporte` | Solicita orçamento de transportadora | Média |
| `PATCH /propostas-transporte/:id` | Aceita ou recusa orçamento de frete | Média |
| `POST /coletas/:id/entrada` | Registra chegada no local (GPS + foto) | Alta |
| `POST /coletas/:id/saida` | Registra saída do local com material | Alta |
| `POST /coletas/:id/confirmar-recebimento` | Comprador confirma que recebeu o material | Alta |
| `GET /relatorios/esg` | Gera relatório ESG mensal (PJ via empresa_id ou PF via usuario_id) | Média |
| `GET /relatorios/esg/exportar` | Exporta relatório em PDF ou planilha CSV | Média |
| `GET /rotas` | Lista as rotas atribuídas ao cooperado | Alta |
| `POST /rotas` | Cria uma rota otimizada para o cooperado | Média |
| `GET /notificacoes` | Lista as notificações do usuário | Média |
| `POST /mensagens` | Envia mensagem no chat da coleta | Média |
| `POST /avaliacoes` | Avalia a coleta finalizada (nota + comentário) | Baixa |

### Serviços Externos (APIs de terceiros)

| Serviço | Para que serve | Prioridade |
|---------|---------------|------------|
| Nominatim / Google Geocodificação | Transforma endereço em coordenadas (latitude/longitude) | Alta |
| Google Direções / OSRM | Calcula a melhor rota entre pontos de coleta | Média |
| ViaCEP | Busca endereço completo a partir do CEP | Alta |
| AWS S3 / Cloudflare R2 | Armazena fotos e documentos enviados pelos usuários | Alta |
| SendGrid / Resend | Envia emails automáticos (confirmação, recuperação de senha) | Média |
| WebSocket (Socket.io) | Envia notificações em tempo real para o navegador/app | Média |

---

## 11. Fluxo de Estados da Coleta

```mermaid
stateDiagram-v2
    [*] --> Disponivel: Gerador publica coleta
    Disponivel --> Negociando: Comprador envia proposta
    Negociando --> Disponivel: Negociação falha
    Negociando --> Agendada: Acordo fechado + Slot reservado
    Disponivel --> Agendada: Compra direta (preço fixo) + Slot reservado
    Agendada --> EmTransito: Check-in realizado
    EmTransito --> Finalizada: Comprador confirma recebimento
    EmTransito --> Divergencia: Material não confere
    Divergencia --> Finalizada: Divergência resolvida
    Divergencia --> Cancelada: Partes não concordam
    Agendada --> Cancelada: Cancelamento por qualquer parte
    Disponivel --> Expirada: Sem interesse após 30 dias
```

---

## Observações Finais

- Todos os diagramas acima representam o **fluxo completo planejado** para o Rota Verde
- O sistema suporta **3 modelos de negócio**: B2B (Empresa → Empresa), B2C (Empresa → Pessoa) e C2C (Pessoa → Pessoa)
- Uma **pessoa física (PF)** pode ser gerador E comprador simultaneamente, sem vínculo com empresa
- O **aplicativo mobile** e a **versão web** acessam a **mesma API** com as mesmas funcionalidades. A diferença é apenas de foco de uso (Web para gestão/relatórios, Mobile para operação em campo)
- **Relatórios ESG** funcionam tanto para empresas (PJ) quanto para pessoas físicas (PF) sem empresa
- O sistema atual (protótipo em `index.html`) implementa apenas uma fração desses processos
- A ordem sugerida de desenvolvimento é: Cadastro → Registro de Coleta → Agendamento → Logística → Negociação → Relatórios → Transportadora
- O banco de dados sugerido já contempla todas as tabelas necessárias para o sistema completo
- Os diagramas podem ser visualizados em qualquer editor que suporte Mermaid (GitHub, VS Code com extensão Mermaid, etc.)
