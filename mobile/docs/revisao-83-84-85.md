# Revisão mobile #83–#85

Base: `Dev`, commit `8e8d5b4`. Sem alterações em `api/`.

## #83 — cooperativa e papéis múltiplos

Escolhido **seletor de papel**, em vez de unir destinos: mantém a barra em até
cinco posições e explicita a atuação atual. Cooperativa possui Início e Mais;
comprador e transportadora são papéis separados, fornecidos pela API. Nenhuma
permissão de gerador foi acrescentada implicitamente.

O seletor oferece os papéis concedidos **exceto `cooperativa`** quando a
conta tem outro papel: sozinha, ela só tem Início e Mais. Revisão de
24/09/2026: como o servidor devolve `['cooperativa', 'comprador',
'transportadora']`, abrir em `roles.first` colocava a cooperativa numa barra
sem telas de trabalho. Agora ela abre no primeiro papel operacional, e a
escolha feita no seletor é lembrada entre aberturas, por usuário. Um papel
salvo que a conta não tem mais é ignorado.

Trocar de papel limpa o histórico
e o estado do conjunto anterior, impedindo reuso de uma tela de outro papel.
Dentro do mesmo papel, IndexedStack continua preservando as abas. Mudanças
de usuário ou da lista de papéis atualizam a navegação. Papéis desconhecidos
continuam lançando UnknownRoleException.

## #84 — despertar e timeout

> **Revisão de 24/09/2026.** O despertar era feito uma vez por processo. No
> celular o processo vive horas em segundo plano e a Render dorme após 15
> minutos sem tráfego: quem voltava ao app depois disso encontrava o servidor
> dormindo, sem o aviso e com o limite curto. Agora o cliente guarda o
> horário da última resposta do servidor e volta a acordá-lo quando passam
> **14 minutos** sem contato. Qualquer resposta, inclusive 4xx, conta como
> contato. Testes em `test/core/api/wakeup_idle_test.dart`, com relógio
> injetado.

Medições em 20/09/2026, horário de São Paulo. Rota: GET público
`https://rota-verde-api.onrender.com/api/documentos/provedor`, sem credenciais.

| Rodada | Horário | HTTP | Total (s) | Até primeiro byte (s) |
|---|---|---|---|---|
| Inicial, ociosidade anterior desconhecida | resposta 23:09:51 | 200 | 21,746602 | 21,745799 |
| Aquecida | resposta 23:09:52 | 200 | 0,646598 | 0,646548 |
| Aquecida | resposta 23:09:52 | 200 | 0,272722 | 0,272673 |
| Após 16min20s sem chamadas deste trabalho | início 23:26:12 | 200 | 22,707114 | 22,706818 |
| Aquecida | início 23:26:35 | 200 | 0,268814 | 0,268568 |
| Aquecida | início 23:26:35 | 200 | 0,615913 | 0,615737 |

Comando: `curl.exe -sS --max-time 180 -o NUL -w "%{time_total}" URL`;
a coleta também registrou DNS, conexão, primeiro byte e status. Na segunda
rodada o Content-Type foi `application/json; charset=utf-8` nas três respostas.

Limite de despertar: **50 s por tentativa**, calculado como duas vezes o
maior tempo medido (45,414228 s), arredondado para cima em dezenas. Até duas
tentativas públicas, portanto até 100 s de preparo; depois, 30 s para a
operação. A margem é uma política conservadora, não garantia estatística.

**Limitação:** nenhuma amostra excedeu 30 s; o estouro original não foi
reproduzido. A segunda rodada é compatível com despertar, mas não houve acesso
ao estado da instância no painel nem controle sobre tráfego de outros clientes.
A [Render](https://render.com/docs/free) informa suspensão após 15 minutos
sem tráfego e despertar em cerca de um minuto; a repetição limitada cobre
também um despertar mais lento que as amostras, sem repetir uma escrita.

Um GET público prepara a primeira chamada de cada ApiClient. Não envia token,
não segue redirecionamentos e é compartilhado por chamadas concorrentes. O
aviso Acordando o servidor e o progresso são apresentados pelo AuthGate,
inclusive durante restauração e formulários de autenticação. Há no máximo
duas tentativas desse GET. Nenhuma operação de negócio é repetida.

O limite de operações depois do preparo continua sendo 30 segundos. Falhas
de rede são NetworkException; erros de regra preservam status e mensagem.
Um timeout aborta o transporte. Falha de rede na restauração é exibida sem
apagar as credenciais salvas; isso não autentica a conta offline.

## #85 — contrato monetário

Escolhido o caminho 1: um teste compara os nomes de saída das chamadas
paraReais na API com MoneyCodec. É a menor alteração que expõe uma omissão
no contrato, sem mudar endpoints nem a unidade usada pela web.

O scanner de teste reconhece propriedades, condicionais e aninhamento usados
nos serializers atuais. Chamadas numéricas sem campo identificável reprovam
para revisão explícita. Não substitui análise de tipos TypeScript nem cobre
serialização que dispense paraReais. Comentários/strings e formatadores de
texto não são tratados como campos numéricos. Os nomes genéricos de memoria
continuam restritos a esse contexto.

Testes adicionais cobrem campo novo/renomeado, memória realmente aninhada,
valores nulos, pesos/fatores intactos e ida/volta de todos os campos existentes.
Nenhum cálculo financeiro foi acrescentado ao aplicativo.

## Verificação

Flutter 3.44.4 e Dart 3.12.2, conforme `.fvmrc`.
Comandos de entrega: `flutter pub get`, `flutter analyze` e `flutter test`.
Resultado: dependências resolvidas, análise sem avisos e 87 testes passando
(71 existentes mais 16 novos). Nenhum teste anterior foi removido.
Sem validação em aparelho físico ou emulador nesta revisão.
