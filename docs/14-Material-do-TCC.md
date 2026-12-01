# 14 Material retirado do texto do TCC

Na revisão da etapa 2, a orientadora pediu que o artigo contasse a história da construção da aplicação e que a documentação ficasse no repositório. Este documento guarda os quadros e diagramas que saíram do texto, com a numeração de requisitos e casos de uso de 30/11/2026. A especificação completa continua em [10 Requisitos Funcionais](10-Requisitos-Funcionais.md), [11 Requisitos Não Funcionais](11-Requisitos-Nao-Funcionais.md) e [12 Casos de Uso](12-Casos-de-Uso.md).

## 1 Atores da aplicação

A aplicação atende sete atores, seis humanos e um conjunto de sistemas externos. A distinção entre eles não se resume a permissão de acesso. Cada perfil opera em contexto físico e temporal diferente, o que tem consequência direta sobre a interface oferecida a cada um: o comprador pesquisa oferta sentado diante de um computador, enquanto o cooperado registra a coleta em pé, na calçada, com uma das mãos ocupadas.

| ID | Ator | Papel na operação |
|---|---|---|
| A01 | Empresa Geradora | Produz o resíduo e o disponibiliza para venda |
| A02 | Empresa Compradora | Adquire o resíduo, qualquer que seja a destinação pretendida |
| A03 | Transportadora | Executa o frete entre origem e destino |
| A04 | Cooperativa | Organização de reciclagem; atua como compradora ou transportadora |
| A05 | Cooperado | Executa a coleta em campo |
| A06 | Administrador do Sistema | Gerencia usuários, permissões e infraestrutura |
| A07 | Sistemas Externos | ViaCEP, serviço de mapas, SEFAZ e sistema ambiental estadual |

## 2 Histórias de usuário e requisitos derivados

| Ator | História | RF |
|---|---|---|
| A01 | Como geradora, quero publicar um lote de resíduo com foto, quantidade e preço para que compradores o encontrem sem que eu precise ligar para cada um | RF09, RF10, RF13 |
| A01 | Como geradora, quero informar as janelas de data e hora em que consigo atender para que o agendamento deixe de ser negociado por mensagem | RF11, RF12 |
| A02 | Como compradora, quero localizar oferta por proximidade em um mapa para avaliar o custo do frete antes de negociar | RF16, RF17, RF18 |
| A02 | Como compradora, quero propor preço diferente do anunciado para que a negociação aconteça dentro do sistema e fique registrada | RF21, RF22, RF23 |
| A03 | Como transportadora, quero consultar as solicitações de frete abertas, com origem, destino e preço calculado, para não perder tempo avaliando rota inviável | RF04, RF28, RF29 |
| A05 | Como cooperado, quero seguir no celular a rota do dia e registrar a coleta com foto, para comprovar a execução sem papel | RF32, RF33 |
| A01/A02 | Como parte da transação, quero que a nota fiscal e o manifesto de transporte sejam emitidos ao fechar a operação | RF37, RF38 |
| A06 | Como administrador, quero que as operações de transporte e de administração sejam restritas ao perfil autorizado e poder encerrar o acesso de um usuário, para que um participante não execute ação de outro | RF05, RF06 |
| A06 | Como administrador, quero acompanhar em um painel a operação, as contas, os valores movimentados e os registros do sistema, para agir sem consultar o banco de dados | RF48 a RF53 |

## 3 Requisitos funcionais por módulo

| Módulo | Abrangência | Qtde. |
|---|---|---|
| Identidade e acesso | Cadastro, autenticação, perfis de atuação e autorização por papel | 6 |
| Publicação da oferta | Registro do lote, materiais, preço, janelas de disponibilidade e foto | 7 |
| Descoberta da oferta | Mapa, filtros por material, quantidade e região, expansão do marcador | 6 |
| Negociação e compra | Preço fixo, contraproposta, rodadas de negociação e aceite | 6 |
| Logística e execução | Modalidade de entrega, contratação de frete, rota do dia e registro da coleta | 9 |
| Financeiro e documentação | Comissão, consulta da transação, nota fiscal, manifesto de transporte e guarda dos documentos | 5 |
| Comunicação | Conversa vinculada à transação e notificações | 4 |
| Histórico e relatórios | Histórico de operações e exportação do relatório | 2 |
| Conformidade e auditoria | Trilha de auditoria e preservação do histórico de cadastros desativados | 2 |
| Administração | Painel da operação, pedidos e anúncios, contas, valores, registros e saúde do serviço | 6 |
| **Total** | | **53** |

## 4 Requisitos críticos: situação em 30/11/2026

| RF | Requisito | Situação |
|---|---|---|
| RF37, RF38 | Emissão automática de nota fiscal e manifesto | Atendida ao fim do pagamento: NF-e no leiaute oficial, com chave de 44 dígitos, e MTR no formato de Minas Gerais, gerados pelo provedor de documentos do sistema |
| RF09 | Foto obrigatória do resíduo | Atendida; sem foto, a publicação é recusada |
| RF11, RF12 | Janelas de disponibilidade com modalidade logística | Atendida; a janela orienta o agendamento sem bloquear a compra |
| RF32, RF33 | Rota do dia e registro da coleta | Atendida; quem transporta vê as paradas do dia em sequência, e o comprador confirma o recebimento com foto |
| RF46 | Trilha de auditoria | Atendida; acessos, ações de administração e requisições ficam registrados |

