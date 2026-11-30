# 2 Requisitos
Nesta seção (2) deve-se descrever os requisitos comtemplados na descrição arquitetural, divididos em dois grupos: funcionais e não funcionais. 

## Descrição das atividades

Arthur Eduardo da Silva Marins:
2.1 Lista de Atores
2.6 Restrições Arquiteturais

Pedro Henrique Ferreira Gonzaga:
2.2 Lista de Funcionalidades
2.7 Mecanismos Arquiteturais

Pedro Henrique de Barros Olegario:
2.3 Requisitos Funcionais

João Vitor de Matos Santos:
2.4 Requisitos Não Funcionais

Igor Miranda Lio Santos:
2.5 Descrição Resumida dos Casos de Uso ou Histórias de Usuários

## 2.1 Lista de Atores

| **Ator** | **Descrição / Perfil** |
|----------|-------------------------|
| **Carlos (Gestor Ambiental de Empresa)** | 45 anos, responsável pela gestão de resíduos em uma indústria. Sua dor é a falta de rastreabilidade e transparência no descarte. Sua necessidade é **agendar coletas facilmente** e **emitir relatórios ESG** para auditorias. |
| **Fernanda (Coordenadora da Cooperativa)** | 50 anos, gerencia operações de coleta e distribui tarefas. Sua dor é a **falta de controle das rotas e relatórios**. Sua necessidade é acompanhar os **cooperados em tempo real** e ter **dados confiáveis para gestão**. |
| **Seu João (Cooperado de Eletrônicos)** | 52 anos, trabalha com coleta seletiva de produtos eletrônicos. Sua dor é não conseguir **localizar em tempo real cargas boas para coleta**. Sua necessidade é ter **acesso imediato a pontos de coleta ativos** e **registrar o que coletou**. |
| **Administrador do Sistema** | Responsável por gerenciar permissões, usuários e a infraestrutura. Sua dor é a **segurança e manutenção**. Sua necessidade é garantir **acessos corretos e backups históricos disponíveis**. |

---

## 2.2 Lista de Funcionalidades 

1. Cadastro de usuários e perfis;
2. Agendamento de coletas com data e hora;
3. Gestão de rotas e visualização no mapa;
4. Check-in/Check-out da coleta com foto e localização;
5. Registro e classificação dos materiais coletados;
6. Rastreabilidade ponta a ponta;
7. Dashboards e relatórios ESG;
8. Notificações e comunicação in-app;
9. Permissões e níveis de acesso;
10. Exportação de relatórios (PDF/CSV);
11. Integração com APIs externas;
12. Conformidade com **LGPD**.

---

## 2.3 Requisitos Funcionais 

| ID   | Descrição Resumida                                                                 | Dificuldade <br> (B/M/A)* | Prioridade <br> (B/M/A)* |
| ---- | ---------------------------------------------------------------------------------- | ------------------------ | ----------------------- |
| RF01 | O sistema deve permitir o cadastramento do usuário Cooperativa ou Empresa.          | B                        | A                       |
| RF02 | O sistema deve permitir a autenticação de usuários por login e senha.               | B                        | A                       |
| RF03 | O sistema deve permitir que os usuários editem suas próprias informações de perfil. | B                        | M                       |
| RF04 | A Empresa deve poder disponibilizar uma nova coleta de resíduos.                    | M                        | A                       |
| RF05 | A Empresa deve poder visualizar as solicitações de coleta.                          | B                        | A                       |
| RF06 | A Empresa deve poder aprovar uma solicitação de coleta.                             | B                        | A                       |
| RF07 | A Empresa deve poder atribuir uma coleta aprovada.                                  | B                        | A                       |
| RF08 | O Cooperado deve poder visualizar a lista de coletas.                               | B                        | A                       |
| RF09 | O Cooperado deve poder visualizar os detalhes de uma coleta (endereço, empresa).    | B                        | A                       |
| RF10 | O Cooperado deve poder marcar uma coleta como "Realizada".                          | B                        | A                       |
| RF11 | A Empresa deve poder visualizar o histórico.                                        | B                        | A                       |
| RF12 | O sistema deve permitir ao Cooperado registrar a quantidade (ex: kg) do material coletado. | B                  | M                       |
| RF13 | O sistema deve possuir uma função para recuperação de senha (“esqueci minha senha”). | B                       | M                       |

