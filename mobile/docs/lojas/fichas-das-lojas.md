# Fichas das lojas: Rota Verde

Textos prontos para colar na **Google Play Console** e na **App Store Connect**,
em português do Brasil. **São rascunhos para o João revisar**: nada aqui foi
enviado a loja nenhuma.

Tudo o que o texto afirma sobre o aplicativo é **verdade hoje no código** (e as
exceções estão marcadas com ⚠). Se uma funcionalidade mudar, o texto muda junto.

---

## 1. Identificação

| | Google Play | App Store |
|---|---|---|
| Nome | **Rota Verde** (até 30 caracteres) | **Rota Verde** (até 30 caracteres) |
| Subtítulo | , | **Resíduo vira negócio** (até 30) |
| Identificador | `br.com.rotaverde.rota_verde` | `br.com.rotaverde.rotaVerde` |
| Categoria | **Negócios** | **Negócios** (secundária: Utilitários) |
| Idioma | Português (Brasil) | Português (Brasil) |
| Contato | `contato@rotaverde.com.br` | `contato@rotaverde.com.br` |
| Política de privacidade | **URL pública (pendente)** | **URL pública (pendente)** |
| Preço | Grátis, sem compras no app | Grátis, sem compras no app |
| Anúncios | **Não contém** | , |

> ⚠ O aplicativo **não vende nada dentro dele pela loja**: os pagamentos entre
> empresas são da plataforma (e hoje são **simulados**, com a tarja SIMULADO).
> Por isso não há compra no app (IAP) a declarar. Se o pagamento real entrar, a
> Apple pode perguntar por quê: mercadoria física e serviço prestado fora do
> app podem usar meio de pagamento próprio (diretriz 3.1.3), mas vale conferir
> na época.

---

## 2. Textos

### Descrição curta (Google Play, até 80 caracteres)

> Compre, venda e transporte resíduos recicláveis com pagamento seguro.

### Texto promocional (App Store, até 170 caracteres)

> Resíduo vira negócio: anuncie lotes, compre pelo mapa, acompanhe a entrega e confirme o recebimento. O valor fica em custódia até a carga chegar.

### Descrição completa (as duas lojas, até 4000 caracteres)

```
O Rota Verde é o marketplace de resíduos recicláveis para empresas, cooperativas e transportadoras: quem gera o material anuncia o lote, quem compra encontra pelo mapa, e quem transporta pega o frete. Tudo na mesma conta, no mesmo lugar.

PARA QUEM VENDE
• Anuncie o lote com o tipo e a quantidade do material, o preço do lote inteiro e as janelas de retirada.
• Receba propostas, aceite ou recuse, e acompanhe cada venda em andamento.
• Inicie a entrega quando o pagamento estiver em custódia.

PARA QUEM COMPRA
• Veja os lotes disponíveis no mapa, com filtros por material, região, quantidade e modalidade de entrega.
• Compre pelo preço anunciado ou envie uma proposta.
• O valor fica em custódia: só é liberado ao vendedor quando você confirma o recebimento, com a foto do material.
• Acompanhe onde está a carga, quando a transportadora compartilha a posição.

PARA QUEM TRANSPORTA
• Veja os fretes abertos, aceite e acompanhe as viagens da sua rota.
• Compartilhe a posição com o comprador só durante a entrega, quando você escolher.

MAIS
• Conversa por entrega, com foto, entre as partes da operação.
• Documentos da compra (NF-e e MTR) e relatórios do que foi recolhido.
• Notificações dentro do aplicativo e modo claro, escuro ou do aparelho.
• Sem sinal, mensagens, a confirmação de recebimento e o início da entrega ficam guardados no aparelho e são enviados quando a conexão voltar.

TRANSPARÊNCIA
• Os pagamentos e os documentos fiscais exibem a tarja SIMULADO enquanto não houver provedor real.
• Sua localização só é usada quando você escolhe compartilhar a posição numa entrega, e você pode parar a qualquer momento.
• Você pode excluir a sua conta pelo próprio aplicativo (Mais › Configurações › Privacidade).
```