## 5 Requisitos não funcionais por categoria

| Categoria | Exemplo representativo | Qtde. |
|---|---|---|
| Usabilidade e interface | Interface para computador, na web, e para celular, no aplicativo, em português do Brasil | 5 |
| Desempenho e capacidade | Listagem de coletas paginada na API | 2 |
| Segurança | Senhas protegidas por função de derivação de chave; limite de tentativas de autenticação; acesso revogável pelo administrador | 6 |
| Conformidade legal | Registro de acessos e operações; documentos fiscais e ambientais emitidos no leiaute oficial | 2 |
| Arquitetura e infraestrutura | Separação entre serviço de aplicação, interface web e aplicativo móvel | 6 |
| Qualidade e evolução | Cobertura de testes automatizados sobre as regras de negócio do serviço de aplicação | 3 |
| **Total** | | **24** |

## 6 Casos de uso

A Figura 1 consolida as histórias da seção 2 em diagrama de casos de uso, restrito aos três perfis que operam a transação e aos sistemas externos que ela aciona. A cooperativa e seus membros (A04 a A05) não aparecem como atores próprios porque, no modelo implementado, a cooperativa recebe os papéis de compradora e de transportadora e herda os casos de uso desses perfis. O pagamento inclui a emissão documental: não há caminho que conclua uma compra paga sem gerar a nota fiscal e o manifesto.

![Diagrama de casos de uso](img/tcc-casos-de-uso.png)

## 7 Funcionalidades por objetivo específico

| Objetivo específico | Funcionalidades | Situação |
|---|---|---|
| Modelar o domínio de negócio | Entidades de oferta, material, janela de disponibilidade, transação, pagamento e documento; três perfis de atuação; máquina de estados da oferta (Figura 3) | Concluído |
| Projetar a arquitetura distribuída | Serviço de aplicação, interface web, aplicativo móvel e persistência separados (Figura 2) | Concluído |
| Implementar negociação e contratação de frete | Três modelos de preço; proposta e contraproposta em rodadas; aceite do vendedor inclusive no preço fixo; aviso aos demais interessados; quem faz o transporte definido em cada janela (transportadora, comprador ou vendedor), com frete calculado pelo sistema e confirmado pelo vendedor; aceite do frete pela transportadora | Concluído |
| Construir a descoberta em mapa | Um marcador por empresa, com contagem de ofertas; painel com perfil e catálogo; card de compra aberto a partir do catálogo; filtros do mapa | Concluído |
| Desenvolver o aplicativo móvel | Acesso à API, autenticação com armazenamento seguro, navegação por papel e tema; mapa de ofertas, compra, pagamento, documentos, cadastro de resíduo, fretes e rota da transportadora, mensagens, relatórios, notificações, perfil e administração | Concluído em 03/11/2026, na branch `Dev` |
| Levantar documentos e avaliar a viabilidade da emissão | NF-e e manifesto de transporte caracterizados; exigências de certificado e credenciamento documentadas (Seção 5.3.3 do TCC) | Concluído |
| Implementar a emissão documental e validar por cenários | Emissão da NF-e, do manifesto e do DANFE ao fim do pagamento; cenários de uso (Seção 6.2 do TCC) | Concluído |

## 8 Tecnologias adotadas e justificativa

| Tecnologia | Papel | Motivo da escolha |
|---|---|---|
| NestJS sobre Node.js | Serviço de aplicação | Módulos, injeção de dependência e validação declarativa nativos; mesma linguagem da interface web, o que reduz a troca de contexto em equipe de dois autores |
| MySQL com Prisma | Persistência | Banco relacional disponível na hospedagem já contratada; o Prisma gera cliente tipado a partir do esquema e acusa erro de tipo antes da execução |
| React sem etapa de compilação | Interface web | Herdado do protótipo; carregado por rede de distribuição e compilado no navegador, o que permite publicar por cópia de arquivos em hospedagem compartilhada, ao custo de controle manual de versão de cache |
| Flutter | Aplicativo móvel | Base de código única para Android e iOS; vantagem em customização de interface apontada por Kolln, Toniazzo e Bonfim (2025) |
| Leaflet com OpenStreetMap | Mapa | Gratuito e sem chave de acesso; o mapa escuro é obtido por filtro sobre o próprio mapa, porque o provedor de mapa escuro avaliado passou a exigir chave |
| JSON Web Token | Autenticação | Sessão sem estado no servidor, adequada a clientes web e móvel que consomem a mesma interface de programação |
| PDFKit | DANFE em PDF | Geração no próprio serviço, sem serviço pago de terceiros |
| Render e HostGator | Hospedagem | Plano gratuito para o serviço e hospedagem compartilhada já disponível para interface e banco |

## 9 Estados da oferta de resíduo

O ciclo de vida da oferta é governado por uma máquina de estados declarada no serviço, representada na Figura 3. Cada transição só é aceita a partir de estados determinados, e o serviço recusa as demais, de modo que nenhum cliente consegue, por exemplo, concluir uma coleta que não foi agendada. O pagamento atua como portão: o vendedor aceita a compra, o comprador escolhe a modalidade de entrega e paga, e só então a entrega avança.

![Estados da oferta de resíduo](img/tcc-estados-da-oferta.png)
