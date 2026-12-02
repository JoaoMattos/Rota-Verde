# Rota Verde

Aplicação que integra quem gera resíduos recicláveis, quem os compra e quem os transporta, da oferta do material até a emissão da documentação da operação. Trabalho de Conclusão de Curso na PUC Minas.

## Integrantes

* João Vitor de Matos Santos
* Pedro Henrique Ferreira Gonzaga

Orientadora: Cleia Marcia Gomes Amaral.

## Estrutura do projeto

```
├── api/        ← Serviço (Node.js, NestJS, Prisma e MySQL), com os testes automatizados
├── frontend/   ← Interface web em React, sem etapa de compilação (o JSX é transformado no navegador)
├── mobile/     ← Aplicativo Flutter para Android e iOS
├── backend/db/ ← Script do banco MySQL e migrações
├── deploy/     ← Configuração dos sites de desenvolvimento, homologação e produção
└── docs/       ← Documentação (requisitos, casos de uso, API, testes)
```

## Como executar

**Serviço:** em `api/`, defina `DATABASE_URL` (MySQL) e `JWT_SECRET` no arquivo `.env`, depois rode `npm install` e `npm run start:dev`. Os testes rodam com `npm test`.

**Interface web:** sirva a pasta `frontend/` com qualquer servidor estático, por exemplo `npx serve frontend`. O endereço da API fica em `frontend/js/api.js`.

**Aplicativo:** em `mobile/`, rode `flutter pub get` e `flutter run`. Os testes rodam com `flutter test`.

## Ambientes

| Ambiente | Endereço | Branch |
|---|---|---|
| Desenvolvimento | https://dev.rottaverde.com | `Dev` |
| Homologação | https://qas.rottaverde.com | `QAS` |
| Produção | https://rottaverde.com | `main` |

A API está publicada na Render: https://rota-verde-api.onrender.com/api, com a documentação interativa em https://rota-verde-api.onrender.com/api/docs.

## Documentação

1. [Apresentação](docs/1-Apresentação.md)
2. [Requisitos (especificação original)](docs/2-Requisitos.md)
3. [Modelagem e Diagramas Arquiteturais](docs/3-Modelagem-Diagramas.md)
4. [Avaliação Crítica dos Resultados](docs/4-Avaliação-Resultados.md)
5. [Conclusão](docs/5-Conclusão.md)
6. [Referências](docs/6-Referências.md)
7. [Apêndices](docs/7-Apêndices.md)
8. [Diagramas de Processos](docs/8-Diagramas-de-Processos.md)
9. [Arquitetura Recomendada](docs/9-Arquitetura-Recomendada.md)
10. [Requisitos Funcionais](docs/10-Requisitos-Funcionais.md)
11. [Requisitos Não Funcionais](docs/11-Requisitos-Nao-Funcionais.md)
12. [Casos de Uso](docs/12-Casos-de-Uso.md)
13. [Processo de Compra](docs/13-Processo-de-Compra-Vigente.md)
14. [Material do TCC](docs/14-Material-do-TCC.md)
15. [Teste de Usabilidade](docs/15-Teste-de-Usabilidade.md)
16. [API REST](docs/16-API.md)

## Banco de dados

- [Esquema Prisma](api/prisma/schema.prisma)
- [Script MySQL](backend/db/rota-verde-mysql.sql)