> ⚠ **Frase da última linha:** só é verdadeira depois que o servidor tiver a rota
> de exclusão de conta (item 0ab de *Pendências e Decisões*). **Tire a frase se a
> rota não estiver no ar na data do envio.**
> ⚠ **Pagamentos e documentos "SIMULADOS":** a loja deve saber disso
> (`notas-para-o-revisor.md`); não escreva "pagamento real" em nenhum texto.

### Palavras-chave (App Store, até 100 caracteres, sem espaço depois da vírgula)

```
resíduos,reciclagem,marketplace,coleta,transporte,frete,cooperativa,compra e venda,sustentabilidade
```

### O que há de novo (primeira versão)

> Primeira versão do Rota Verde.

---

## 3. Classificação de conteúdo e público

| Pergunta | Resposta | Por quê |
|---|---|---|
| Violência, conteúdo sexual, drogas, jogos de azar | **Nenhum** | É um aplicativo de negócios |
| Conteúdo gerado por usuários | **Sim**: mensagens e fotos entre as partes de uma operação (conversa privada, não pública) | Chat por entrega |
| Compartilha localização | **Sim**, com a pessoa que comprou a carga, só durante a entrega | Posição da carga |
| Compras no app / assinaturas | **Não** | |
| Público | **Adultos (18+) / empresas** | Cadastro com CPF ou CNPJ; operação comercial |
| Feito para crianças | **Não** | |

Classificação etária sugerida: **Google Play: 12+ / App Store: 17+ por conteúdo
gerado por usuário sem filtro** (a Apple classifica mensagens livres entre
usuários como "conteúdo gerado por usuário"). Responda o questionário de cada
loja com as respostas acima e aceite o que a loja calcular.

---

## 4. Permissões e justificativas

O app pede **só** estas permissões, e **só no momento em que a pessoa usa o
recurso**. Um teste (`test/loja/contrato_da_loja_test.dart`) confere que a lista
do Android e os textos do iOS não mudam sem alguém atualizar este arquivo.

| Permissão | Plataforma | Quando é pedida | Texto mostrado à pessoa (iOS) |
|---|---|---|---|
| Localização precisa e aproximada, **durante o uso** | Android e iOS | Quando a transportadora toca em "Compartilhar posição" e aceita o consentimento | "A localização é usada só quando você escolhe compartilhar a posição durante uma entrega: o comprador vê onde a carga está. Você pode parar a qualquer momento." |
| Câmera | iOS (no Android a câmera do sistema é aberta, sem permissão do app) | Ao tirar a foto do material recebido ou de uma mensagem | "A câmera é usada para fotografar o material recebido e comprovar a entrega." |
| Galeria | iOS | Ao escolher uma foto | "A galeria é usada para escolher a foto do material recebido." |
| Serviço em primeiro plano de localização e notificações | Android | Enquanto o compartilhamento de posição está ligado | (aviso fixo do sistema: "Compartilhando a posição da entrega com o comprador") |
| Modo de fundo "localização" | iOS | Idem | (barra azul do sistema) |

**O app NÃO pede** a localização "o tempo todo" (`ACCESS_BACKGROUND_LOCATION`),
contatos, microfone, calendário, saúde nem rastreamento entre apps.

### Justificativa da localização em segundo plano (campo de texto das duas lojas)

> O Rota Verde conecta quem vende resíduos recicláveis, quem compra e quem
> transporta. Durante uma entrega, a transportadora pode escolher compartilhar a
> posição do aparelho com **o comprador daquela carga**, para ele saber quando o
> material chega. O compartilhamento é **opcional, ligado pela própria pessoa a
> cada viagem**, depois de ler e aceitar um texto que explica o que é enviado, a
> quem e por quanto tempo. Ele precisa continuar com a tela bloqueada ou com
> outro aplicativo aberto, porque a transportadora está dirigindo; por isso o
> aplicativo mantém um serviço em primeiro plano (Android) com aviso fixo, e usa
> o modo de fundo de localização (iOS) com a barra azul do sistema. **Só a
> última posição é guardada**, sem histórico do trajeto, é visível apenas ao
> comprador daquela entrega e é apagada quando a pessoa para de compartilhar ou
> quando a carga chega. O aplicativo **não** lê a localização fora desse
> compartilhamento.

