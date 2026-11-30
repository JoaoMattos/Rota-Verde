# Rota Verde

O objetivo do trabalho é integrar tecnologia e sustentabilidade para promover práticas ambientais mais eficientes. A solução proposta busca facilitar a comunicação entre as partes envolvidas, otimizar o processo de destinação correta dos resíduos e contribuir para o aumento dos índices de reciclagem no Brasil.

## Integrantes

* João Vitor de Matos Santos
* Pedro Henrique Ferreira Gonzaga

## Estrutura do Projeto

```
├── frontend/                  ← Interface do usuário (React + Tailwind)
│   ├── index.html             ← Ponto de entrada (hospedagem)
│   ├── css/styles.css         ← Estilos customizados
│   ├── img/                   ← Imagens do projeto
│   └── js/
│       ├── loader.js          ← Carrega e compila os JSX
│       ├── App.jsx            ← Componente principal
│       ├── main.jsx           ← Renderização React
│       └── components/        ← 16 componentes separados
│
├── backend/                   ← Lógica de negócio e dados
│   ├── api/fakeApi.js         ← API simulada (mock)
│   ├── data/mockDatabase.js   ← Banco de dados em memória (mock)
│   └── db/                    ← Schema do banco de dados real
│       ├── rota-verde-schema.sql  ← DDL PostgreSQL + PostGIS
│       └── schema.prisma          ← Schema Prisma ORM
│
├── docs/                      ← Documentação completa
├── tests/                     ← Testes automatizados
├── index.html                 ← Versão standalone (abre direto no browser)
└── README.md
```

## Instruções de utilização


### Teste local (sem servidor)
Abra o arquivo `index.html` da raiz diretamente no navegador.

### Teste local (com servidor)
```bash
npx serve frontend
```

### Deploy (HostGator / hospedagem)
Suba as pastas `frontend/` e `backend/` para a `public_html/` do servidor. O `frontend/index.html` é o ponto de entrada.


## Documentação

1. [Apresentação](docs/1-Apresentação.md)
2. [Requisitos](docs/2-Requisitos.md)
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



## Banco de Dados

- [Schema SQL (PostgreSQL + PostGIS)](backend/db/rota-verde-schema.sql)
- [Schema Prisma ORM](backend/db/schema.prisma)