---

## 2.4 Requisitos Não Funcionais

| ID    | Descrição Resumida                                                                                  | Prioridade (B/M/A) |
| ----- | --------------------------------------------------------------------------------------------------- | ------------------ |
| RNF01 | O sistema deve ser responsivo, adaptando-se a diferentes tamanhos de tela (desktop, tablet e mobile). | A |
| RNF02 | O sistema deve apresentar tempo de resposta inferior a **3 segundos** para operações comuns.         | A |
| RNF03 | Todas as conexões devem ser seguras (**HTTPS**, TLS 1.2 ou superior).                                | A |
| RNF04 | Compatibilidade garantida com navegadores modernos (Chrome, Edge, Firefox).                          | M |
| RNF05 | Interface intuitiva, com textos e ícones claros, seguindo padrões de acessibilidade.                 | A |
| RNF06 | O sistema deve registrar **logs de acesso e operações** para auditoria.                              | M |
| RNF07 | Suportar no mínimo **50 usuários simultâneos** sem perda de desempenho.                              | M |
| RNF08 | A sessão do usuário (login) deve expirar automaticamente após 8 horas, exigindo nova autenticação por segurança. | A |
| RNF09 | Mensagens de erro devem ser claras, indicando como o usuário pode resolver a falha.                  | A |
| RNF10 | O idioma padrão da interface deve ser **Português (Brasil)**.                                        | A |

---

## 2.5 Casos de Uso ou Histórias de Usuário

| **EU, COMO...** | **QUERO/PRECISO...** | **PARA...** | **Requisito(s) Atendido(s)** |
|-----------------|-----------------------|-------------|------------------------------|
| Carlos, Gestor Ambiental | Agendar coletas com o dia, hora e tipo de material | Cumprir metas ESG e auditorias ambientais | RF02 (agendar coletas), RF05 (visualizar solicitações), RF11 (histórico) |
| Fernanda, Coordenadora | Gerar relatórios de desempenho da cooperativa | Acompanhar rotas, produtividade e gestão dos cooperados | RF04 (disponibilizar nova coleta), RF07 (atribuir coleta), RF12 (registrar quantidade) |
| Seu João, Cooperado | Localizar em tempo real cargas disponíveis para coleta | Aumentar eficiência e não perder materiais de valor | RF08 (visualizar lista de coletas), RF09 (detalhes da coleta), RF12 (quantidade coletada) |
| Administrador | Gerenciar usuários e permissões | Garantir segurança e bom funcionamento do sistema | RF01 (cadastrar usuário), RF03 (editar perfil), RF13 (recuperação de senha) |

---
## 2.6 Restrições Arquiteturais

- O sistema **deve** ser desenvolvido em **Node.js (back-end)** e **React (front-end)**.  
- O aplicativo mobile **deve** ser multiplataforma utilizando **Flutter (Dart)**.  
- O banco de dados **deve** ser **PostgreSQL com ORM Prisma**.  
- O sistema **deve** expor APIs **RESTful** para integração.  
- Todo tráfego **deve** ser criptografado (HTTPS, TLS 1.2+).  
- O deploy deve ser realizado em plataformas **cloud** (Railway, Vercel, AWS, etc.).  
- **Plataforma mínima de uso**:  
  - **Web**: navegadores Chrome, Edge e Firefox (versões estáveis dos últimos 2 anos).  
  - **Mobile Android**: versão mínima **8.0 (Oreo)**.  
  - **Mobile iOS**: versão mínima **12.0**.  

## 2.7 Mecanismos Arquiteturais 

| **Análise** | **Design** | **Implementação** |
|------------|-----------|-------------------|
| Persistência | ORM relacional | PostgreSQL + Prisma |
| Back-end | API REST | Node.js + NestJS |
| Front-end | SPA | React (Vite) |
| Autenticação | JWT + RBAC | JWT e papéis |
| Geolocalização | SDK Mapas | Mapbox / Google Maps |
| Upload de evidências | Storage | Amazon S3 / Cloudflare R2 |
| Logs & Monitoramento | Observabilidade | OpenTelemetry + Grafana |
| Testes | Unitário, integração, E2E | Jest + Cypress |
| Segurança | Criptografia | TLS + LGPD compliance |
| Deploy | CI/CD | Docker + Vercel + Railway |

---


