# 9 Arquitetura Recomendada — Rota Verde

> Documento de analise da situacao atual e recomendacao de arquitetura para evolucao do sistema Rota Verde, desde o prototipo monolitico ate uma aplicacao de producao escalavel.

---

## Indice

1. [Analise da Situacao Atual](#1-analise-da-situacao-atual)
2. [Arquitetura Recomendada](#2-arquitetura-recomendada)
3. [Stack Tecnologica Recomendada](#3-stack-tecnologica-recomendada)
4. [Estrutura de Pastas Sugerida](#4-estrutura-de-pastas-sugerida)
5. [Diagramas de Arquitetura](#5-diagramas-de-arquitetura)
6. [Plano de Migracao](#6-plano-de-migracao)
7. [Consideracoes de Escalabilidade](#7-consideracoes-de-escalabilidade)
8. [Seguranca e LGPD](#8-seguranca-e-lgpd)

---

## 1 Analise da Situacao Atual

### 1.1 O que existe hoje

O Rota Verde encontra-se em estagio de **prototipo funcional (MVP)**, concentrado em um unico arquivo `index.html` com aproximadamente 3.000+ linhas que contem:

| Aspecto | Estado Atual |
|---------|-------------|
| **Frontend** | React 18 carregado via CDN (UMD), Babel standalone para JSX no browser, Tailwind CSS via CDN |
| **Backend** | Inexistente — toda logica de negocio roda no cliente via objeto `fakeApi` |
| **Banco de Dados** | Objeto JavaScript em memoria (`mockDatabase`) com dados hardcoded |
| **Autenticacao** | Simulada — token fake, sem criptografia real de senhas |
| **Mapa** | Leaflet.js com Nominatim para geocodificacao |
| **Testes** | Testes de preservacao baseados em regex sobre o HTML (verificam estrutura do codigo, nao comportamento) |
| **Deploy** | Arquivo estatico — basta abrir no navegador |
| **SQL** | Templates vazios de SQL Server (nao utilizados na aplicacao) |

### 1.2 Funcionalidades implementadas no prototipo

- Login e cadastro simulados (Pessoa Fisica e Empresa)
- Dashboard diferenciado por role (Empresa, Coordenador, Cooperado, Pessoa Fisica)
- Listagem e criacao de coletas com materiais
- Mapa interativo com marcadores de coletas pendentes
- Sistema de notificacoes (mock)
- Chat basico entre partes (mock)
- Recuperacao de senha por codigo (mock, codigo no console)
- Perfis com documentos e certificados
- Validacao de senha com regras visuais

### 1.3 Gaps criticos para producao

| Gap | Impacto | Prioridade |
|-----|---------|-----------|
| Sem backend real | Dados perdidos ao recarregar pagina | Critica |
| Sem banco de dados | Nenhuma persistencia | Critica |
| Sem autenticacao real | Zero seguranca | Critica |
| Sem HTTPS/TLS | Dados trafegam em texto plano | Critica |
| Sem LGPD compliance | Risco legal | Alta |
| Sem sistema de agendamento | Feature core ausente | Alta |
| Sem marketplace/negociacao | Feature core ausente | Alta |
| Sem logistica real | Feature core ausente | Alta |
| Sem upload de arquivos | Evidencias nao persistem | Alta |
| Sem notificacoes real-time | UX degradada | Media |
| Sem relatorios ESG reais | Feature de valor ausente | Media |
| Sem testes automatizados reais | Risco de regressao | Media |

### 1.4 Pontos positivos do prototipo

- **Validacao de conceito**: O prototipo demonstra claramente o fluxo do usuario e valida a proposta de valor
- **Design de UI**: Interface bem construida com Tailwind, responsiva e com boa UX
- **Modelo de dados**: O `mockDatabase` ja reflete uma estrutura relacional coerente que pode ser migrada
- **Documentacao rica**: Diagramas C4, fluxos de processo, modelo ER e APIs ja estao documentados
- **Roles bem definidos**: A separacao por perfis (Gerador, Comprador, Cooperado, Coordenador, Transportadora, Admin) ja esta clara

---

## 2 Arquitetura Recomendada

### 2.1 Padrao Arquitetural: Monolito Modular

**Recomendacao: Monolito Modular (Modular Monolith) com NestJS**

Para um projeto em estagio inicial como o Rota Verde, a escolha entre microservicos e monolito modular e decisiva. A tabela abaixo compara as tres opcoes consideradas:


| Criterio | Monolito Tradicional | Monolito Modular | Microservicos |
|----------|---------------------|-----------------|---------------|
| Complexidade inicial | Baixa | Media | Alta |
| Velocidade de desenvolvimento | Alta | Alta | Baixa |
| Custo de infraestrutura | Baixo | Baixo | Alto |
| Separacao de dominios | Fraca | Forte | Forte |
| Facilidade de teste | Media | Alta | Alta |
| Migracao futura | Dificil | Facil para microservicos | Ja e microservicos |
| Tamanho de equipe necessario | 1-3 devs | 2-5 devs | 5+ devs |
| Deploy | Simples | Simples | Complexo (orquestracao) |

**Por que Monolito Modular?**

1. **Estagio do projeto**: O Rota Verde esta no inicio. Microservicos adicionariam complexidade operacional (Docker, Kubernetes, service mesh, observabilidade distribuida) sem beneficio proporcional para uma equipe pequena.

2. **NestJS e naturalmente modular**: O framework ja organiza o codigo em modulos (`@Module`), o que facilita a separacao de dominios sem a sobrecarga de servicos distribuidos. Cada modulo pode ter seus proprios controllers, services, repositories e DTOs.

3. **Caminho de migracao claro**: Se no futuro o sistema precisar escalar modulos independentemente (ex: o modulo de Chat precisa de mais recursos que o de Relatorios), basta extrair o modulo NestJS para um servico independente. A interface ja estara definida.

4. **Custo operacional**: Um unico deploy, um unico banco de dados, um unico pipeline de CI/CD. Isso reduz drasticamente o custo de infraestrutura e a complexidade operacional.

5. **Consistencia de dados**: Transacoes que envolvem multiplas entidades (ex: criar coleta + reservar slot + notificar comprador) sao triviais em um monolito e complexas em microservicos (sagas, compensacoes).

### 2.2 Principios Arquiteturais

- **Separacao por dominio (Domain-Driven Design leve)**: Cada modulo NestJS representa um bounded context
- **Dependency Inversion**: Services dependem de interfaces, nao de implementacoes concretas
- **Single Responsibility**: Cada modulo tem uma responsabilidade clara
- **API-First**: Contratos de API definidos antes da implementacao
- **Event-Driven internamente**: Usar o EventEmitter do NestJS para comunicacao entre modulos desacoplados
- **Repository Pattern**: Abstrair o acesso a dados via Prisma em repositories dedicados

---

## 3 Stack Tecnologica Recomendada

### 3.1 Frontend

| Tecnologia | Funcao | Justificativa |
|-----------|--------|---------------|
| **React 18+** | Framework UI | Restricao arquitetural do projeto. Ecossistema maduro, grande comunidade |
| **Vite** | Build tool | Rapido em dev (HMR instantaneo), build otimizado para producao. Superior ao CRA (descontinuado) |
| **TypeScript** | Tipagem | Previne bugs em tempo de compilacao, melhora DX com autocompletar, essencial para projetos medios/grandes |
| **Tailwind CSS 3+** | Estilizacao | Ja usado no prototipo, produtivo, responsivo por padrao |
| **React Router v6** | Roteamento | Padrao de mercado para SPAs React |
| **TanStack Query (React Query)** | Gerenciamento de estado servidor | Cache inteligente, revalidacao automatica, loading/error states. Evita Redux para dados do servidor |
| **Zustand** | Estado global cliente | Leve, simples, sem boilerplate. Para estado puramente do cliente (tema, sidebar, filtros) |
| **React Hook Form + Zod** | Formularios e validacao | Performatico (sem re-renders desnecessarios), validacao com schema tipado |
| **Leaflet + React Leaflet** | Mapas | Ja usado no prototipo, open-source, sem custo de API |
| **Socket.io Client** | Real-time | Notificacoes e chat em tempo real |
| **date-fns** | Manipulacao de datas | Leve, tree-shakeable, imutavel |

**Alternativa considerada para mapas**: Mapbox GL JS oferece melhor performance com muitos marcadores e estilizacao avancada, mas tem custo apos tier gratuito. Recomenda-se iniciar com Leaflet e migrar se necessario.

### 3.2 Backend

| Tecnologia | Funcao | Justificativa |
|-----------|--------|---------------|
| **Node.js 20 LTS** | Runtime | Restricao arquitetural. LTS garante suporte de longo prazo |
| **NestJS 10+** | Framework | Restricao arquitetural. Arquitetura modular, DI nativa, decorators, excelente para APIs REST |
| **TypeScript** | Tipagem | Consistencia com frontend, seguranca de tipos end-to-end |
| **Prisma ORM** | Acesso a dados | Restricao arquitetural. Type-safe, migrations automaticas, studio para debug |
| **Passport.js + JWT** | Autenticacao | Integracao nativa com NestJS via `@nestjs/passport`, suporte a multiplas estrategias |
| **CASL** | Autorizacao (RBAC/ABAC) | Biblioteca isomorfica para permissoes granulares por role. Integra bem com NestJS |
| **Socket.io** | WebSockets | Chat e notificacoes em tempo real. `@nestjs/websockets` oferece integracao nativa |
| **Bull + Redis** | Filas de trabalho | Processamento assincrono: emails, relatorios ESG, otimizacao de rotas |
| **Multer + S3** | Upload de arquivos | `@nestjs/platform-express` com Multer para upload, S3/R2 para armazenamento |
| **class-validator + class-transformer** | Validacao de DTOs | Padrao NestJS para validacao de entrada com decorators |
| **Swagger/OpenAPI** | Documentacao de API | `@nestjs/swagger` gera documentacao automatica a partir dos decorators |
| **Winston** | Logging | Logging estruturado com niveis, transports para arquivo e servicos externos |

### 3.3 Banco de Dados

| Tecnologia | Funcao | Justificativa |
|-----------|--------|---------------|
| **PostgreSQL 16** | Banco principal | Restricao arquitetural. Robusto, suporte a JSON, PostGIS para geoespacial, ACID compliant |
| **PostGIS** | Extensao geoespacial | Queries espaciais nativas (distancia, raio, rotas). Essencial para o mapa e logistica |
| **Redis 7** | Cache e filas | Cache de sessoes, rate limiting, filas do Bull, pub/sub para real-time |

**Por que nao MongoDB?** O modelo de dados do Rota Verde e altamente relacional (usuarios pertencem a empresas, coletas tem materiais, slots, negociacoes, rotas). PostgreSQL com Prisma oferece integridade referencial, transacoes ACID e queries complexas que seriam dificeis em um banco de documentos.

### 3.4 Infraestrutura e DevOps

| Tecnologia | Funcao | Justificativa |
|-----------|--------|---------------|
| **Docker + Docker Compose** | Containerizacao | Ambiente consistente entre dev e producao |
| **GitHub Actions** | CI/CD | Pipeline automatizado: lint, test, build, deploy |
| **Railway ou Render** | Deploy inicial | PaaS simples para MVP, sem gerenciar servidores. Migrar para AWS/GCP quando escalar |
| **Vercel** | Deploy frontend | Otimizado para React/Next.js, CDN global, preview deploys |
| **AWS S3 / Cloudflare R2** | Storage de arquivos | Fotos, evidencias, documentos. R2 e mais barato (sem egress fees) |
| **Resend ou SendGrid** | Email transacional | Confirmacao de conta, recuperacao de senha, notificacoes |
| **Sentry** | Monitoramento de erros | Tracking de erros em producao com contexto (frontend e backend) |
| **OpenTelemetry + Grafana** | Observabilidade | Metricas, traces e logs centralizados (fase posterior) |

### 3.5 Testes

| Tecnologia | Funcao | Justificativa |
|-----------|--------|---------------|
| **Jest** | Testes unitarios e integracao | Padrao NestJS, rapido, boa DX |
| **Supertest** | Testes de API (e2e) | Testa endpoints HTTP sem subir servidor |
| **Testing Library** | Testes de componentes React | Testa comportamento do usuario, nao implementacao |
| **Cypress ou Playwright** | Testes E2E | Fluxos completos no navegador. Playwright e mais rapido e estavel |
| **Faker.js** | Dados de teste | Gera dados realistas para testes |

### 3.6 Mobile

| Tecnologia | Funcao | Justificativa |
|-----------|--------|---------------|
| **Flutter 3+** | Framework mobile | Performance nativa, hot reload, widgets customizaveis, e uma unica base de codigo Dart para Android e iOS. Comunidade crescente e suporte do Google |
| **Dart** | Linguagem | Linguagem otimizada para UI, compilacao AOT para performance nativa, tipagem forte |
| **Provider / Riverpod** | Gerenciamento de estado | Solucao recomendada pelo Flutter, reativa e escalavel |
| **Dio** | Cliente HTTP | Cliente HTTP robusto para Dart, com interceptors, cancelamento e retry |
| **Flutter Map / Google Maps Flutter** | Mapas | Integracao nativa com mapas para operacao em campo |
| **Socket.io Client (Dart)** | Real-time | Notificacoes e chat em tempo real no app mobile |
| **flutter_secure_storage** | Armazenamento seguro | Armazenamento seguro de tokens JWT no dispositivo |

> **Nota**: O aplicativo mobile sera desenvolvido em um repositorio separado com Flutter, consumindo a mesma API REST do backend NestJS. Isso permite ciclos de release independentes para Web e Mobile.

---

## 4 Estrutura de Pastas Sugerida

### 4.1 Monorepo com Workspaces

Recomenda-se um **monorepo** usando npm/pnpm workspaces para compartilhar tipos e configuracoes entre frontend e backend.

```
rota-verde/
├── .github/
│   └── workflows/
│       ├── ci.yml                    # Pipeline CI: lint, test, build
│       └── deploy.yml                # Pipeline CD: deploy staging/producao
├── docker-compose.yml                # PostgreSQL, Redis, app (dev)
├── docker-compose.prod.yml           # Producao
├── package.json                      # Workspace root
├── pnpm-workspace.yaml               # Definicao de workspaces
├── tsconfig.base.json                # Config TypeScript compartilhada
├── .env.example                      # Variaveis de ambiente (template)
├── .gitignore
├── README.md
│
├── packages/
│   └── shared/                       # Tipos e utilitarios compartilhados
│       ├── src/
│       │   ├── types/                # Interfaces compartilhadas (User, Coleta, etc.)
│       │   │   ├── user.types.ts
│       │   │   ├── coleta.types.ts
│       │   │   ├── material.types.ts
│       │   │   └── index.ts
│       │   ├── enums/                # Enums compartilhados (Role, Status, etc.)
│       │   │   ├── role.enum.ts
│       │   │   ├── coleta-status.enum.ts
│       │   │   └── index.ts
│       │   ├── constants/            # Constantes (materiais, precos base)
│       │   └── validators/           # Schemas Zod compartilhados
│       ├── package.json
│       └── tsconfig.json
│
├── apps/
│   ├── api/                          # Backend NestJS
│   │   ├── src/
│   │   │   ├── main.ts               # Bootstrap da aplicacao
│   │   │   ├── app.module.ts          # Modulo raiz
│   │   │   │
│   │   │   ├── common/               # Utilitarios transversais
│   │   │   │   ├── decorators/        # Decorators customizados (@Roles, @CurrentUser)
│   │   │   │   ├── filters/           # Exception filters (HttpException, Prisma)
│   │   │   │   ├── guards/            # Auth guard, Roles guard
│   │   │   │   ├── interceptors/      # Logging, Transform, Timeout
│   │   │   │   ├── pipes/             # Validation pipe global
│   │   │   │   └── middleware/         # CORS, Rate limiting, Helmet
│   │   │   │
│   │   │   ├── modules/
│   │   │   │   ├── auth/              # Autenticacao e autorizacao
│   │   │   │   │   ├── auth.module.ts
│   │   │   │   │   ├── auth.controller.ts
│   │   │   │   │   ├── auth.service.ts
│   │   │   │   │   ├── strategies/    # JWT, Local strategies
│   │   │   │   │   ├── guards/        # JWT guard, Roles guard
│   │   │   │   │   └── dto/           # LoginDto, RegisterDto
│   │   │   │   │
│   │   │   │   ├── users/             # Gestao de usuarios
│   │   │   │   │   ├── users.module.ts
│   │   │   │   │   ├── users.controller.ts
│   │   │   │   │   ├── users.service.ts
│   │   │   │   │   ├── users.repository.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── empresas/          # Gestao de empresas/cooperativas
│   │   │   │   │   ├── empresas.module.ts
│   │   │   │   │   ├── empresas.controller.ts
│   │   │   │   │   ├── empresas.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── coletas/           # Core: gestao de coletas
│   │   │   │   │   ├── coletas.module.ts
│   │   │   │   │   ├── coletas.controller.ts
│   │   │   │   │   ├── coletas.service.ts
│   │   │   │   │   ├── coletas.repository.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── materiais/         # Tipos e precos de materiais
│   │   │   │   │   ├── materiais.module.ts
│   │   │   │   │   ├── materiais.controller.ts
│   │   │   │   │   ├── materiais.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── agendamento/       # Slots de horario (estilo passagem aerea)
│   │   │   │   │   ├── agendamento.module.ts
│   │   │   │   │   ├── agendamento.controller.ts
│   │   │   │   │   ├── agendamento.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── negociacao/        # Propostas e contra-propostas
│   │   │   │   │   ├── negociacao.module.ts
│   │   │   │   │   ├── negociacao.controller.ts
│   │   │   │   │   ├── negociacao.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── logistica/         # Rotas, check-in/out, transporte
│   │   │   │   │   ├── logistica.module.ts
│   │   │   │   │   ├── logistica.controller.ts
│   │   │   │   │   ├── logistica.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── transportadoras/   # Propostas para transportadoras
│   │   │   │   │   ├── transportadoras.module.ts
│   │   │   │   │   ├── transportadoras.controller.ts
│   │   │   │   │   ├── transportadoras.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── chat/              # Mensagens entre partes
│   │   │   │   │   ├── chat.module.ts
│   │   │   │   │   ├── chat.gateway.ts    # WebSocket gateway
│   │   │   │   │   ├── chat.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── notificacoes/      # Notificacoes push e in-app
│   │   │   │   │   ├── notificacoes.module.ts
│   │   │   │   │   ├── notificacoes.gateway.ts
│   │   │   │   │   ├── notificacoes.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── relatorios/        # Relatorios ESG
│   │   │   │   │   ├── relatorios.module.ts
│   │   │   │   │   ├── relatorios.controller.ts
│   │   │   │   │   ├── relatorios.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   ├── upload/            # Upload de fotos/evidencias
│   │   │   │   │   ├── upload.module.ts
│   │   │   │   │   ├── upload.controller.ts
│   │   │   │   │   ├── upload.service.ts
│   │   │   │   │   └── dto/
│   │   │   │   │
│   │   │   │   └── geo/               # Geocodificacao e otimizacao de rotas
│   │   │   │       ├── geo.module.ts
│   │   │   │       ├── geo.service.ts
│   │   │   │       └── dto/
│   │   │   │
│   │   │   ├── prisma/                # Prisma service e module
│   │   │   │   ├── prisma.module.ts
│   │   │   │   ├── prisma.service.ts
│   │   │   │   └── migrations/
│   │   │   │
│   │   │   └── config/                # Configuracoes (env, cors, jwt)
│   │   │       ├── app.config.ts
│   │   │       ├── jwt.config.ts
│   │   │       ├── database.config.ts
│   │   │       └── storage.config.ts
│   │   │
│   │   ├── prisma/
│   │   │   ├── schema.prisma          # Schema do banco de dados
│   │   │   ├── seed.ts                # Dados iniciais
│   │   │   └── migrations/
│   │   │
│   │   ├── test/                      # Testes e2e
│   │   │   ├── app.e2e-spec.ts
│   │   │   └── jest-e2e.json
│   │   │
│   │   ├── Dockerfile
│   │   ├── nest-cli.json
│   │   ├── package.json
│   │   └── tsconfig.json
│   │
│   └── web/                           # Frontend React
│       ├── src/
│       │   ├── main.tsx               # Entry point
│       │   ├── App.tsx                # Router principal
│       │   ├── vite-env.d.ts
│       │   │
│       │   ├── assets/                # Imagens, icones, fontes
│       │   │
│       │   ├── components/            # Componentes reutilizaveis
│       │   │   ├── ui/                # Componentes base (Button, Card, Input, Badge)
│       │   │   ├── layout/            # Header, Sidebar, Footer, Layout
│       │   │   ├── map/               # MapView, MapMarker, MapFilter
│       │   │   ├── forms/             # FormField, PasswordValidator
│       │   │   └── feedback/          # Toast, Modal, Loading, EmptyState
│       │   │
│       │   ├── pages/                 # Paginas por rota
│       │   │   ├── auth/              # Login, Register, ForgotPassword
│       │   │   ├── landing/           # LandingPage
│       │   │   ├── dashboard/         # Dashboards por role
│       │   │   ├── coletas/           # Lista, Detalhe, Criar, Agendar
│       │   │   ├── negociacao/        # Propostas, Contra-propostas
│       │   │   ├── logistica/         # Rotas, Check-in, Check-out
│       │   │   ├── chat/              # Conversas
│       │   │   ├── relatorios/        # ESG, Exportacao
│       │   │   ├── perfil/            # Perfil, Documentos
│       │   │   └── admin/             # Painel administrativo
│       │   │
│       │   ├── hooks/                 # Custom hooks
│       │   │   ├── useAuth.ts
│       │   │   ├── useColetas.ts
│       │   │   ├── useNotifications.ts
│       │   │   ├── useSocket.ts
│       │   │   └── useGeolocation.ts
│       │   │
│       │   ├── services/              # Chamadas API (axios/fetch)
│       │   │   ├── api.ts             # Instancia axios com interceptors
│       │   │   ├── auth.service.ts
│       │   │   ├── coletas.service.ts
│       │   │   ├── chat.service.ts
│       │   │   └── upload.service.ts
│       │   │
│       │   ├── stores/                # Zustand stores
│       │   │   ├── auth.store.ts
│       │   │   └── ui.store.ts
│       │   │
│       │   ├── types/                 # Tipos locais do frontend
│       │   ├── utils/                 # Helpers (formatadores, validadores)
│       │   └── styles/                # Tailwind config, globals
│       │
│       ├── public/
│       ├── index.html
│       ├── vite.config.ts
│       ├── tailwind.config.ts
│       ├── package.json
│       └── tsconfig.json
│
├── docs/                              # Documentacao do projeto (existente)
│   ├── 1-Apresentacao.md
│   ├── ...
│   └── 9-Arquitetura-Recomendada.md
│
└── scripts/                           # Scripts utilitarios
    ├── seed-database.ts
    ├── generate-esg-report.ts
    └── setup-dev.sh
```

---

## 5 Diagramas de Arquitetura

### 5.1 Visao Geral da Arquitetura

> **Web e Mobile acessam a mesma API** com as mesmas funcionalidades. A diferenca e apenas de foco de uso: Web para gestao/relatorios/administracao, Mobile para operacao em campo no dia a dia.

```mermaid
graph TB
    subgraph CLIENTES["Clientes (Interfaces) — Mesmas funcionalidades"]
        WEB["Aplicacao Web<br/>(React + Vite)<br/>Foco: gestao, relatorios, admin"]
        MOBILE["Aplicativo Mobile<br/>(Flutter (Dart))<br/>Foco: operacao em campo"]
    end

    subgraph CDN["CDN / Borda"]
        VERCEL["Vercel<br/>(Hospedagem Frontend)"]
        R2["Cloudflare R2<br/>(Armazenamento de Arquivos)"]
    end

    subgraph BACKEND["Backend (NestJS - Monolito Modular)"]
        direction TB
        API_GW["Camada de Entrada da API<br/>(Guardas, Validacao, Interceptadores)"]

        subgraph MODULOS["Modulos de Dominio"]
            AUTH["Modulo<br/>Autenticacao"]
            USERS["Modulo<br/>Usuarios"]
            COLETAS["Modulo<br/>Coletas"]
            AGEND["Modulo<br/>Agendamento"]
            NEGOC["Modulo<br/>Negociacao"]
            LOGIST["Modulo<br/>Logistica"]
            TRANSP["Modulo<br/>Transportadoras"]
            CHAT["Modulo<br/>Chat"]
            NOTIF["Modulo<br/>Notificacoes"]
            RELAT["Modulo<br/>Relatorios"]
            UPLOAD["Modulo<br/>Upload"]
            GEO["Modulo<br/>Geolocalizacao"]
        end

        EVENTS["Barramento de Eventos<br/>(NestJS EventEmitter)"]
        PRISMA["Prisma ORM"]
    end

    subgraph DADOS["Camada de Dados"]
        PG[("PostgreSQL 16<br/>+ PostGIS")]
        REDIS[("Redis 7<br/>(Cache + Filas)")]
    end

    subgraph EXTERNOS["Servicos Externos"]
        NOMINATIM["Nominatim / Google<br/>Geocodificacao"]
        OSRM["OSRM / Google<br/>Direcoes e Rotas"]
        EMAIL["Resend<br/>(Envio de Email)"]
        SENTRY["Sentry<br/>(Monitoramento de Erros)"]
    end

    WEB -->|HTTPS| VERCEL
    MOBILE -->|HTTPS| API_GW
    VERCEL -->|Chamadas API| API_GW

    API_GW --> AUTH
    API_GW --> USERS
    API_GW --> COLETAS
    API_GW --> AGEND
    API_GW --> NEGOC
    API_GW --> LOGIST
    API_GW --> TRANSP
    API_GW --> CHAT
    API_GW --> NOTIF
    API_GW --> RELAT
    API_GW --> UPLOAD
    API_GW --> GEO

    AUTH --> PRISMA
    USERS --> PRISMA
    COLETAS --> PRISMA
    AGEND --> PRISMA
    NEGOC --> PRISMA
    LOGIST --> PRISMA
    TRANSP --> PRISMA
    RELAT --> PRISMA

    COLETAS --> EVENTS
    AGEND --> EVENTS
    NEGOC --> EVENTS
    EVENTS --> NOTIF
    EVENTS --> CHAT

    CHAT -->|WebSocket| WEB
    NOTIF -->|WebSocket| WEB

    PRISMA --> PG
    NOTIF --> REDIS
    CHAT --> REDIS
    AUTH --> REDIS

    GEO --> NOMINATIM
    GEO --> OSRM
    NOTIF --> EMAIL
    UPLOAD --> R2
    API_GW --> SENTRY
```

### 5.2 Fluxo de Autenticacao e Autorizacao

```mermaid
sequenceDiagram
    participant C as Cliente (React)
    participant A as API (NestJS)
    participant AU as Modulo Autenticacao
    participant DB as PostgreSQL
    participant RD as Redis

    C->>A: POST /autenticacao/entrar {email, senha}
    A->>AU: Valida credenciais
    AU->>DB: Busca usuario por email
    DB-->>AU: Usuario encontrado
    AU->>AU: Verifica hash bcrypt
    AU->>AU: Gera JWT (token de acesso + token de renovacao)
    AU->>RD: Armazena token de renovacao
    AU-->>C: {tokenAcesso, tokenRenovacao, usuario}

    Note over C: Token armazenado em cookie seguro (httpOnly)

    C->>A: GET /coletas (Autorizacao: Bearer token)
    A->>A: Guarda JWT valida token
    A->>A: Guarda de Roles verifica permissao
    A->>DB: Busca coletas
    DB-->>A: Dados
    A-->>C: Lista de coletas

    Note over C: Quando token de acesso expira (15min)

    C->>A: POST /autenticacao/renovar {tokenRenovacao}
    A->>RD: Valida token de renovacao
    RD-->>A: Token valido
    A->>A: Gera novo token de acesso
    A-->>C: {tokenAcesso}
```

### 5.3 Fluxo de Agendamento (Estilo Passagem Aerea)

```mermaid
sequenceDiagram
    participant COMP as Comprador
    participant API as API NestJS
    participant AG as Modulo Agendamento
    participant COL as Modulo Coletas
    participant RD as Redis
    participant NOT as Modulo Notificacoes
    participant GER as Gerador

    COMP->>API: GET /coletas/:id/disponibilidade
    API->>AG: Busca slots disponiveis
    AG->>AG: Filtra slots nao reservados
    AG-->>COMP: Lista de slots (dia + horario)

    COMP->>API: POST /coletas/:id/agendar {slotId}
    API->>AG: Tenta reservar slot
    AG->>RD: SET trava:slot:{id} EX 600 NX
    RD-->>AG: OK (trava adquirida)

    Note over AG: Reserva temporaria de 10 min

    AG->>COL: Atualiza status para "Agendada"
    COL->>COL: Emite evento ColetaAgendada
    COL-->>NOT: Evento recebido
    NOT->>GER: Notificacao: "Coleta agendada para dia X as Yh"
    AG-->>COMP: {confirmacao, detalhes}

    Note over RD: Se 10 min sem confirmacao, trava expira automaticamente
```

### 5.4 Diagrama de Entidade-Relacionamento (Simplificado)

> **Modelos de negocio:** B2B, B2C e C2C. O campo `empresa_id` no USUARIO e **sempre opcional** (pode ser nulo). PF pode ser gerador E comprador sem empresa. Relatorios ESG funcionam para PJ (via `empresa_id`) e PF (via `usuario_id`).

```mermaid
erDiagram
    USUARIO ||--o{ COLETA : "cria como gerador (PF ou PJ)"
    USUARIO ||--o{ COLETA : "compra como comprador (PF ou PJ)"
    EMPRESA |o--o{ USUARIO : "vinculo opcional"
    COLETA ||--o{ MATERIAL : "contem"
    COLETA ||--o{ DISPONIBILIDADE : "oferece slots"
    COLETA ||--o{ NEGOCIACAO : "recebe propostas"
    COLETA ||--o{ PROPOSTA_TRANSPORTE : "solicita frete"
    COLETA ||--o{ MENSAGEM : "tem chat"
    COLETA ||--o{ AVALIACAO : "recebe avaliacao"
    ROTA ||--o{ ROTA_COLETA : "agrupa"
    COLETA ||--o{ ROTA_COLETA : "pertence a rota"
    EMPRESA |o--o{ RELATORIO_ESG : "gera (se PJ)"
    USUARIO |o--o{ RELATORIO_ESG : "gera (se PF)"
    USUARIO ||--o{ NOTIFICACAO : "recebe"
    USUARIO ||--o{ SESSAO : "possui"
    USUARIO ||--o| CONSENTIMENTO_LGPD : "registra"
    USUARIO ||--o{ LOG_AUDITORIA : "gera"
```

---

## 6 Plano de Migracao

### 6.1 Visao Geral das Fases

A migracao do prototipo para producao deve ser feita em **5 fases incrementais**, cada uma entregando valor funcional. Cada fase resulta em um sistema utilizavel.

```mermaid
gantt
    title Plano de Migracao - Rota Verde
    dateFormat  YYYY-MM-DD
    axisFormat  %b %Y

    section Fase 1 - Fundacao
    Setup monorepo e infra           :f1a, 2025-01-01, 14d
    Auth real (JWT + RBAC)           :f1b, after f1a, 14d
    CRUD usuarios e empresas         :f1c, after f1a, 14d
    Schema Prisma + migrations       :f1d, after f1a, 10d
    CI/CD pipeline                   :f1e, after f1a, 7d

    section Fase 2 - Core
    CRUD coletas + materiais         :f2a, after f1b, 14d
    Sistema de agendamento (slots)   :f2b, after f2a, 14d
    Upload de fotos/evidencias       :f2c, after f2a, 10d
    Mapa com coletas reais           :f2d, after f2a, 10d
    Dashboards por role              :f2e, after f2d, 10d

    section Fase 3 - Marketplace
    Negociacao de precos             :f3a, after f2b, 14d
    Propostas para transportadoras   :f3b, after f3a, 14d
    Logistica (3 modalidades)        :f3c, after f3a, 14d
    Check-in/out com GPS + foto      :f3d, after f3c, 10d

    section Fase 4 - Comunicacao
    Chat em tempo real (WebSocket)   :f4a, after f3a, 14d
    Notificacoes real-time           :f4b, after f4a, 10d
    Emails transacionais             :f4c, after f4a, 7d

    section Fase 5 - Inteligencia
    Relatorios ESG automaticos       :f5a, after f3d, 14d
    Otimizacao de rotas              :f5b, after f5a, 14d
    Exportacao PDF/CSV               :f5c, after f5a, 7d
    LGPD compliance total            :f5d, after f5a, 14d
```

### 6.2 Detalhamento das Fases

#### Fase 1 — Fundacao (4 semanas)

**Objetivo**: Infraestrutura base funcional com autenticacao real.

| Tarefa | Descricao | Entregavel |
|--------|-----------|-----------|
| Setup do monorepo | Criar estrutura com pnpm workspaces, configurar TypeScript, ESLint, Prettier | Repositorio configurado |
| Docker Compose | PostgreSQL + Redis + API em containers | `docker-compose up` funcional |
| Schema Prisma | Migrar modelo do mockDatabase para schema.prisma com todas as entidades | Banco de dados criado com migrations |
| Seed de dados | Migrar dados do mockDatabase para seed.ts | Dados de teste disponiveis |
| Modulo Auth | JWT com access/refresh tokens, bcrypt, registro, login, recuperacao de senha | Endpoints de auth funcionais |
| Modulo Users | CRUD de usuarios com RBAC (6 roles) | Gestao de usuarios |
| Frontend base | Vite + React + Router + Tailwind, migrar componentes do index.html | SPA navegavel com login real |
| CI/CD | GitHub Actions: lint, test, build em cada PR | Pipeline automatizado |

**Marco**: Usuario consegue se cadastrar, fazer login e ver seu dashboard.

#### Fase 2 — Core do Negocio (4 semanas)

**Objetivo**: Fluxo principal de coletas funcionando end-to-end.

| Tarefa | Descricao | Entregavel |
|--------|-----------|-----------|
| Modulo Coletas | CRUD completo com filtros, paginacao, status | API de coletas |
| Modulo Materiais | Tipos de materiais, precos base, tabela de referencia | Catalogo de materiais |
| Modulo Agendamento | Slots de disponibilidade, reserva temporaria com Redis, calendario | Sistema de agendamento |
| Modulo Upload | Multer + S3/R2, resize de imagens, validacao de tipo | Upload de fotos |
| Mapa interativo | Migrar Leaflet para React Leaflet, filtros por material/status/regiao | Mapa com dados reais |
| Dashboards | Dashboards diferenciados por role com dados reais | Visao por perfil |

**Marco**: Gerador publica coleta, Comprador agenda horario, coleta aparece no mapa.

#### Fase 3 — Marketplace e Logistica (4 semanas)

**Objetivo**: Negociacao, transporte e execucao de coletas.

| Tarefa | Descricao | Entregavel |
|--------|-----------|-----------|
| Modulo Negociacao | Propostas, contra-propostas, expiracao automatica (48h) | Fluxo de negociacao |
| Modulo Transportadoras | Propostas de frete, orcamentos, aceite | Marketplace de transporte |
| Modulo Logistica | 3 modalidades, rotas, atribuicao a cooperados | Gestao logistica |
| Check-in/Check-out | GPS + foto + assinatura digital, divergencias | Rastreabilidade |

**Marco**: Fluxo completo de coleta: publicacao, negociacao, agendamento, execucao, finalizacao.

#### Fase 4 — Comunicacao em Tempo Real (3 semanas)

**Objetivo**: Chat e notificacoes funcionando via WebSocket.

| Tarefa | Descricao | Entregavel |
|--------|-----------|-----------|
| Chat Module | Socket.io gateway, mensagens persistidas, historico | Chat entre partes |
| Notificacoes | Notificacoes in-app via WebSocket, badge de nao lidas | Alertas em tempo real |
| Emails | Templates de email, envio via Resend/SendGrid | Emails transacionais |

**Marco**: Partes se comunicam em tempo real durante negociacao e coleta.

#### Fase 5 — Inteligencia e Compliance (4 semanas)

**Objetivo**: Relatorios, otimizacao e conformidade legal.

| Tarefa | Descricao | Entregavel |
|--------|-----------|-----------|
| Relatorios ESG | Calculo automatico de metricas (CO2, kg, distancia), dashboards. Suporte a PJ (via empresa_id) e PF (via usuario_id) | Relatorios ESG |
| Exportacao | Geracao de PDF (puppeteer/pdfkit) e CSV | Exportacao de dados |
| Otimizacao de rotas | Integracao com OSRM/Google Directions, algoritmo de roteamento | Rotas otimizadas |
| LGPD | Consentimento, anonimizacao, direito ao esquecimento, DPO | Compliance total |
| Auditoria | Logs de acesso e operacoes, retencao configuravel | Trilha de auditoria |

**Marco**: Sistema completo, em conformidade com LGPD, com relatorios ESG automaticos.

---

## 7 Consideracoes de Escalabilidade

### 7.1 Escalabilidade Horizontal

```mermaid
graph LR
    subgraph FASE_1["Fase Inicial (1-100 usuarios)"]
        A1["1 instancia da API<br/>Railway/Render"]
        B1["PostgreSQL<br/>gerenciado"]
        C1["Redis<br/>gerenciado"]
    end

    subgraph FASE_2["Crescimento (100-1000 usuarios)"]
        A2["2-3 instancias da API<br/>Balanceador de Carga"]
        B2["PostgreSQL<br/>replicas de leitura"]
        C2["Redis em Cluster"]
        D2["CDN para arquivos"]
    end

    subgraph FASE_3["Escala (1000+ usuarios)"]
        A3["Auto-escalonamento da API<br/>Kubernetes/ECS"]
        B3["PostgreSQL<br/>particionamento por regiao"]
        C3["Redis Cluster<br/>+ ElastiCache"]
        D3["Microservicos<br/>extraidos"]
    end

    FASE_1 --> FASE_2 --> FASE_3
```

### 7.2 Estrategias por Camada

| Camada | Estrategia | Quando aplicar |
|--------|-----------|---------------|
| **API** | Escalar horizontalmente (multiplas instancias atras de balanceador de carga) | Quando CPU > 70% consistentemente |
| **Banco de dados** | Replicas de leitura para consultas pesadas (relatorios, listagens) | Quando consultas de leitura > 80% do trafego |
| **Cache** | Redis para sessoes, slots de agendamento, contadores | Desde o inicio (Fase 1) |
| **Arquivos** | CDN (Cloudflare) na frente do S3/R2 | Quando upload de fotos for frequente |
| **WebSocket** | Adaptador Redis para Socket.io (compartilhar estado entre instancias) | Quando houver mais de 1 instancia da API |
| **Filas** | Filas Bull para tarefas pesadas (relatorios, emails, geocodificacao) | Desde o inicio (Fase 2) |
| **Busca** | Elasticsearch/Meilisearch para busca textual de coletas | Quando houver > 10.000 coletas |

### 7.3 Otimizacoes de Performance

1. **Paginacao baseada em cursor**: Para listagens grandes (coletas, notificacoes), usar cursor em vez de offset
2. **Indices no PostgreSQL**: Indices compostos para consultas frequentes (status + regiao, gerador_id + status)
3. **Indices espaciais PostGIS**: Indice GiST para consultas geograficas (coletas num raio de X km)
4. **Pool de conexoes**: PgBouncer ou pool de conexoes do Prisma para gerenciar conexoes ao banco
5. **Limite de requisicoes**: Por IP e por usuario, usando Redis (ex: 100 req/min para API, 10 req/min para login)
6. **Compressao**: gzip/brotli nas respostas da API
7. **Carregamento sob demanda**: Divisao de codigo no React para carregar modulos apenas quando necessario

### 7.4 Caminho para Microservicos (se necessario)

Se o sistema crescer a ponto de justificar microservicos, os modulos NestJS ja estao preparados para extracao:

| Modulo candidato | Motivo para extrair | Comunicacao |
|-----------------|--------------------|----|
| **Chat** | Alto volume de WebSocket, precisa escalar independente | Redis Pub/Sub ou NATS |
| **Notificacoes** | Picos de envio, nao pode bloquear API principal | Fila (Bull/RabbitMQ) |
| **Relatorios ESG** | Processamento pesado, pode rodar em lote | Fila + Agendamento (Cron) |
| **Geolocalizacao/Rotas** | Chamadas externas lentas, cache agressivo | REST interno |
| **Upload** | Entrada/saida intensiva, pode escalar independente | URLs pre-assinadas (direto para S3) |

---

## 8 Seguranca e LGPD

### 8.1 Seguranca da Aplicacao

#### Autenticacao e Sessoes

| Medida | Implementacao |
|--------|-------------|
| Senhas | bcrypt com salt rounds >= 12 |
| Tokens | JWT com RS256 (chave assimetrica), token de acesso (15min), token de renovacao (7 dias) |
| Armazenamento de tokens | Cookie httpOnly + Secure + SameSite=Strict (nunca localStorage) |
| Rotacao de token de renovacao | Cada uso do token de renovacao gera um novo e invalida o anterior |
| Sessao | Expiracao automatica apos 8h de inatividade (RNF08) |
| Autenticacao em dois fatores | Recomendado para roles Admin e Coordenador (TOTP via app autenticador) |
| Forca bruta | Limite de tentativas: 5 logins por IP a cada 15 minutos |
| Recuperacao de senha | Token de uso unico com expiracao de 1h, enviado por email |

#### Protecao da API

| Medida | Implementacao |
|--------|-------------|
| HTTPS | TLS 1.2+ obrigatorio (restricao arquitetural RNF03) |
| CORS | Lista de origens permitidas |
| Helmet | Cabecalhos de seguranca (X-Frame-Options, CSP, HSTS) |
| Limite de requisicoes | Global (100 req/min) + por endpoint sensivel |
| Validacao de entrada | class-validator em todos os DTOs, sanitizacao de HTML |
| Injecao SQL | Prisma ORM com queries parametrizadas (protecao nativa) |
| XSS | Cabecalhos CSP + sanitizacao de saida no React (protecao nativa do JSX) |
| CSRF | Cookies SameSite + token CSRF para mutacoes |
| Upload | Validacao de tipo de arquivo, limite de tamanho (10MB), verificacao de malware |
| Dependencias | Dependabot + `npm audit` no CI |

#### Autorizacao (RBAC)

```
Hierarquia de permissoes:

Admin
  ├── Gerenciar todos os usuarios
  ├── Gerenciar todas as coletas
  ├── Acessar logs de auditoria
  └── Configurar sistema

Coordenador
  ├── Gerenciar cooperados da sua cooperativa
  ├── Criar e atribuir rotas
  ├── Ver relatorios da cooperativa
  └── Aprovar coletas

Comprador (Cooperativa/Empresa compradora)
  ├── Buscar coletas no marketplace
  ├── Agendar coletas
  ├── Negociar precos
  └── Solicitar transportadoras

Gerador (Pessoa Fisica/Empresa)
  ├── Criar coletas
  ├── Definir disponibilidade
  ├── Aceitar/recusar propostas
  └── Ver historico e relatorios

Nota: PF pode acumular roles de Gerador + Comprador simultaneamente,
sem vinculo com empresa. Isso suporta os modelos B2C e C2C.

Cooperado
  ├── Ver rotas atribuidas
  ├── Executar coletas (check-in/out)
  └── Registrar materiais

Transportadora
  ├── Ver propostas de transporte
  ├── Enviar orcamentos
  └── Executar entregas
```

### 8.2 Conformidade LGPD

A Lei Geral de Protecao de Dados (Lei 13.709/2018) exige medidas especificas para o tratamento de dados pessoais. O Rota Verde coleta CPF, CNPJ, enderecos, geolocalizacao e fotos — todos dados pessoais ou sensiveis.

#### Bases Legais Aplicaveis

| Dado | Base Legal | Justificativa |
|------|-----------|---------------|
| Nome, email, telefone | Execucao de contrato | Necessario para prestar o servico |
| CPF/CNPJ | Obrigacao legal | Exigido para emissao de notas e compliance fiscal |
| Endereco e geolocalizacao | Execucao de contrato | Essencial para logistica de coleta |
| Fotos de evidencias | Legitimo interesse | Rastreabilidade e prevencao de fraudes |
| Dados de navegacao | Consentimento | Analytics e melhoria do servico |

#### Medidas Tecnicas Obrigatorias

| Requisito LGPD | Implementacao Tecnica |
|----------------|----------------------|
| **Consentimento** | Tela de aceite no cadastro com checkbox granular (termos de uso, politica de privacidade, cookies). Registro de data/hora e versao do consentimento |
| **Direito de acesso** | Rota `GET /usuarios/meus-dados` que retorna todos os dados do usuario em formato JSON |
| **Direito de retificacao** | Rota `PATCH /usuarios/meus-dados` para correcao de dados pessoais |
| **Direito ao esquecimento** | Rota `DELETE /usuarios/minha-conta` que anonimiza dados (nao deleta registros para manter integridade). Substitui dados pessoais por codigos |
| **Portabilidade** | Rota `GET /usuarios/exportar-dados` que gera arquivo JSON/CSV com todos os dados |
| **Minimizacao** | Coletar apenas dados estritamente necessarios para cada funcionalidade |
| **Retencao** | Politica de retencao definida: dados de coleta por 5 anos (obrigacao fiscal), dados de conta por 6 meses apos exclusao |
| **Criptografia** | Dados sensiveis (CPF, CNPJ) criptografados em repouso (AES-256). TLS em transito |
| **Logs de auditoria** | Tabela `log_auditoria` com: quem, quando, o que, IP. Retencao de 2 anos |
| **Notificacao de incidentes** | Procedimento documentado para notificar ANPD em ate 72h em caso de vazamento |
| **DPO (Encarregado de Dados)** | Definir Encarregado de Dados (pode ser o proprio admin inicialmente) |
| **Privacidade por Design** | Dados pessoais nunca em logs, URLs ou mensagens de erro |

#### Modelo de Consentimento

```typescript
// Exemplo de schema Prisma para consentimento LGPD
model ConsentimentoLgpd {
  id            Int      @id @default(autoincrement())
  usuario_id    Int
  tipo          String   // "termos_uso" | "politica_privacidade" | "cookies" | "geolocalizacao"
  aceito        Boolean
  versao        String   // "v1.0", "v1.1" — rastrear mudancas nos termos
  ip_address    String
  user_agent    String
  criado_em     DateTime @default(now())

  usuario       Usuario  @relation(fields: [usuario_id], references: [id])

  @@index([usuario_id, tipo])
}
```

#### Anonimizacao de Dados

```typescript
// Exemplo de anonimizacao para direito ao esquecimento
async anonimizarUsuario(userId: number): Promise<void> {
  const hash = crypto.createHash('sha256').update(String(userId)).digest('hex').slice(0, 8);

  await this.prisma.usuario.update({
    where: { id: userId },
    data: {
      nome_completo: `Usuario Anonimizado #${hash}`,
      email: `anonimo_${hash}@removed.local`,
      cpf: null,
      cnpj: null,
      telefone: null,
      endereco: 'Endereco removido',
      latitude: null,
      longitude: null,
      senha_hash: 'ACCOUNT_DELETED',
      ativo: false,
      anonimizado_em: new Date(),
    },
  });

  // Remove fotos de perfil do S3
  await this.uploadService.deleteUserFiles(userId);
}
```

### 8.3 Checklist de Seguranca por Fase

| Fase | Itens de Seguranca |
|------|-------------------|
| **Fase 1** | HTTPS, bcrypt, JWT, controle de acesso basico, validacao de entrada, CORS, Helmet, limite de requisicoes |
| **Fase 2** | Validacao de upload, sanitizacao de dados, indices de seguranca no banco |
| **Fase 3** | Autorizacao granular por coleta (dono vs participante), prevencao de acesso indevido a recursos |
| **Fase 4** | Autenticacao WebSocket, sanitizacao de mensagens de chat, limite de mensagens por minuto |
| **Fase 5** | Conformidade LGPD total, logs de auditoria, criptografia em repouso, Encarregado de Dados, politica de retencao |

---

## Observacoes Finais

1. **Comece simples, escale com dados**: Nao otimize prematuramente. Implemente metricas desde o inicio (Sentry, logs estruturados) para tomar decisoes baseadas em dados reais de uso.

2. **Testes sao investimento**: Cada modulo deve ter testes unitarios (services), testes de integracao (controllers + banco) e pelo menos um fluxo completo por funcionalidade critica.

3. **Documentacao viva**: Use Swagger/OpenAPI para documentar a API automaticamente. A documentacao existente (docs 1-8) e excelente e deve ser mantida atualizada.

4. **Lancamento gradual**: Considere usar flags de funcionalidade (ex: Unleash, LaunchDarkly) para lancar funcionalidades gradualmente e fazer reversao sem novo deploy.

5. **Monitoramento desde o dia 1**: Sentry para erros, verificacoes de saude para disponibilidade, metricas basicas de uso. Nao espere a producao para descobrir problemas.

6. **O prototipo atual tem valor**: Os componentes React do `index.html`, o modelo de dados do `mockDatabase` e os fluxos de interface podem ser migrados diretamente. Nao e necessario reescrever do zero — e uma evolucao.

---

> **Documento elaborado com base na analise do prototipo existente (`index.html`), documentacao do projeto (docs 1-8), restricoes arquiteturais definidas pela equipe e boas praticas de engenharia de software para sistemas de medio porte.**
