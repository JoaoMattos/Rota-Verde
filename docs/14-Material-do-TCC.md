# 14 Material retirado do texto do TCC

Na revisão da etapa 2, a orientadora pediu que o artigo contasse a história da construção da aplicação e que a documentação ficasse no repositório. Este documento guarda, sem alteração, os quadros e diagramas que saíram do texto. A especificação completa continua em [10 Requisitos Funcionais](10-Requisitos-Funcionais.md), [11 Requisitos Não Funcionais](11-Requisitos-Nao-Funcionais.md) e [12 Casos de Uso](12-Casos-de-Uso.md).

## 1 Atores da aplicação

A aplicação atende oito atores, sete humanos e um conjunto de sistemas externos. A distinção entre eles não se resume a permissão de acesso. Cada perfil opera em contexto físico e temporal diferente, o que tem consequência direta sobre a interface oferecida a cada um: o comprador pesquisa oferta sentado diante de um computador, enquanto o cooperado registra a coleta em pé, na calçada, com uma das mãos ocupadas.

| ID | Ator | Papel na operação |
|---|---|---|
| A01 | Empresa Geradora | Produz o resíduo e o disponibiliza para venda |
| A02 | Empresa Compradora | Adquire o resíduo, qualquer que seja a destinação pretendida |
| A03 | Transportadora | Executa o frete entre origem e destino |
| A04 | Cooperativa | Organização de reciclagem; atua como compradora ou transportadora |
| A05 | Coordenador de Cooperativa | Planeja rotas e distribui tarefas entre cooperados |
| A06 | Cooperado | Executa a coleta em campo |
| A07 | Administrador do Sistema | Gerencia usuários, permissões e infraestrutura |
| A08 | Sistemas Externos | ViaCEP, serviço de mapas, SEFAZ, sistema ambiental estadual, correio eletrônico |

## 2 Histórias de usuário e requisitos derivados

| Ator | História | RF |
|---|---|---|
| A01 | Como geradora, quero publicar um lote de resíduo com foto, quantidade e preço para que compradores o encontrem sem que eu precise ligar para cada um | RF17, RF18, RF21 |
| A01 | Como geradora, quero informar as janelas de data e hora em que consigo atender para que o agendamento deixe de ser negociado por mensagem | RF19, RF20 |
| A02 | Como compradora, quero localizar oferta por proximidade em um mapa para avaliar o custo do frete antes de negociar | RF22, RF23, RF24 |
| A02 | Como compradora, quero propor preço diferente do anunciado para que a negociação aconteça dentro do sistema e fique registrada | RF27, RF28, RF29 |
| A03 | Como transportadora, quero receber solicitações de frete compatíveis com minha área de atuação para não perder tempo avaliando rota inviável | RF14, RF34, RF35 |
| A05 | Como coordenador, quero montar a rota do dia agrupando coletas por região para reduzir a quilometragem da equipe | RF07, RF39 |
| A06 | Como cooperado, quero registrar a coleta no celular, com foto e assinatura, para comprovar a execução sem papel | RF40, RF41 |
| A01/A02 | Como parte da transação, quero que a nota fiscal e o manifesto de transporte sejam emitidos ao fechar a operação | RF44, RF45 |
| A07 | Como administrador, quero que cada operação seja restrita ao perfil autorizado para que um participante não execute ação de outro | RF15, RF16 |

## 3 Requisitos funcionais por módulo

| Módulo | Abrangência | Qtde. |
|---|---|---|
| Identidade e acesso | Cadastro, autenticação, perfis de atuação e autorização por papel | 7 |
| Publicação da oferta | Registro do lote, materiais, preço, janelas de disponibilidade e foto | 8 |
| Descoberta da oferta | Mapa, filtros por material, quantidade e região, expansão do marcador | 6 |
| Negociação e compra | Preço fixo, contraproposta, rodadas de negociação e aceite | 7 |
| Logística e execução | Modalidade de entrega, contratação de frete, rotas e registro em campo | 10 |
| Financeiro e documentação | Comissão, nota fiscal, manifesto de transporte e certificado | 6 |
| Comunicação | Conversa vinculada à transação e notificações | 5 |
| Indicadores e reputação | Painéis de volume e avaliação entre participantes | 4 |
| Conformidade e auditoria | Consentimento, trilha de auditoria e retenção de dados | 3 |

## 4 Requisitos críticos: situação ao fim da etapa 2

