# 15 Teste de usabilidade com usuários

O teste verifica se uma pessoa de empresa consegue, **sem ajuda**, percorrer o fluxo principal do Rota Verde —
encontrar uma oferta, comprar, pagar e obter os documentos — e quanto isso custa em tempo, erros e satisfação.
Os resultados entram na seção 6.3 do TCC.

## 1 O que se mede

As três medidas seguem a definição de usabilidade da ISO 9241-11.

| Medida | Pergunta | Como se mede |
|---|---|---|
| Eficácia | A pessoa conclui a tarefa? | Taxa de sucesso por tarefa: sem ajuda, com ajuda, não concluiu |
| Eficiência | Com quanto esforço? | Tempo por tarefa, erros e pedidos de ajuda |
| Satisfação | Como ela avalia a experiência? | Questionário SUS (0 a 100) e perguntas abertas |

O SUS (System Usability Scale, Brooke, 1996) tem 10 afirmações; a média de referência de outros sistemas fica em
torno de 68.

## 2 Participantes

**6 participantes, 2 por perfil** (geradora, compradora, transportadora). Nielsen e Landauer (1993) mostraram que
cerca de 5 usuários já revelam a maior parte dos problemas de usabilidade de uma interface.

- **Quem serve:** pessoas que lidam com compra, venda, estoque ou logística de materiais, de preferência em empresas
  que geram, compram ou transportam resíduo. Colegas de curso só em último caso, declarado como limitação.
- **Quem não serve:** os autores e quem acompanhou o desenvolvimento ou já usou o sistema.
- **Sem guia antes:** o participante não vê guia nem vídeo antes do teste. O teste mede se a interface se explica
  sozinha.
- Cada pessoa aparece só pelo código (P1 a P6), nunca pelo nome.

## 3 Termo de consentimento

> **Termo de Consentimento Livre e Esclarecido**
>
> Você está sendo convidado(a) a participar de um teste de usabilidade da aplicação Rota Verde, parte do Trabalho de
> Conclusão de Curso de João Vitor de Matos Santos e Pedro Henrique Ferreira Gonzaga, sob orientação da Prof.ª Cleia
> Marcia Gomes Amaral (PUC Minas).
>
> **O que acontece:** você vai realizar algumas tarefas na aplicação, falando em voz alta o que pensa, e depois
> responder a um questionário. A sessão dura cerca de 30 minutos. Quem está sendo avaliado é o sistema, não você.
>
> **Seus dados:** você será identificado(a) apenas por um código (P1, P2…). As contas usadas no teste são de
> demonstração, e nenhum dado pessoal seu é cadastrado. Se houver gravação de tela, ela registra só a aplicação, é
> usada apenas para a análise e é apagada ao fim do trabalho.
>
> **Sua participação é voluntária:** você pode desistir a qualquer momento, sem explicar o motivo. Não há custo nem
> pagamento.
>
> ( ) Li e concordo em participar. ( ) Autorizo a gravação da tela durante o teste.

Confirmar com a orientadora se o teste precisa passar pelo Comitê de Ética (a Resolução CNS nº 510/2016 dispensa de
registro a pesquisa de opinião com participantes não identificados).

## 4 Roteiro da sessão

Moderador: João (QA). Ambiente e observação: Pedro (infraestrutura).

**Antes de cada sessão:**

- [ ] Acordar a API no Render uns 2 minutos antes (o plano gratuito dorme após 15 minutos parado).
- [ ] Contas de teste por perfil, com dados fictícios.
- [ ] Ofertas cadastradas no mapa, incluindo uma de papelão.
- [ ] Estado que cada tarefa pressupõe já preparado (ex.: compra aceita antes da C3).
- [ ] Planilha de observação aberta; gravação de tela pronta, se autorizada.

**Durante (cerca de 30 minutos):**

1. Boas-vindas e termo (3 min).
2. Parte A do questionário — perfil (2 min).
3. Cenário do perfil (1 min). Ex.: "Você trabalha nas compras de uma recicladora em Belo Horizonte e precisa de papelão".
4. Tarefas, pensando em voz alta (15 a 20 min). O moderador não ensina; se pedirem ajuda, devolve "O que você
   tentaria?". Depois de 3 minutos travado ou 2 pedidos de ajuda, ajuda — a tarefa conta como **concluída com ajuda**.
   Desistência ou mais de 5 minutos: **não concluída**.
5. Partes B, C e D do questionário (5 min), logo após as tarefas.
6. Conversa final (3 min).
7. Passar as anotações para a planilha no mesmo dia.

## 5 Tarefas

| ID | Perfil | Como é dita ao participante | Concluída quando |
|---|---|---|---|
| C1 | Compradora | Encontre uma oferta de papelão e veja quem está vendendo. | O painel da empresa está aberto com a oferta visível |
| C2 | Compradora | Compre essa oferta pelo preço anunciado, para retirar no sábado. | A compra aparece aguardando o vendedor |
| C3 | Compradora | O vendedor aceitou. Pague a compra com Pix. | O pagamento aparece confirmado |
| C4 | Compradora | Baixe a nota fiscal dessa compra. | O DANFE em PDF está aberto |
| G1 | Geradora | Anuncie 200 kg de papelão a R$ 90, com retirada no sábado de manhã. | A oferta aparece no mapa |
| G2 | Geradora | Uma empresa quer comprar seu plástico. Aceite a venda. | A compra aparece aceita |
| G3 | Geradora | Confira a nota fiscal de uma venda já paga. | O DANFE está aberto |
| T1 | Transportadora | Encontre um frete disponível e ofereça seu preço para fazê-lo. | A proposta de frete aparece enviada |
| T2 | Transportadora | Veja em que situação estão as suas propostas de frete. | A pessoa aponta a situação de uma proposta |
| X1 | Todos | Mande uma mensagem para a outra empresa sobre a coleta. | A mensagem aparece na conversa da transação |
| X2 | Todos | Mude o sistema para o tema escuro. | A tela fica no tema escuro |

