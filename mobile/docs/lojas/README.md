# Publicar o Rota Verde nas lojas (tarefa #79)

Este é o procedimento, passo a passo, para levar o aplicativo à **Google Play** e à
**App Store**, e o que cada passo exige. Está dividido em três partes: o que o
repositório **já tem pronto**, o que **só o João pode fazer** (contas, chaves,
URLs, decisões) e o **procedimento de envio**.

Os textos das fichas, a política de privacidade, as respostas de segurança dos
dados, as justificativas de permissão e as notas para o revisor estão nos outros
arquivos desta pasta:

| Arquivo | Para quê |
|---|---|
| [`fichas-das-lojas.md`](fichas-das-lojas.md) | Nome, descrições, palavras-chave, categoria, classificação etária, respostas de segurança dos dados e justificativas de permissão |
| [`politica-de-privacidade.md`](politica-de-privacidade.md) | **Rascunho** da política (a loja exige uma URL pública) |
| [`notas-para-o-revisor.md`](notas-para-o-revisor.md) | O que o revisor da loja precisa saber para testar, e os riscos de reprovação |
| [`entrega-para-a-banca.md`](entrega-para-a-banca.md) | O que entregar à banca do TCC |
| [`../../store/`](../../store) | Ícone 512, gráfico de recursos 1024 × 500 e capturas de tela |

---

## 1. O que o repositório já tem pronto

| Item | Estado |
|---|---|
| Nome, ícone adaptativo (Android 8+, com ícone temático do 13+) e ícones do iOS | **Feito**, gerados por `tool/gerar_identidade.dart` (sem transparência no iOS) |
| Tela de abertura (Android 12+, anterior e iOS) | **Feito**, verde da marca com a folha |
| Assinatura de release no Android por `android/key.properties` (fora do git) | **Feito**; sem o arquivo, o build de release ainda roda, assinado com a chave de depuração, **e a Google Play o recusa** |
| Encolhimento de código e de recursos (R8) no release | **Feito** e conferido com um pacote de release de verdade |
| Android sem backup automático e só em retrato | **Feito** (a sessão e a fila de ações, que pode levar a foto de um recebimento, não viajam para a nuvem do Google) |
| Permissões do Android e textos de uso do iOS | **Feito**: só localização (durante o uso), câmera e galeria, notificações; um teste confere a lista (`test/loja/contrato_da_loja_test.dart`) |
| Manifesto de privacidade do iOS (`PrivacyInfo.xcprivacy`) | **Feito** (sem rastreamento; dados coletados declarados) |
| Declaração de criptografia do iOS (`ITSAppUsesNonExemptEncryption = false`) | **Feito**: o app só usa HTTPS |
| iPhone apenas (`TARGETED_DEVICE_FAMILY = 1`) | **Feito** (nenhuma tela foi pensada para iPad; ver a decisão no fim) |
| Versão do app (`1.0.0+1`) igual na tela "Sobre o app" e no pacote | **Feito**; um teste confere |
| Tela "Atualização necessária" (12.10) | **Feita no app**; liga quando o servidor passar a informar a versão mínima (item 0aa de *Pendências e Decisões*) |
| "Excluir minha conta" dentro do app (exigência das duas lojas) | **Feito no app**; **o servidor ainda não tem a rota** (item 0ab). Sem ela, o app diz isso e leva ao e-mail |
| Textos das fichas, política, segurança dos dados, justificativas e notas do revisor | **Rascunhos prontos** nesta pasta (precisam de revisão do João, e a política, de revisão jurídica) |

---

## 2. O que só o João pode fazer

Nada disto é feito pelo app nem por mim: exige conta, dinheiro, documento ou
decisão. Está também nos itens 0m, 0v, 0x e 0aa a 0ad de *Pendências e Decisões*.

1. **Criar as contas de desenvolvedor.**
   - **Google Play Console:** taxa única de **US$ 25**. Conta **pessoal** nova
     precisa de um **teste fechado com pelo menos 12 testadores por 14 dias
     seguidos** antes de liberar a produção (regra da Google, confira o número
     atual no console). Conta de **organização** exige o número D-U-N-S e não
     tem essa exigência.
   - **Apple Developer Program:** **US$ 99 por ano**. Para publicar é preciso um
     **Mac com Xcode** (o `flutter build ipa` só roda no macOS) ou um serviço de
     compilação na nuvem. Conta de organização também exige D-U-N-S.
2. **Criar a chave de envio do Android** e guardá-la com a senha em lugar seguro
   (seção 3.1). **Quem perde a chave de envio precisa pedir à Google para
   trocá-la.** Ela nunca vai para o git.