| RF | Requisito | Situação ao fim desta etapa |
|---|---|---|
| RF44, RF45 | Emissão automática de nota fiscal e manifesto | Implementada ao fim do pagamento, com provedor simulado; emissão oficial depende de certificado e credenciamento |
| RF17 | Foto obrigatória do resíduo | Não atendida; depende de armazenamento externo de arquivos |
| RF19, RF20 | Janelas de disponibilidade com modalidade logística | Atendida; a janela orienta o agendamento sem bloquear a compra |
| RF07, RF40, RF41 | Rotas e registro de execução em campo | Parcial; recebimento confirmado com foto, rotas e registro pelo aplicativo pendentes |
| RF54, RF55 | Consentimento e trilha de auditoria | Não atendidos |

## 5 Requisitos não funcionais por categoria

| Categoria | Exemplo representativo |
|---|---|
| Usabilidade e interface | A descoberta de oferta deve ocorrer em no máximo três interações a partir do mapa |
| Desempenho e capacidade | A listagem de ofertas deve responder em menos de dois segundos com até mil registros ativos |
| Segurança | Senhas protegidas por função de derivação de chave; toda operação restrita ao papel autorizado |
| Conformidade legal | Tratamento de dados pessoais conforme a legislação vigente, com consentimento registrado |
| Arquitetura e infraestrutura | Separação entre serviço de aplicação, interface web e aplicativo móvel |
| Qualidade e evolução | Cobertura de testes automatizados sobre as regras de negócio do serviço de aplicação |

## 6 Casos de uso

A Figura 1 consolida as histórias do Quadro 4 em diagrama de casos de uso, restrito aos três perfis que operam a transação e aos sistemas externos que ela aciona. A cooperativa e seus membros (A04 a A06) não aparecem como atores próprios porque, no modelo implementado, a cooperativa recebe os papéis de compradora e de transportadora e herda os casos de uso desses perfis. O pagamento inclui a emissão documental: não há caminho que conclua uma compra paga sem gerar a nota fiscal e o manifesto.

![Diagrama de casos de uso](img/tcc-casos-de-uso.png)

## 7 Funcionalidades por objetivo específico

| Objetivo específico | Funcionalidades | Situação |
|---|---|---|
| Modelar o domínio de negócio | Entidades de oferta, material, janela de disponibilidade, transação, pagamento e documento; três perfis de atuação; máquina de estados da oferta (Figura 3) | Concluído |
| Projetar a arquitetura distribuída | Serviço de aplicação, interface web, aplicativo móvel e persistência separados (Figura 2) | Concluído |
| Implementar negociação e contratação de frete | Três modelos de preço; proposta e contraproposta em rodadas; aceite do vendedor inclusive no preço fixo; aviso aos demais interessados; quem faz o transporte definido em cada janela (transportadora, comprador ou vendedor), com frete calculado pelo sistema e confirmado pelo vendedor; aceite do frete pela transportadora | Concluído |
| Construir a descoberta em mapa | Um marcador por empresa, com contagem de ofertas; painel com perfil e catálogo; card de compra aberto a partir do catálogo; filtros do mapa | Concluído; correção do filtro do mapa pendente |
| Desenvolver o aplicativo móvel | Acesso à API, autenticação com armazenamento seguro, navegação por papel e tema; mapa de ofertas, compra, pagamento, documentos, cadastro de resíduo, fretes e rota da transportadora, mensagens, relatórios, notificações e perfil | Concluído em 03/11/2026, na branch `Dev` |
| Levantar documentos e avaliar a viabilidade da emissão | NF-e e manifesto de transporte caracterizados; exigências de certificado e credenciamento documentadas (Seção 5.3.2) | Concluído |
| Implementar a emissão documental e validar por cenários | Emissão da NF-e, do manifesto e do DANFE ao fim do pagamento; cenários de uso (Seção 5.5) | Concluído em ambiente simulado |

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
| Render e HostGator | Hospedagem | Plano gratuito para o serviço e hospedagem compartilhada já disponível para interface e banco; limites discutidos na Seção 5.2.4 |

## 9 Estados da oferta de resíduo

O ciclo de vida da oferta é governado por uma máquina de estados declarada no serviço, representada na Figura 3. Cada transição só é aceita a partir de estados determinados, e o serviço recusa as demais, de modo que nenhum cliente consegue, por exemplo, concluir uma coleta que não foi agendada. O pagamento atua como portão: o vendedor aceita a compra, o comprador escolhe a modalidade de entrega e paga, e só então a entrega avança.

![Estados da oferta de resíduo](img/tcc-estados-da-oferta.png)
