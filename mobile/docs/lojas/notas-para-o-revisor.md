# Notas para o revisor das lojas e riscos de reprovação

Dois assuntos neste arquivo: o **texto que vai no campo de notas do revisor**
(App Store Connect: *App Review Information › Notes*; Google Play Console:
*App content › App access*) e a **lista honesta do que pode fazer a loja
reprovar**, com o que fazer em cada caso.

> **Nenhuma senha nem e-mail de conta de teste fica neste arquivo nem no git.**
> As credenciais vão direto nos campos da loja. Os trechos **[PREENCHER]** são
> do João.

---

## 1. Texto para o campo de notas (em inglês, é o que o revisor lê)

```
Rota Verde is a B2B marketplace for recyclable waste (companies, cooperatives and
carriers in Brazil). Sellers list a lot, buyers find it on a map and buy or make an
offer, and carriers deliver it. The app is in Brazilian Portuguese.

HOW TO SIGN IN
Use the demo accounts below (the app requires an account; sign-up asks for a
Brazilian CPF/CNPJ, so please use these instead of creating one):
  Buyer + seller:  [PREENCHER e-mail] / [PREENCHER senha]
  Carrier:         [PREENCHER e-mail] / [PREENCHER senha]
The accounts contain demo data only.

WHAT TO TRY
1. Buyer: open the "Mapa" tab, tap a lot, buy at the listed price or send an offer,
   pick a pickup window. Then, in the "Comprar" tab (my purchases), the payment is
   held in escrow until the buyer confirms receipt (purchase > "Confirmar
   recebimento", with a photo).
2. Seller: "Vender" tab > register a waste lot.
3. Carrier: "Rota" tab > open a trip in transit > "Compartilhar posição" (share
   position), accept the consent text and the system location prompt. The buyer
   sees the position at "Comprar" > the purchase > "Onde está a carga".
4. Messages: each delivery has a private chat between the parties of that
   operation only (there is no public feed or search for people).

REPORTING (user-generated content): long-press a message from the other party, or
tap the flag icon at the top of the chat; "Denunciar anúncio" at the bottom of a
listing card; "Denunciar empresa" in a company profile. The app opens the user's
e-mail app with a ready report addressed to our team (contato@rotaverde.com.br),
which we answer. There is no public content to moderate: everything is between
the parties of one operation.

PAYMENTS ARE SIMULATED. The payment provider integration is not live yet: every
payment and tax document screen shows a "SIMULADO" tag. No real money moves, no
card number is entered, and the app sells no digital goods (no in-app purchase).
Waste is a physical good, delivered outside the app.

LOCATION (background): only the carrier role, only when the carrier chooses to share
the position of a delivery in progress. It keeps running with the screen locked
because the carrier is driving; Android shows a persistent notification and iOS shows
the blue status bar. Only the last position is stored and only the buyer of that
delivery can see it. Nothing is read outside this sharing. We do not request
"always" location (no ACCESS_BACKGROUND_LOCATION on Android).

ACCOUNT DELETION: More > Settings > Privacy > "Excluir minha conta".
Privacy policy: [PREENCHER URL]. Support: contato@rotaverde.com.br.

The first request after the server has been idle can take up to a minute while it
wakes up; the app shows "Acordando o servidor" meanwhile. Please wait.
```

> Se a **rota de exclusão de conta não estiver no ar** na data do envio, **tire a
> linha de exclusão** do texto acima e não envie à Apple: ela reprova (item 3).
> Se o **servidor continuar adormecendo**, deixe o último parágrafo; melhor ainda,
> resolva (item 4).

### Para a Google Play (campo "Acesso ao app")

Marque **"Todas ou algumas funcionalidades estão restritas"** e informe as mesmas
credenciais e instruções. Em **Declaração de permissões** (localização) use a
justificativa e o roteiro de vídeo da seção 4 de `fichas-das-lojas.md`.

### O papel de administração

O painel de administração está dentro do aplicativo (só abre para contas com esse
papel; o servidor confere o papel em toda rota). **Decisão do João (item 0m de
*Pendências e Decisões*):**

- **Recomendado: não dar ao revisor uma conta de administrador.** O papel não é
  oferecido no cadastro público; é de uso interno da equipe. Descreva isso nas
  notas e, **se o revisor pedir**, mostre num vídeo ou crie uma conta de
  administrador de demonstração naquele momento (dados de mentira, nunca os
  reais: o administrador vê e-mail, telefone e endereço de todas as contas e
  exporta CSV).
- **Alternativa:** compilar o app sem o modo de administração (exige uma
  configuração de compilação que **ainda não existe**).

