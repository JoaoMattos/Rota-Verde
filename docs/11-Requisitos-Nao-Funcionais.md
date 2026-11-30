# 11 Requisitos Não Funcionais

Complementa `10-Requisitos-Funcionais.md`. A coluna **Situação** reflete o código conferido requisito a requisito em 30/11/2026. O desenvolvimento e os testes foram feitos na branch `Dev` (ambiente de desenvolvimento); a `main` recebeu o mesmo código. A versão anterior desta tabela, de 04/09/2026, está no histórico do repositório.

| Símbolo | Significado |
|---|---|
| ✅ | Atendido |
| 🧪 | Atendido em simulação, sem valor legal |
| 🟡 | Parcialmente atendido |
| ⛔ | Não atendido |
| ❓ | Não verificado — exige medição |

Prioridade: **A**lta, **M**édia, **B**aixa.

> **Aviso para leitura automatizada:** requisitos marcados 🟡, ⛔ ou ❓ não estão atendidos. Não os descreva como características existentes do sistema.

---

## 1 Usabilidade e interface

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF01** | Interface responsiva para desktop, tablet e dispositivo móvel | A | 🟡 | Cerca de metade dos componentes da web não tem ponto de quebra, e o painel de compra tem largura fixa |
| **RNF04** | Compatibilidade com Chrome, Edge e Firefox em versões dos últimos dois anos | M | ❓ | Não medido |
| **RNF05** | Interface acessível, com textos e ícones claros | A | 🟡 | Sem auditoria de acessibilidade |
| **RNF09** | Mensagens de erro claras, indicando como resolver a falha | A | 🟡 | O aplicativo trata os erros; a web mostra a mensagem do servidor como ela vem |
| **RNF10** | Idioma padrão Português do Brasil | A | ✅ | Algumas mensagens do servidor saem em inglês |
| **RNF21** | Fluxos longos não devem bloquear o usuário enquanto aguardam terceiros | A | 🟡 | O frete não bloqueia (RF39), mas o cadastro espera a consulta do CEP e o pagamento espera a emissão dos documentos |

## 2 Desempenho e capacidade

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF02** | Tempo de resposta inferior a 3 segundos em operações comuns | A | ❓ | Não medido; a única medição, logo depois da hibernação da hospedagem gratuita, deu de 21 a 45 segundos |
| **RNF07** | Suportar ao menos 50 usuários simultâneos sem perda de desempenho | M | ❓ | Sem teste de carga |
| **RNF22** | Listagens devem ser paginadas | M | 🟡 | A API pagina as coletas, mas a web pede só a primeira página; notificações e mensagens têm limite fixo |

## 3 Segurança

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF03** | Todo tráfego criptografado por HTTPS com TLS 1.2 ou superior | A | 🟡 | Só a produção redireciona para HTTPS |
| **RNF08** | Sessão do usuário expira automaticamente após 8 horas | A | ⛔ | 7 dias no token da API e 2 horas na web |
| **RNF23** | Senhas armazenadas apenas como hash, nunca em texto | A | ✅ | `bcrypt` com 10 rounds |
| **RNF24** | Segredos de aplicação fora do código-fonte, sem valor padrão | A | ⛔ | O segredo de assinatura tem um valor padrão no código (a hospedagem usa outro) |
| **RNF25** | Toda entrada recebida pela API deve ser validada no servidor | A | 🟡 | Validação global por DTO, mas cerca de 13 rotas não têm DTO |
| **RNF26** | Origens permitidas restritas às aplicações conhecidas | M | ⛔ | O CORS aceita qualquer origem |
| **RNF27** | Endpoints de autenticação protegidos contra tentativa em massa | A | ⛔ | Sem limitação de taxa |
| **RNF28** | Token de acesso revogável antes do prazo de expiração | M | 🟡 | Só suspendendo a conta |
| **RNF29** | Credencial de sessão armazenada de forma resistente a scripts | M | 🟡 | O aplicativo guarda o token no armazenamento seguro do sistema; a web usa `localStorage` |