**Roteiro do vídeo** (a Google Play pede um vídeo curto, no Android, mostrando o
uso em segundo plano):

1. Abrir o app como **transportadora**, em **Rota**, numa viagem **em trânsito**.
2. Tocar em **Compartilhar posição**: mostrar o texto do consentimento e tocar em
   **Aceitar e compartilhar**; conceder a permissão de localização no pedido do
   sistema.
3. Mostrar o estado **Compartilhando a posição**.
4. Voltar à tela inicial do aparelho e mostrar o **aviso fixo** na barra de
   notificações.
5. Abrir o app como **comprador** (outro aparelho ou conta) e mostrar a posição
   em **Comprar › detalhe da compra › Onde está a carga**.
6. Voltar à transportadora e tocar em **Parar de compartilhar**.

---

## 5. Segurança dos dados (Google Play) e Privacidade do app (App Store)

As respostas abaixo valem para as duas lojas e **batem com o manifesto de
privacidade do iOS** (`ios/Runner/PrivacyInfo.xcprivacy`). Marque "dados
**vinculados** à identidade da pessoa", "**não** usados para rastreamento" e
finalidade "**funcionalidade do app**" em todos.

| Dado | Coletado? | Compartilhado com terceiros? | Observação |
|---|---|---|---|
| Nome e e-mail | Sim (cadastro e perfil) | **Não** | Aparecem às partes de uma operação (vendedor, comprador, transportadora). O app **não coleta telefone**: mostra o telefone de contato da outra parte quando a conta dela (cadastrada pela web) o tem |
| Endereço | Sim (cadastro) | **Não** | O CEP é consultado num serviço público de CEP (AwesomeAPI) a partir do aparelho |
| CPF ou CNPJ, razão social | Sim (cadastro e documentos fiscais) | **Não** | "Outras informações de contato" |
| **Localização precisa** | Sim, **só** durante o compartilhamento da posição | **Não** (só o comprador daquela entrega vê) | Última posição apenas; apagada ao parar |
| Fotos | Sim (foto do recebimento e das mensagens) | **Não** | |
| Mensagens | Sim (chat por entrega) | **Não** | |
| Informações financeiras (valores, estado do pagamento) | Sim | **Não** | Hoje o pagamento é **simulado**; nenhum número de cartão é digitado nem guardado |
| Identificador do usuário | Sim | **Não** | |
| Dados de uso (registro das chamadas à API: rota, resultado, endereço IP) | Sim, no servidor | **Não** | Para operação e segurança do painel de administração |
| Dados de diagnóstico (falhas do app) | **Não** | , | O app **não** envia relatório de falhas (item 0o de *Pendências e Decisões*) |
| Publicidade, rastreamento, SDK de anúncio ou de estatística | **Não** | , | Nenhum |

**Segurança em trânsito:** todo tráfego usa **HTTPS**. **Em repouso, no aparelho:**
a sessão fica no armazenamento seguro do sistema (Keychain / Keystore); a fila de
ações sem sinal fica num arquivo da pasta privada do app, **fora do backup
automático** (Android) e apagado ao sair da conta.

**Exclusão de dados:** a pessoa pode pedir a exclusão da conta no app (Mais ›
Configurações › Privacidade › Excluir minha conta). ⚠ **Depende da rota no
servidor** (item 0ab). Na Play Console o campo "URL para solicitar a exclusão"
pede um endereço público: pode ser a mesma página da política de privacidade, com
a explicação do caminho no app e o e-mail de contato.

---

## 6. Capturas de tela

Em `store/` (ver o `README.md` desta pasta e o item de capturas de *Pendências*):

- **Ícone 512 × 512** da Play: `store/icone-512.png`.
- **Gráfico de recursos 1024 × 500** da Play: `store/grafico-de-recursos-1024x500.png`.
- **Telefone Android** (mínimo 2, ideal 4 a 8; proporção até 2:1): `store/capturas/android/`.
- **iPhone 6,9"** (1290 × 2796): `store/capturas/ios/`.

As capturas usam **dados de exemplo** (empresas fictícias dos dados de teste), e as
telas de pagamento e documentos mostram a tarja **SIMULADO**: não apresente os
valores como reais.