Não crie a conta de administrador de demonstração antes de decidir: ela enxerga
tudo o que a plataforma tem.

---

## 2. Riscos de reprovação (do mais provável ao menos)

| # | Risco | Loja | O que acontece | O que fazer |
|---|---|---|---|---|
| 1 | **Pagamentos "SIMULADOS"** | Apple (2.1, aplicativo incompleto), Google | Um aplicativo que se diz demonstração pode ser recusado como "não final" | Explicar nas notas (feito acima), **ou** só enviar quando houver provedor de pagamento real. Decisão do João, item 0ad |
| 2 | **Sem exclusão de conta no servidor** | Apple (5.1.1(v)), Google | Reprovação certa: o app cria conta e precisa permitir excluir | Pôr `DELETE /users/me` no ar (item 0ab); o app já tem a tela |
| 3 | **Conversa: bloquear só liga com o servidor** | Apple (1.2, conteúdo gerado por usuário) | A Apple exige filtro, **denúncia**, **bloqueio** e contato publicado quando há mensagens entre usuários | **Denunciar existe** (mensagem, conversa, anúncio e empresa; abre o e-mail pronto para a equipe, que **precisa responder e agir**). **Bloquear está pronto no app, escondido até o servidor anunciar `recursos.bloqueio`** (contrato em `contrato-do-servidor.md`); **enquanto o servidor não tiver a rota, não existe bloqueio**. Mitigação: o chat é privado entre as partes de uma operação, sem perfil público nem busca de pessoas |
| 4 | **Servidor que dorme** | Ambas | A primeira chamada leva até ~1 min; um revisor pode achar que o app travou | Manter o servidor acordado durante a revisão (plano pago ou um ping periódico) |
| 5 | **Localização em segundo plano** | Ambas | Exige justificativa, e a Play pede vídeo; revisor sem acesso à transportadora não vê o recurso | Texto e roteiro prontos em `fichas-das-lojas.md`; dar a conta de transportadora e uma viagem **em trânsito** de demonstração |
| 6 | **Política de privacidade sem URL pública** | Ambas | Recusa na triagem | Revisar e publicar `politica-de-privacidade.md` |
| 7 | **Conta de administrador de demonstração** | Ambas | Ver o painel exige a conta; sem ela o revisor pode alegar funcionalidade inacessível | Item 0m, seção 1 deste arquivo |
| 8 | **Login com a conta Google (#30)**, se for para o app | Apple (4.8) | Quem oferece login por terceiros precisa oferecer também o "Entrar com a Apple" | Hoje o app **não** tem login por terceiros; se entrar, planejar o "Entrar com a Apple" |
| 9 | **Teste fechado de 12 pessoas por 14 dias** | Google (conta pessoal nova) | Sem ele, a Play não libera a produção | Reunir os testadores cedo; conta de organização não tem essa regra |
| 10 | **Tela "Planos" com "R$ 99 /mês" e "Assinar plano Empresa"** | Apple (3.1.1, assinatura sem compra no app) | O app mostra um plano pago e um botão "Assinar", mas **não cobra nada** (os dois botões levam ao cadastro e a tela diz isso). Um revisor pode ler como assinatura fora do pagamento da loja | **Decisão do João (28/10/2026): o preço fica**, por ser paridade com a página inicial da web. O risco permanece: se a Apple reprovar por isso, a correção é pequena (tirar o preço e trocar "Assinar plano Empresa" por "Criar conta") |
| 11 | **API sem versão (#82)** | Operacional | Depois de publicado, mudar o formato da resposta derruba os aparelhos antigos | Versionar a API antes (tarefa #82); a tela de atualização obrigatória já está no app (item 0aa) |

## 3. O que **não** foi possível conferir neste ambiente

- **O projeto do Xcode não foi aberto.** O manifesto de privacidade foi registrado
  à mão no `project.pbxproj`; um erro ali aparece só no *Archive*.
- **Nenhum aparelho real** foi usado: GPS, câmera, serviço em primeiro plano e
  modo de fundo foram testados só com GPS e câmera de mentira. O pacote de
  release (com R8) foi aberto num emulador Android.
- O **pacote `.aab`** não foi gerado aqui: o Flutter avisou que não conseguiu
  "tirar os símbolos de depuração" (falta uma ferramenta do Android neste
  computador); o **APK de release** foi gerado e aberto. Gere o `.aab` numa
  máquina com `flutter doctor` sem pendências.
- As **fichas** e a **política** são rascunhos: ninguém as revisou.