3. **Publicar a política de privacidade numa URL pública** (as duas lojas pedem a
   URL no cadastro). O rascunho está em `politica-de-privacidade.md`: precisa de
   **revisão jurídica** e de um endereço (por exemplo, uma página no site da web
   do Rota Verde). Hoje o app diz que os Termos e a Política "ainda não foram
   publicados", e isso continua verdadeiro até a URL existir.
4. **Pôr a rota de exclusão de conta no servidor** (item 0ab). **Sem ela a Apple
   reprova** (diretriz 5.1.1(v)) e a Google também exige (política de exclusão
   de conta).
5. **Decidir quem é a conta de teste do revisor** e o que fazer com o painel de
   administração (item 0m e `notas-para-o-revisor.md`).
6. **Manter o servidor acordado durante a revisão.** A API de hoje dorme depois
   de 15 minutos sem uso e a primeira chamada leva até um minuto: um revisor que
   abre o app nessa hora vê "Acordando o servidor" e pode reprovar por falha
   (`notas-para-o-revisor.md`).
7. **Rodar as migrações do servidor** que o app já espera (`migration-posicao-
   viagem.sql` e `migration-idempotencia.sql`) e publicar a API nova **antes** de
   publicar o app.
8. **Escolher o ambiente da API.** Hoje `dev`, `qas` e `prd` apontam para a
   **mesma** API e o mesmo banco (ver `lib/core/config/env.dart`). Antes de
   mostrar o app a pessoas de fora, decida se a loja já fala com o banco de
   verdade.