Planilha de observação, uma linha por participante e tarefa:

| Participante | Tarefa | Resultado | Tempo (s) | Erros | Pedidos de ajuda | Observação |
|---|---|---|---|---|---|---|
| P1 | G1 | sem ajuda / com ajuda / não concluiu | | | | |

Conta como **erro** cada ação que desvia do caminho da tarefa. O tempo começa ao fim da leitura da tarefa e para
quando a pessoa diz "terminei" ou desiste.

## 6 Questionário

### Parte A — Perfil

1. Perfil: gera / compra / transporta resíduo / nenhum deles.
2. Função na empresa.
3. Faixa de idade: até 24 / 25–34 / 35–44 / 45–54 / 55 ou mais.
4. Como sua empresa negocia resíduos hoje: telefone / mensagens / e-mail / plataforma / não negocia / outro.
5. Frequência de uso de sistemas de compra ou venda pela internet no trabalho: nunca / raramente / mensalmente /
   semanalmente / diariamente.

### Parte B — SUS

Escala de 1 (discordo totalmente) a 5 (concordo totalmente). **Não mudar a ordem nem o sentido das frases.**

1. Eu acho que gostaria de usar o Rota Verde com frequência.
2. Achei o Rota Verde desnecessariamente complexo.
3. Achei o Rota Verde fácil de usar.
4. Acho que precisaria da ajuda de um técnico para conseguir usar o Rota Verde.
5. Achei que as funções do Rota Verde estão bem integradas.
6. Achei que o Rota Verde tem muitas inconsistências.
7. Imagino que a maioria das pessoas aprenderia a usar o Rota Verde rapidamente.
8. Achei o Rota Verde muito trabalhoso de usar.
9. Eu me senti muito confiante usando o Rota Verde.
10. Precisei aprender muitas coisas antes de conseguir usar o Rota Verde.

### Parte C — O Rota Verde especificamente (1 a 5)

1. O mapa facilitou encontrar ofertas perto de mim.
2. O painel da empresa me deu informação suficiente para decidir comprar.
3. Entendi quanto ia pagar, incluindo frete e comissão, antes de confirmar.
4. Escolher a data da coleta pelas janelas do vendedor foi mais fácil do que combinar por mensagem.
5. A geração automática da nota fiscal e do manifesto reduziria o trabalho da minha empresa.
6. Eu confiaria no Rota Verde para negociar resíduos de verdade.

### Parte D — Abertas

1. O que você mais gostou no Rota Verde?
2. O que mais atrapalhou ou confundiu você?
3. O que falta para sua empresa usar o Rota Verde no dia a dia?
4. Mais algum comentário?

## 7 Análise

**SUS por participante:** nos itens ímpares soma-se (resposta − 1); nos pares, (5 − resposta). A soma (0 a 40)
multiplicada por 2,5 dá a nota de 0 a 100. A nota do sistema é a média; com 6 participantes, apresentar a média com o
menor e o maior valor, sem conclusão estatística.

**Para o TCC (seção 6.3, até uma página):**

- Quadro 5 — resultado por participante: perfil, tarefas concluídas sem ajuda, tempo total e nota SUS.
- Figura 6 — nota SUS de cada participante, com a média e a linha de referência em 68.
- Discussão dos problemas encontrados, por severidade (Nielsen: 0 não é problema, 1 cosmético, 2 pequeno, 3 grande,
  4 impede concluir). Problemas de severidade 3 ou 4 viram issue e a correção entra como resultado.

## 8 Dados coletados

As sessões ocorreram entre 23/10/2026 e 03/11/2026, com seis participantes. As respostas anonimizadas, a planilha
com o cálculo da nota SUS e os resultados estão na pasta [`15-teste-de-usabilidade`](15-teste-de-usabilidade/). No
TCC, o resultado por participante está no Quadro 4 e na Figura 6 da Seção 6.3.

## Referências

- BROOKE, J. SUS: a quick and dirty usability scale. In: JORDAN, P. W. et al. (ed.). *Usability evaluation in
  industry*. London: Taylor & Francis, 1996. p. 189-194.
- INTERNATIONAL ORGANIZATION FOR STANDARDIZATION. *ISO 9241-11:2018*: ergonomics of human-system interaction: part
  11: usability: definitions and concepts. Genebra: ISO, 2018.
- NIELSEN, J.; LANDAUER, T. K. A mathematical model of the finding of usability problems. In: CONFERENCE ON HUMAN
  FACTORS IN COMPUTING SYSTEMS, 1993, Amsterdam. *Proceedings* [...]. New York: ACM, 1993. p. 206-213.
