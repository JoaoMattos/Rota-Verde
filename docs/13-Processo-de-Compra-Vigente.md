# 13 Processo de Compra — especificação vigente

> **Versão 2, revisada em 13/09/2026.** Substitui qualquer descrição anterior do
> processo de compra. Diagrama de origem:
> `docs/Processo de compras Rota-Verde.drawio`.
>
> **O diagrama prevalece.** Onde o código divergir, é o código que deve alcançar
> o diagrama. Onde a função não existir, ela deve ser criada — a meta é o
> processo de compra e venda rodando **inteiro** no sistema.

## Fluxo

```mermaid
flowchart TD
    I([Início]) --> C[Card de resíduo]
    C --> P{Preço fixo ou<br/>variável?}
    P -->|Fixo| D[Escolha da data e hora]
    P -->|Variável| S[Solicitação de preço]
    S --> A{Aceitou?}
    A -->|Sim| NA[Notificação:<br/>preço aceito] --> D
    A -->|Não| NR[Notificação:<br/>preço recusado] --> T{Tentar outra<br/>proposta?}
    T -->|Sim| S
    T -->|Não| I
    D --> VA{O vendedor<br/>aceitou a compra?}
    VA -->|Não| I
    VA -->|Sim| TT[Comprador escolhe<br/>o tipo de transporte]
    TT -->|Retirada| FE[Finalização da entrega]
    TT -->|Entrega| QE{Pelo comprador ou<br/>por transportadora?}
    QE -->|Comprador| FE
    QE -->|Transportadora| CT[Card de transporte<br/>automático]
    CT --> PT{Fixo ou variável<br/>de transporte?}
    PT -->|Fixo| OA[Notificação:<br/>operação aceita]
    PT -->|Variável| ST[Solicitação de preço] --> AT{Aceitou?}
    AT -->|Sim| OA
    AT -->|Não| NRT[Notificação de recusa] --> TT2{Tentar outra?}
    TT2 -->|Sim| ST
    OA --> ESP[Pop-up minimizado<br/>fluxo NÃO trava] --> FE
    FE --> PG[Pagamento real]
    PG --> MC[Compra concluída]
    MC --> QM{Enviar mensagem<br/>ao vendedor?}
    QM -->|Sim| CH[Chat]
    QM -->|Não| FIM[Segue em A Minha Rota]
    CH --> FIM
    FIM --> F([Fim])
```

## O que mudou em relação à versão anterior

### 1. O vendedor aceita a compra, inclusive no preço fixo

Depois que o comprador escolhe data e hora, **o vendedor precisa aceitar**.

A razão é de negócio: ele pode olhar o destino e concluir que é longe demais ou
que não compensa. A decisão é dele.

Recusando, o fluxo volta ao início e o card permanece disponível.

**Divergência:** hoje o preço fixo fecha na hora, sem aprovação nenhuma.

### 2. O card só sai do ar quando o vendedor aceita alguma proposta

Proposta pendente **não** retira o card. Vários compradores concorrem, e o
vendedor escolhe — inclusive pela localização.

Ao aceitar uma, o card sai do ar e os demais compradores recebem uma mensagem
informando que a venda foi para outra empresa. A mensagem deve ser acolhedora,
não um aviso seco.

**Divergência:** a mensagem aos demais não existe.

### 3. Preço do frete definido pelo vendedor

Na **criação do card de venda**:

- o sistema calcula e exibe uma **sugestão** de preço de frete
- informar o preço é **obrigatório**
- escolher **ao menos uma modalidade** de entrega é **obrigatório**
- o preço aparece **no card** para o comprador
- o card indica se há retirada e/ou entrega por terceiro
- o valor sai do total final da venda; com entrega terceirizada, o preço final
  da compra aumenta

**Divergência:** não existe.

### 4. Pagamento real

Assim que o vendedor aceita a data e hora, abre em Minhas Compras uma segunda
tela de pagamento.

Meios exigidos: **Pix, cartão de crédito e cartão de débito**.

A integração com provedor fica isolada atrás de uma camada própria, para ser
conectada depois sem reescrever o fluxo.

**Divergência:** não existe nada.

### 5. Comissão passou de 2+2+1 para 1+1+1

| Fatia | Antes | Agora |
|---|---|---|
| Compra | 2% | **1%** |
| Venda | 2% | **1%** |
| Transporte | 1% | **1%** |

**Divergência:** `api/src/compras/compras.service.ts:722-724` aplica `0.02`,
`0.02` e `0.01`. Enquanto não for corrigido, a plataforma cobra o dobro do
previsto sobre compra e venda.

### 6. Agenda cruzada na escolha do horário

A disponibilidade do vendedor é cruzada com a agenda do comprador, no modelo do
Google Agenda, para evitar proposta em horário que já tem conflito dos dois
lados.

**Decisão:** integrar a **API do Google Agenda**, em vez de construir calendário
próprio.

### 7. Espera não bloqueante da transportadora

Enquanto a transportadora não responde, fica um pop-up minimizado e o usuário
segue operando. O fluxo não trava.

### 8. Chat com lista lateral

A tela de chat tem lista lateral de compradores e vendedores, com selo de
**"Novo"** em cada conversa ainda não aberta.

### 9. A operação continua em "A Minha Rota"

O fim do fluxo de compra não é o fim da operação: ela permanece em andamento na
rota do participante.

## Situação por etapa

| Etapa | Situação |
|---|---|
| Modelo de preço | ✅ |
| Negociação com card no ar | 🟡 falta a mensagem aos demais |
| Modalidade por janela | ✅ |
| Cruzamento de agendas | ⛔ |
| **Aceite da compra pelo vendedor** | ⛔ |
| Tipo de transporte | 🟡 |
| **Preço do frete pelo vendedor** | ⛔ |
| Espera não bloqueante | ⛔ |
| **Pagamento real** | ⛔ |
| **Comissão 1+1+1** | ⛔ |
| Lista lateral do chat com selo | ⛔ |