9. **Versionar a API (#82)**, que o plano marca como obrigatória antes da #79
   (seção 5).
10. **Tirar a decisão do iPad e do identificador** (seção 6).

---

## 3. Procedimento de envio

### 3.1 Android (Google Play)

**a. Criar a chave de envio (uma vez só).** A senha é digitada por você:

```bash
keytool -genkeypair -v -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 \
        -keystore ~/rotaverde-envio.jks -alias rotaverde
```

**b. Apontar o build para a chave.** Copie `android/key.properties.example` para
`android/key.properties` (o git ignora este arquivo) e preencha o caminho do
`.jks` e as senhas.

**c. Gerar o pacote** (na pasta `mobile/`):

```bash
flutter build appbundle --release \
  --dart-define=ENV=prd \
  --dart-define=APP_VERSION=1.0.0 \
  --obfuscate --split-debug-info=build/simbolos
```

O arquivo sai em `build/app/outputs/bundle/release/app-release.aab`. **Guarde a
pasta `build/simbolos` de cada versão publicada**: sem ela os erros de produção
chegam ilegíveis. Se o build avisar que `key.properties` não existe, o pacote
saiu assinado com a chave de depuração e **a loja vai recusar**.

**d. Cadastro na Play Console.** Crie o app, preencha a ficha (textos em
`fichas-das-lojas.md`), o **Segurança dos dados**, a **classificação de
conteúdo**, a **declaração de permissões** (localização, com a justificativa e o
vídeo, seção 4 das fichas), a **política de privacidade** e o **acesso do
revisor** (`notas-para-o-revisor.md`). Aceite o **Play App Signing** (a Google
guarda a chave de assinatura; a sua é só de envio).

**e. Trilhas.** Envie primeiro ao **teste interno**, depois ao **teste fechado**
(os 12 testadores por 14 dias, se a conta for pessoal) e só então à
**produção**.

### 3.2 iOS (App Store)

Tudo isto num **Mac com Xcode**.

1. No portal da Apple, crie o **App ID** `br.com.rotaverde.rotaVerde` e o app na
   **App Store Connect** com o mesmo identificador.
2. Abra `ios/Runner.xcworkspace`, escolha o **time** em *Signing & Capabilities*
   (a assinatura automática já está ligada) e confira que o `PrivacyInfo.xcprivacy`
   aparece no alvo *Runner*.
3. Gere o pacote:

   ```bash
   flutter build ipa --release \
     --dart-define=ENV=prd \
     --dart-define=APP_VERSION=1.0.0 \
     --obfuscate --split-debug-info=build/simbolos
   ```

4. Envie pelo **Transporter** (ou `xcrun altool`) ao **TestFlight**; teste num
   iPhone de verdade (a localização em segundo plano e a câmera **não** se testam
   no simulador).
5. Na App Store Connect: ficha (`fichas-das-lojas.md`), **Privacidade do app**
   (as mesmas respostas do manifesto), **classificação etária**, URL da política,
   **notas para o revisor**, conta de teste e capturas de tela (`store/`).

> **Importante:** o projeto do Xcode foi editado à mão no Windows (o manifesto
> de privacidade foi registrado no `project.pbxproj`). **Não foi aberto no
> Xcode.** Na primeira abertura, confira que o arquivo está no alvo e que o
> *Archive* roda.

### 3.3 Cada nova versão

1. Suba o número depois do `+` no `pubspec.yaml` (`1.0.0+2`): é o
   `versionCode` do Android e o número de build do iOS, e **as lojas recusam um
   número já enviado**. Mudou o texto antes do `+`? Mude também o valor padrão
   de `AppConfig.versao` (`lib/core/config/env.dart`); o teste
   `test/loja/contrato_da_loja_test.dart` avisa se os dois divergirem.
2. `flutter analyze` e `flutter test` sem falha.
3. Gere o pacote de cada loja (3.1 e 3.2) e guarde os símbolos.

### 3.4 Refazer as capturas de tela

As capturas de `store/capturas/` saem das mesmas telas dos testes de captura
(servidor de mentira, empresas fictícias, tarja SIMULADO), **sem emulador**. O
tamanho vem de `CAPTURAS_TELA` (largura × altura em pt, a 3×): `430x932` dá os
1290 × 2796 px do iPhone 6,9", e `360x720` dá os 1080 × 2160 px da Google Play.
Na pasta `mobile/` (troque `<pasta>` por uma pasta fora do repositório):

```bash
CAPTURAS=<pasta>/ios CAPTURAS_TELA=430x932 flutter test test/capturas
CAPTURAS=<pasta>/android CAPTURAS_TELA=360x720 flutter test test/capturas
CAPTURAS_PRONTAS=<pasta> flutter test tool/gerar_identidade.dart
```

O último comando escolhe as 10 telas da ficha, tira o canal alfa e grava em
`store/capturas/ios` e `store/capturas/android` (a lista e a ordem estão em
`tool/gerar_identidade.dart`). **No Android (360 × 720) alguns testes de captura
falham** (a tela mais baixa não desenha o item que o teste toca, sem rolar): as
10 telas escolhidas não são afetadas.

---

## 4. O que conferir antes de enviar

- [ ] `flutter analyze` e `flutter test` limpos.
- [ ] O pacote de release **abre e funciona no aparelho** (o R8 pode quebrar um
      plugin só no release; ver `android/app/proguard-rules.pro`).
- [ ] O servidor novo (rotas de posição, idempotência, exclusão de conta) está no
      ar, com as migrações rodadas.
- [ ] A política de privacidade está **publicada** e a URL funciona.
- [ ] Conta de teste do revisor criada, com papel e dados de demonstração.
- [ ] Capturas de tela e gráfico de recursos conferidos (`store/`).
- [ ] O app pede cada permissão **só quando a pessoa usa o recurso** e explica o
      motivo (localização: durante a entrega; câmera: foto do recebimento).

---

## 5. Atualização obrigatória e versionamento da API (#82)

O app lê da API, em `GET /health`, a versão mínima aceita (`app.versaoMinima`) e,
se a instalada for mais velha, mostra a tela **Atualização necessária** em vez de
quebrar no meio de uma entrega. **Hoje a API não informa isso**, então a tela não
aparece. Para ligar: a API devolve `{ "app": { "versaoMinima": "1.1.0" } }` (de
uma variável de ambiente, por exemplo `APP_VERSAO_MINIMA`), sem publicar app novo.
Detalhes e o contrato em *Pendências e Decisões* (item 0aa).

A API ainda **não é versionada** (`/api/...` sem versão no caminho). Antes de haver
aplicativo em campo isso era barato; depois da publicação, uma mudança de formato
derruba os aparelhos que ficaram na versão antiga. Ver o plano do app mobile
(tarefa **#82**).

---

## 6. Decisões que ficam com o João

- **Identificadores.** Android `br.com.rotaverde.rota_verde`, iOS
  `br.com.rotaverde.rotaVerde` (o iOS não aceita sublinhado). **Não mudam depois
  da primeira publicação.** O site da web usa o domínio `rottaverde.com` (com dois
  "t") e o contato do app é `contato@rotaverde.com.br`: confirme que é isso mesmo.
- **iPad.** O app foi marcado **só para iPhone** (as telas são de celular em pé).
  Quem tem iPad o instala em modo de compatibilidade. Para aceitar iPad é preciso
  desenhar as telas e enviar capturas de iPad.
- **Nome na loja.** "Rota Verde" (verifique se está livre em cada loja).
