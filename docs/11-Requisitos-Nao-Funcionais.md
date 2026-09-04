# 11 Requisitos Não Funcionais

Complementa `10-Requisitos-Funcionais.md`. A coluna **Situação** reflete o estado na branch `Dev`.

| Símbolo | Significado |
|---|---|
| ✅ | Atendido |
| 🟡 | Parcialmente atendido |
| ⛔ | Não atendido |
| ❓ | Não verificado — exige medição |

Prioridade: **A**lta, **M**édia, **B**aixa.

> **Aviso para leitura automatizada:** requisitos marcados 🟡, ⛔ ou ❓ não estão atendidos. Não os descreva como características existentes do sistema.

---

## 1 Usabilidade e interface

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF01** | Interface responsiva para desktop, tablet e dispositivo móvel | A | ✅ | Tailwind com pontos de quebra |
| **RNF04** | Compatibilidade com Chrome, Edge e Firefox em versões dos últimos dois anos | M | ✅ | |
| **RNF05** | Interface acessível, com textos e ícones claros | A | 🟡 | Sem auditoria de acessibilidade realizada |
| **RNF09** | Mensagens de erro claras, indicando como resolver a falha | A | 🟡 | Parte dos erros só aparece no console do navegador |
| **RNF10** | Idioma padrão Português do Brasil | A | ✅ | |
| **RNF21** | Fluxos longos não devem bloquear o usuário enquanto aguardam terceiros | A | ⛔ | Espera pelo aceite da transportadora trava a operação |

## 2 Desempenho e capacidade

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF02** | Tempo de resposta inferior a 3 segundos em operações comuns | A | ❓ | Não medido; hospedagem gratuita hiberna por inatividade |
| **RNF07** | Suportar ao menos 50 usuários simultâneos sem perda de desempenho | M | ❓ | Não submetido a teste de carga |
| **RNF22** | Listagens devem ser paginadas | M | 🟡 | Coletas paginam; notificações e mensagens têm limite fixo |

## 3 Segurança

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF03** | Todo tráfego criptografado por HTTPS com TLS 1.2 ou superior | A | 🟡 | Produção sim; ambientes DEV e QAS não forçam redirecionamento |
| **RNF08** | Sessão do usuário expira automaticamente após 8 horas | A | ⛔ | Três valores divergentes: 8 h na norma, 7 dias no token, 2 h no cliente |
| **RNF23** | Senhas armazenadas apenas como hash, nunca em texto | A | ✅ | `bcrypt` com 10 rounds |
| **RNF24** | Segredos de aplicação fora do código-fonte, sem valor padrão | A | ⛔ | Segredo de assinatura possui valor embutido como alternativa |
| **RNF25** | Toda entrada recebida pela API deve ser validada no servidor | A | ⛔ | Sem biblioteca de validação e sem verificação global |
| **RNF26** | Origens permitidas restritas às aplicações conhecidas | M | ⛔ | Configuração aceita qualquer origem com credenciais |
| **RNF27** | Endpoints de autenticação protegidos contra tentativa em massa | A | ⛔ | Sem limitação de taxa |
| **RNF28** | Token de acesso revogável antes do prazo de expiração | M | ⛔ | Tabela de sessão modelada e não utilizada |
| **RNF29** | Credencial de sessão armazenada de forma resistente a scripts | M | ⛔ | Guardada em armazenamento acessível ao navegador |

## 4 Conformidade legal

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF06** | Registrar logs de acesso e operações para auditoria | M | ⛔ | Entidade modelada, sem implementação |
| **RNF30** | Registrar o consentimento do titular, com versão, data e origem | A | ⛔ | Entidade modelada, sem implementação |
| **RNF31** | Permitir exclusão de dados pessoais preservando obrigações contábeis | M | 🟡 | Exclusão lógica existe no modelo; sem fluxo de solicitação |
| **RNF32** | Documentos fiscais e ambientais emitidos conforme a norma aplicável | A | ⛔ | Depende de levantamento regulatório ainda não concluído |

## 5 Arquitetura e infraestrutura

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF33** | Arquitetura distribuída separando serviço, interface web, aplicativo móvel e persistência | A | 🟡 | Serviço e web existem; aplicativo móvel não iniciado |
| **RNF34** | Aplicativo móvel multiplataforma, com Android 8 e iOS 12 como mínimos | M | ⛔ | Não iniciado |
| **RNF35** | API exposta no padrão REST, com documentação | M | 🟡 | REST sim; sem documentação gerada |
| **RNF36** | Ambientes de desenvolvimento, homologação e produção isolados entre si | A | ⛔ | Os três consomem a mesma API e o mesmo banco |
| **RNF37** | Interface distribuída como aplicação compilada | M | ⛔ | Compilação ocorre no navegador do usuário a cada carregamento |
| **RNF38** | Persistência em banco relacional com integridade referencial | A | ✅ | Relacionamentos e restrições definidos no esquema |

## 6 Qualidade e evolução

| ID | Requisito | Prio. | Situação | Observação |
|---|---|---|---|---|
| **RNF39** | Cobertura de testes automatizados sobre as regras de negócio | M | ⛔ | Apenas esqueleto de teste ponta a ponta |
| **RNF40** | Integração e entrega contínuas a partir do repositório | M | ⛔ | Sem pipeline configurado |
| **RNF41** | Monitoramento de erros em produção | M | ⛔ | Sem ferramenta de observabilidade |

---

## 7 Panorama

| Situação | Quantidade |
|---|---|
| ✅ Atendido | 6 |
| 🟡 Parcial | 9 |
| ⛔ Não atendido | 24 |
| ❓ Não verificado | 2 |
| **Total** | **41** |

A concentração de pendências está em **segurança** e **conformidade legal**, onde 13 dos 15 requisitos não estão atendidos.

## 8 Requisitos que exigem medição

RNF02 e RNF07 não podem ser declarados atendidos sem teste. Recomenda-se medi-los antes de qualquer afirmação sobre desempenho, sobretudo porque a hospedagem atual suspende o serviço após período de inatividade, o que afeta diretamente o tempo da primeira resposta.

## 9 Documentos relacionados

- `10-Requisitos-Funcionais.md`
- `12-Casos-de-Uso.md`
- `9-Arquitetura-Recomendada.md`
