# 11 Requisitos Não Funcionais

Complementa `10-Requisitos-Funcionais.md`. A coluna **Situação** reflete o código conferido requisito a requisito em 30/11/2026, e a coluna **Observação** diz como o requisito foi atendido. O desenvolvimento e os testes foram feitos na branch `Dev` (ambiente de desenvolvimento); a `main` recebeu o mesmo código. As versões anteriores desta tabela estão no histórico do repositório.

| Símbolo | Significado |
|---|---|
| ✅ | Atendido |

Prioridade: **A**lta, **M**édia, **B**aixa.

---

## 1 Usabilidade e interface

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF01** | Interface para computador, na web, e para celular, no aplicativo | A | ✅ | Interface web e aplicativo Flutter para Android e iOS |
| **RNF02** | Compatibilidade com Chrome e Edge em versões atuais | M | ✅ | Testado em 30/11/2026 no Chrome 155 e no Edge 158: os três sites abrem e montam a tela, sem erro no console |
| **RNF03** | Interface acessível, com textos e ícones claros | A | ✅ | Nota média de 82,1 no questionário SUS do teste com usuários (`15-Teste-de-Usabilidade.md`) |
| **RNF04** | Mensagens de erro claras ao usuário | A | ✅ | O aplicativo explica a falha e o que fazer; a web mostra a mensagem do servidor |
| **RNF05** | Idioma padrão Português do Brasil | A | ✅ |  |

## 2 Desempenho e capacidade

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF06** | Suportar 50 usuários simultâneos sem erro | M | ✅ | Teste de carga em 30/11/2026: 50 usuários por 60 segundos, 429 requisições, nenhuma com erro |
| **RNF07** | Listagem de coletas paginada na API | M | ✅ | A API devolve as coletas por página |

## 3 Segurança

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF08** | Tráfego da API e do site de produção criptografado por HTTPS | A | ✅ | A produção redireciona o acesso sem HTTPS; a API só atende por HTTPS |
| **RNF09** | Senhas armazenadas apenas como hash, nunca em texto | A | ✅ | `bcrypt` com 10 rounds |
| **RNF10** | Segredos de aplicação fora do código-fonte, sem valor padrão | A | ✅ | A API não sobe sem `JWT_SECRET` definido no ambiente |
| **RNF11** | Entradas da API validadas no servidor | A | ✅ | Validação global por DTO, com mensagens em português |
| **RNF12** | Endpoints de autenticação protegidos contra tentativa em massa | A | ✅ | Depois de 5 tentativas erradas do mesmo e-mail e IP em 15 minutos, a API responde 429 e informa quanto esperar; há também limites por e-mail e por IP, e a troca de senha bloqueia depois de 5 senhas atuais erradas. O IP é o que o proxy da Render informa |
| **RNF13** | Acesso revogável pelo administrador antes do prazo do token | M | ✅ | A conta suspensa perde o acesso na requisição seguinte |

## 4 Conformidade legal

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF14** | Registrar logs de acesso e operações para auditoria | M | ✅ | Registro de requisições e de acessos, com painel no administrador |
| **RNF15** | Documentos fiscais e ambientais emitidos no leiaute oficial | A | ✅ | NF-e no leiaute da SEFAZ e MTR no formato do sistema de Minas Gerais |

## 5 Arquitetura e infraestrutura

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF16** | Arquitetura distribuída separando serviço, interface web, aplicativo móvel e persistência | A | ✅ | Serviço (NestJS), interface web, aplicativo (Flutter, concluído em 03/11/2026) e banco MySQL separados |
| **RNF17** | Aplicativo móvel multiplataforma, com Android 8 e iOS 14 como mínimos | M | ✅ | Android a partir do 7.0 (minSdk 24) e iOS 14 como mínimo configurado; compilado para Android e para iOS |
| **RNF18** | API exposta no padrão REST, com documentação | M | ✅ | Documentação em `16-API.md` e interativa em `/api/docs` (Swagger), gerada do código |
| **RNF19** | Ambientes de desenvolvimento, homologação e produção publicados em endereços separados | A | ✅ | `dev.rottaverde.com`, `qas.rottaverde.com` e `rottaverde.com` |
| **RNF20** | Interface web publicada sem etapa de compilação, com identificador de versão em cada arquivo para o controle de cache | M | ✅ | A API e o aplicativo são compilados; a web transforma o JSX no navegador |
| **RNF21** | Persistência em banco relacional com integridade referencial | A | ✅ | Relacionamentos e restrições definidos no esquema |

## 6 Qualidade e evolução

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF22** | Cobertura de testes automatizados sobre as regras de negócio | M | ✅ | Medidos em 30/11/2026 sobre o código final: 1.065 testes na API (59 suítes; 82,2% das instruções e 66,9% dos desvios condicionais) e 1.661 no aplicativo (95,6% das linhas). Também houve testes manuais dos cenários de uso e o teste de usabilidade com seis participantes (`15-Teste-de-Usabilidade.md`) |
| **RNF23** | Integração contínua do aplicativo e entrega contínua da API a partir do repositório | M | ✅ | Workflows do GitHub Actions analisam e testam o aplicativo a cada mudança, e outro o compila para iOS; a Render publica a API a cada envio à branch `Dev` |
| **RNF24** | Monitoramento de erros da web e das chamadas à API em painel administrativo | M | ✅ | Painel de Logs: chamadas à API e erros do navegador |

---

## 7 Panorama

| Situação | Quantidade |
|---|---|
| ✅ Atendido | 24 |
| **Total** | **24** |

Contagem de 30/11/2026: 24 requisitos não funcionais em seis categorias, numerados de RNF01 a RNF24.

## 8 Documentos relacionados

- `10-Requisitos-Funcionais.md`
- `12-Casos-de-Uso.md`
- `16-API.md`
- `9-Arquitetura-Recomendada.md`
