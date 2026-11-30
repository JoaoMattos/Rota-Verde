# Entrega para a banca (TCC)

A tarefa #79 tem duas metades: **publicar nas lojas** (resto desta pasta) e
**entregar o aplicativo à banca**. A banca **não precisa** de loja para ver o app
funcionando, e a revisão das lojas leva dias a semanas e pode reprovar: **não
deixe a banca depender dela.** Este arquivo diz o que levar, como instalar sem
loja e o que dizer sobre o que não está pronto.

> **Quem faz o quê.** Na *Divisão de tarefas entre os autores* a #79 está com o
> Pedro (infraestrutura). Cada autor abre e conduz a própria sessão e o próprio
> PR; o histórico do repositório é evidência de participação. Este material
> ficou **num branch local**, sem PR.

---

## 1. O que levar

| Item | Para quê | Onde |
|---|---|---|
| **APK de release** (Android) | A banca instala direto no celular, sem loja | Gerado com o comando da seção 2 |
| **Link do teste interno** da Google Play, se a conta existir | Instalação oficial para quem tem Android | Play Console › Teste interno (até 100 testadores) |
| **TestFlight**, se a conta Apple existir | Instalação para quem tem iPhone (exige a conta paga e um Mac) | App Store Connect |
| **Vídeo de demonstração** (3 a 5 min) | Garantia se o servidor ou a rede falharem na hora | Roteiro na seção 3 |
| **Acesso ao repositório** | A banca abrir o código e o histórico | O repositório é **privado**: convidar a banca ou tornar público (decisão do João; ver o TCC, "Pendências do João") |
| **Contas de demonstração** (comprador+vendedor, transportadora) | Entrar sem cadastro (o cadastro pede CPF ou CNPJ) | Criar no servidor; **não** pôr a senha em arquivo versionado |
| **Material do TCC** | Texto, quadros e histórias de usuário | `docs/14-Material-do-TCC.md` |
| **Esta pasta** (`mobile/docs/lojas`) | Mostra o preparo para publicar, o que depende de contas e os riscos | Repositório |

## 2. Instalar sem loja (Android)

O APK de release serve para a banca. **Sem `android/key.properties` ele sai
assinado com a chave de depuração:** instala e funciona, **mas a Google Play o
recusa**. Na pasta `mobile/`:

```bash
flutter build apk --release --dart-define=ENV=prd --dart-define=APP_VERSION=1.0.0
```

O arquivo sai em `build/app/outputs/flutter-apk/app-release.apk`. Quem o recebe
precisa **permitir a instalação de apps de fora da loja** nos ajustes do
aparelho (o Android pergunta na hora de abrir o arquivo). Não há como instalar
no iPhone sem conta Apple, TestFlight ou um Mac com Xcode.

**Antes de levar:** confira que o servidor está acordado (a primeira chamada leva
até um minuto), que as contas de demonstração entram e que há dados de
demonstração: um lote no mapa, uma compra e uma viagem **em trânsito** para a
transportadora compartilhar a posição.

## 3. Roteiro da demonstração

1. **Entrar** como comprador. Mostrar o **Mapa**: lotes, filtros e o cartão do lote.
2. **Comprar** um lote ao preço anunciado e escolher a janela de retirada. Mostrar
   a tela de pagamento com a tarja **SIMULADO** (e dizer que o provedor real é a
   próxima etapa).
3. Como **vendedor**: **Vender** › cadastrar um resíduo, ver a proposta e aceitar.
4. Como **transportadora**: **Rota** › iniciar a viagem › **Compartilhar posição**
   (consentimento, permissão do sistema) e o aviso fixo com a tela bloqueada.
5. De volta ao **comprador**: **Comprar** › a compra › **Onde está a carga**;
   depois **Confirmar recebimento** com a foto, e os **documentos** da compra.
6. **Sem sinal:** ligar o modo avião, mandar uma mensagem e confirmar um
   recebimento; mostrar **Guardada na fila** e o envio quando a conexão volta.
7. **Privacidade:** Mais › Configurações › Privacidade › Excluir minha conta
   (mostrar a tela; **não** excluir a conta de demonstração).

## 4. O que dizer sobre o que não está pronto

A banca avalia melhor um limite dito do que um limite descoberto. Está
registrado, com o motivo, em *Pendências e Decisões*:

- **Pagamento e documentos fiscais são simulados** (tarja SIMULADO em toda tela);
  falta o provedor real.
- **Push** com o app fechado **não existe**: o app avisa com ele aberto (item 0r).
- **Check-in com foto e GPS** do transportador, **GPS no cadastro do resíduo** e
  o **mapa com fundo** (Google Maps, #91) ficaram para depois.
- **Excluir a conta** funciona no app **quando o servidor tem a rota**, que ainda
  não foi publicada (item 0ab).
- A API **não é versionada** (#82), e o servidor gratuito **dorme** depois de
  alguns minutos.
- **Não testado em aparelho real**: GPS, câmera, serviço em segundo plano e a
  fila com o app encerrado no meio do envio (só testes automatizados com GPS,
  câmera e servidor de mentira) e o projeto do Xcode (nunca aberto).
- **Cobertura:** mais de 1.300 testes automatizados do aplicativo passam; o
  achado do TCC sobre o módulo de compras do servidor continua valendo.

## 5. Evidência de autoria

O histórico do Git é a evidência de participação de cada autor. Antes da entrega:

- confira que os commits e PRs de cada pessoa estão **na própria conta**;
- **mescle** o que está em branch local (app: `feat/app-visual-j`; servidor:
  `feat/api-posicao-da-viagem` e `feat/api-idempotencia`) **pelos fluxos de PR do
  grupo**, respeitando a revisão cruzada (o João revisa o Pedro, o Pedro confere
  a publicação do João);
- nenhuma chave de assinatura, senha ou `key.properties` no repositório (um teste
  confere que o `.gitignore` os cobre).
