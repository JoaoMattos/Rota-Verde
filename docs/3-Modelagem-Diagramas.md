# 3 Modelagem e diagramas arquiteturais: (Modelo C4)

O sistema **Rota Verde** conecta empresas geradoras de resíduos recicláveis a cooperativas de reciclagem, promovendo eficiência logística e impacto ambiental positivo.

> **Sprint atual:** Implementação do módulo de coletas, relatórios ESG e integração com mapas.  
> **Responsáveis:**  
> - Pedro Gonzaga – Backend (API e integrações)  
> - João Matos – Frontend Web  
> - Igor Lio – Mobile (React Native)  
> - Arthur Eduardo – Banco de dados e ORM  
> - Pedro Cortez – Documentação e testes

---

O diagrama representa a arquitetura proposta para o sistema Rota Verde, organizada em camadas que seguem o fluxo **da esquerda para a direita e de cima para baixo**, com **caixas maiores representando os ambientes principais**:

- **Interfaces (Usuário):** Aplicativo Mobile (React Native) e Web App (React), que permitem agendamento de coletas, visualização de rotas e relatórios.  
- **Camada de Negócio (API):** Implementada em Node.js + NestJS, responsável por autenticação (JWT + RBAC), gestão de rotas, coletas e relatórios ESG.  
- **Componentes Externos:** Integrações com Prisma ORM, serviços de e-mail, SDK de mapas (Google Maps/Mapbox) e armazenamento em nuvem (S3/R2).  
- **Infraestrutura:** Banco de dados PostgreSQL e deploy em plataformas cloud (Vercel/Railway).

<img width="3840" height="1807" alt="Nivel 0 Diagrama modelagem geral" src="https://github.com/user-attachments/assets/672af485-6820-48e7-91c6-fec801cb354e" />

---

## 3.1 Nível 1: Diagrama de Contexto

O diagrama apresenta uma visão geral do sistema Rota Verde como uma caixa central, destacando sua interação com atores humanos e sistemas externos.

**Atores principais:**
- Empresa Geradora: agenda coletas e acessa relatórios ESG.  
- Cooperativa: organiza rotas e recebe solicitações.  
- Cooperado: executa coletas e registra materiais.  
- Coordenador: gerencia tarefas e planeja rotas.  
- Administrador: controla usuários e permissões.

**Sistemas externos:**
- Serviço de Mapas (Google Maps/Mapbox) para geolocalização e rotas.  
- Armazenamento de Evidências (S3/R2) para fotos e comprovantes.  
- Serviço de Autenticação para login seguro (JWT + RBAC).

<img width="3840" height="1111" alt="Nivel 1 Diagrama de contexto" src="https://github.com/user-attachments/assets/0a1a4dcd-4635-4409-8c40-302c54015016" />

---

## 3.2 Nível 2: Diagrama de Contêiner

O diagrama apresenta a arquitetura de software em alto nível do sistema Rota Verde, mostrando como as responsabilidades são distribuídas entre os contêineres e as tecnologias adotadas.

**Interfaces do Usuário:**
- Web Application (React SPA) acessada via navegador.  
- Mobile App (React Native) para dispositivos móveis.  
- API Application: Núcleo da solução, implementado em Node.js + NestJS, expõe serviços via REST/HTTPS e concentra a lógica de negócio.

**Serviços e Integrações:**
- Banco de Dados: PostgreSQL com ORM Prisma para persistência.  
- Armazenamento de Evidências: Amazon S3 / Cloudflare R2 para fotos e documentos.  
- Serviço de Mapas: Google Maps / Mapbox para geolocalização e rotas.  
- Autenticação: Baseada em JWT + RBAC para controle de acesso seguro.

📍 **Origem da API de Mapas:**  
Foi utilizada a **Google Maps Platform**, com as APIs **Directions API** (rotas) e **Geocoding API** (endereços).  
A chave foi obtida via [Google Cloud Console – API Key Maps Platform](https://console.cloud.google.com/google/maps-apis).

<img width="3840" height="2247" alt="Nivel 2 Diagrama de container" src="https://github.com/user-attachments/assets/4658a081-9489-42f4-b7d0-f38560a90d0c" />



---

## 3.3 Nível 3: Componentes e Código

O contêiner **API Application** é o núcleo da aplicação Rota Verde.  
Aqui são descritos seus componentes internos, a regra de negócio central e o modelo de código que implementa a arquitetura do sistema.

🧭 **Observação:**  
O diagrama deve seguir o fluxo **da esquerda para a direita e de cima para baixo**, com **caixas maiores representando os ambientes principais**.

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

#### **Interfaces do Usuário**
- **Web Application (ReactJS)** e **Mobile App (React Native)**: interfaces para interação e acompanhamento de coletas e relatórios.

#### **API (Node.js + NestJS)**
Estruturada com base no padrão **Controller-Service**, seguindo princípios RESTful:
- **Controllers:**  
  - `AuthController` – gerencia autenticação e login.  
  - `ColetaController` – cria, edita e exclui coletas.  
  - `RelatorioController` – gera relatórios ESG.  
- **Services:**  
  - `AuthService` – implementa autenticação (JWT/OAuth).  
  - `ColetaService` – contém lógica de negócio das coletas.  
  - `RelatorioService` – manipula dados e estatísticas ambientais.

#### **Componentes Externos**
- **Prisma ORM:** persistência de dados no banco relacional.  
- **Email Component:** envio de notificações automáticas.  
- **Google Maps SDK:** rotas e geolocalização.  
- **S3 / R2 Storage:** armazenamento de imagens e comprovantes.  

#### **Dados**
- **Banco de Dados PostgreSQL** – modelo relacional com tabelas `usuarios`, `coletas`, `materiais`, `rotas` e `relatorios`.

---

### 💻 Estrutura de Código (Nível 4 incorporado)

O modelo de dados é implementado com **Prisma ORM** e segue a relação entre as principais entidades:

- **Usuário:** possui papéis (`empresa`, `cooperativa`, `cooperado`, `coordenador`, `administrador`).  
- **Coleta:** possui data, status e localização.  
- **Material:** armazena tipo, peso e categoria.  
- **Rota:** vincula cooperados e pontos de coleta.  
- **Relatório:** consolida métricas ESG.  

<img width="2571" height="3840" alt="Nivel 4 Diagrama codigo" src="https://github.com/user-attachments/assets/02912e99-2052-4199-a234-b9670a3cbd2c" />