## 4 Conformidade legal

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF06** | Registrar logs de acesso e operações para auditoria | M | ✅ | Registro de requisições e de acessos, com painel no administrador |
| **RNF30** | Registrar o consentimento do titular, com versão, data e origem | A | ⛔ |  |
| **RNF31** | Permitir exclusão de dados pessoais preservando obrigações contábeis | M | ⛔ | Sem fluxo de exclusão a pedido do titular |
| **RNF32** | Documentos fiscais e ambientais emitidos conforme a norma aplicável | A | 🧪 | Emissão simulada: leiaute oficial da NF-e e do MTR, sem certificado digital nem transmissão aos órgãos |

## 5 Arquitetura e infraestrutura

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF33** | Arquitetura distribuída separando serviço, interface web, aplicativo móvel e persistência | A | ✅ | Serviço (NestJS), interface web, aplicativo (Flutter, concluído em 03/11/2026) e banco MySQL separados |
| **RNF34** | Aplicativo móvel multiplataforma, com Android 8 e iOS 14 como mínimos | M | ✅ | Texto revisto em 30/11/2026: o original pedia iOS 12, que o Flutter 3.44 não suporta (o mínimo dele é o 13), e o Google Maps exige o 14. Android a partir do 7.0 (minSdk 24). Compilado para iOS em 30/11/2026, sem assinatura, num macOS do GitHub Actions (branch `ci/ios`); não executado em iPhone |
| **RNF35** | API exposta no padrão REST, com documentação | M | 🟡 | É REST, mas sem documentação gerada |
| **RNF36** | Ambientes de desenvolvimento, homologação e produção isolados entre si | A | ⛔ | Os três ambientes usam a mesma API e o mesmo banco |
| **RNF37** | Interface web publicada sem etapa de compilação, com identificador de versão em cada arquivo para o controle de cache | M | ✅ | Texto revisto em 30/11/2026 para descrever a decisão adotada: antes pedia "interface distribuída como aplicação compilada". A API e o aplicativo são compilados; a web transforma o JSX no navegador |
| **RNF38** | Persistência em banco relacional com integridade referencial | A | ✅ | Relacionamentos e restrições definidos no esquema |

## 6 Qualidade e evolução

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF39** | Cobertura de testes automatizados sobre as regras de negócio | M | 🟡 | Há três tipos de teste. Automatizados, medidos em 30/11/2026 sobre o código final: 993 na API (54 suítes; 81,4% das instruções e 66,2% dos desvios condicionais) e 1.648 no aplicativo (95,6% das linhas). Manuais, dos cenários de uso, feitos pelo proponente ao longo do desenvolvimento. E com usuários: o teste de usabilidade com seis participantes (`15-Teste-de-Usabilidade.md`). Os testes manuais e com usuários foram feitos no ambiente de desenvolvimento. Falta teste dedicado ao módulo de transporte (30,5% de cobertura), e a web não tem teste automatizado |
| **RNF40** | Integração e entrega contínuas a partir do repositório | M | 🟡 | Workflows do GitHub Actions para o aplicativo: análise e testes, e a compilação para iOS (branch `ci/ios`); sem entrega contínua |
| **RNF41** | Monitoramento de erros em produção | M | 🟡 | Painel interno de erros do navegador e de requisições, sem alerta; os erros do aplicativo não chegam a ele |

---

## 7 Panorama

| Situação | Quantidade |
|---|---|
| ✅ Atendido | 7 |
| 🧪 Simulado | 1 |
| 🟡 Parcial | 13 |
| ⛔ Não atendido | 7 |
| ❓ Não verificado | 3 |
| **Total** | **31** |

Contagem de 30/11/2026. A numeração vai de RNF01 a RNF10 e de RNF21 a RNF41: os números RNF11 a RNF20 não existem, e por isso o total é 31 (a versão anterior somava 41 por engano). A concentração de pendências está em **segurança** e **conformidade legal**: dos 13 requisitos dessas duas categorias, só 2 estão atendidos por inteiro, e 6 não estão atendidos.

## 8 Requisitos que exigem medição

RNF02, RNF04 e RNF07 não podem ser declarados atendidos sem teste. Recomenda-se medi-los antes de qualquer afirmação sobre desempenho, sobretudo porque a hospedagem atual suspende o serviço após período de inatividade, o que afeta diretamente o tempo da primeira resposta.

## 9 Documentos relacionados

- `10-Requisitos-Funcionais.md`
- `12-Casos-de-Uso.md`
- `9-Arquitetura-Recomendada.md`
