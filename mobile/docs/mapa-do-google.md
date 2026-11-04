# Google Maps no aplicativo

> **Atualização de 03/11/2026:** o fundo do mapa agora é, por padrão, o
> **OpenStreetMap** (o mesmo da web), sem chave. O Google só entra com
> `MAPA_PROVEDOR=google` e a chave. Ver [mapa-openstreetmap.md](mapa-openstreetmap.md).
> O resto deste documento continua valendo para quando a chave for usada.

Este documento responde três perguntas: **o que o aplicativo usa do Google**,
**onde a chave mora** e **como entregá-la sem expô-la**. O código está pronto
para a chave (issue #91); falta só ela.

## O que usa, e o que não usa

| Peça | Usa Google? | Chave |
|---|---|---|
| Mapa de ofertas do aplicativo | **Sim**, o *Maps SDK* (Android e iOS) | uma por sistema, **dentro do aplicativo** |
| Servidor (API na Render) | Não | **nenhuma**: nada do Google roda lá |
| Web (`frontend/`) | Não: Leaflet com OpenStreetMap | nenhuma |
| Endereço a partir do CEP e coordenadas | Não: ViaCEP e Nominatim, pela API | nenhuma |

Decisão de 24/09/2026: **sem Geocoding e sem Places do Google** (são pagos depois
de 10 mil chamadas). O *Maps SDK* de aparelho é gratuito e sem limite de
carregamentos; a conta de faturamento é exigida pela Google mesmo assim, e pede
cartão.

## Não é variável da Render

A Render guarda segredos do **servidor**, que ninguém baixa. O *Maps SDK* roda
**no aparelho**, e o aparelho precisa ler a chave para abrir o mapa; ela vai
embutida no pacote do aplicativo (no `AndroidManifest.xml` e no `Info.plist`
finais), onde quem tem a ferramenta certa a lê. Por isso a chave do aplicativo
não é secreta no sentido de um segredo de servidor, e o que a protege é a
**restrição** configurada no console da Google: só o nosso pacote, e só o *Maps
SDK*, conseguem usá-la. Uma chave sem restrição vazada gera cobrança; uma
restrita não serve a mais ninguém.

Se um dia o servidor passar a chamar uma API do Google (Geocoding, Directions),
**essa** chave é um segredo de servidor e aí sim vai para a Render, como
variável, com restrição por API. Hoje não existe.

## Criar as chaves (uma vez, por você)

No [console da Google Cloud](https://console.cloud.google.com/):

1. Crie o projeto (ou use um existente) e **ative o faturamento**.
2. Em *APIs e serviços › Biblioteca*, ative **Maps SDK for Android** e **Maps SDK
   for iOS**. Nenhuma outra.
3. Em *Credenciais*, crie **duas chaves de API** (uma por sistema, para cada uma
   ter a sua restrição) e restrinja cada uma:
   - **Android**: *Restrições de aplicativo* › **Apps Android** › adicione o nome
     do pacote `br.com.rotaverde.rota_verde` com a impressão digital **SHA-1** da
     chave que assina o pacote. São até três SHA-1: a de depuração do seu
     computador, a da chave de envio (`rotaverde-envio.jks`) e, na Play Store, a
     da chave de assinatura do app que a Google mostra no Play Console. *Restrições
     de API*: só **Maps SDK for Android**.
   - **iOS**: *Apps iOS* › o *bundle id* **`br.com.rotaverde.rotaVerde`** (é
     assim, com `V` maiúsculo, o que está no projeto Xcode). *Restrições de API*:
     só **Maps SDK for iOS**.
4. Em *Faturamento › Orçamentos e alertas*, crie um alerta de gasto (por
   exemplo, em R$ 20): se a chave vazar, você sabe antes da fatura.

SHA-1 de depuração do seu computador:

```
keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android -keypass android
```

SHA-1 da chave de envio: o mesmo comando com `-keystore` apontando para o
`.jks` (a senha é a do `key.properties`).

## Como me passar a chave

**Não pelo chat.** Ponha as duas num arquivo **fora do git**, `mobile/chaves.json`
(o `.gitignore` já o ignora; o modelo é `chaves.exemplo.json`):

```json
{
  "GOOGLE_MAPS_KEY_ANDROID": "AIza...",
  "GOOGLE_MAPS_KEY_IOS": "AIza..."
}
```

Eu leio o arquivo na sua máquina, sem a chave passar por conversa nem por
commit. (Se mesmo assim ela for colada no chat, com a restrição acima o estrago
possível é pequeno; ainda assim, prefira o arquivo.)

## Como rodar com a chave

```
flutter run --dart-define-from-file=chaves.json
flutter build appbundle --release --dart-define-from-file=chaves.json
```

- **Android**: o Gradle (`android/app/build.gradle.kts`) lê o
  `GOOGLE_MAPS_KEY_ANDROID` dos `--dart-define` e o põe no manifesto
  (`com.google.android.geo.API_KEY`). A chave **não** está escrita em arquivo
  nenhum do repositório.
- **iOS**: copie `ios/Flutter/Chaves.xcconfig.exemplo` para
  `ios/Flutter/Chaves.xcconfig` (ignorado pelo git) e ponha a chave do iOS
  nele, **a mesma** do `chaves.json`. O `Info.plist` lê `GOOGLE_MAPS_KEY_IOS` e o
  `AppDelegate.swift` entrega ao *Maps SDK*. O iOS pede, portanto, a chave em dois
  lugares; o Android, em um.

## O que o aplicativo faz sem a chave

Continua inteiro. `ChaveDoMapa.disponivel` (Dart) só fica `true` quando o build
recebeu a chave da plataforma; sem ela (ou sem `MAPA_PROVEDOR=google`), o mapa de
ofertas usa o OpenStreetMap (até 03/11/2026 era o mapa desenhado, `MapaSimulado`)
e **o *Maps SDK* nem é aberto**, porque um build sem chave que tentasse abri-lo
teria o mapa em branco ou derrubaria a tela.

## Como o mapa de ofertas usa o Google

- O Google desenha só o **fundo**. Os pinos, a bolinha da pessoa e as bolhas são
  os mesmos *widgets* do mapa desenhado, por cima. Para acompanharem o arrasto e
  o zoom, a posição de cada um sai da projeção de Mercator
  (`lib/core/ui/projecao_mercator.dart`), a mesma conta do Google Maps, em vez de
  uma chamada ao mapa por pino por quadro.
- O mapa não gira nem inclina, não tem botões próprios e não mostra a
  localização do sistema (o aplicativo desenha a sua), então **o mapa não pede
  permissão de localização por conta própria**.
- A câmera abre enquadrando as ofertas na faixa livre acima da folha. Só volta a
  se enquadrar quando as ofertas mudam, não quando a pessoa arrasta o mapa.
- As cores seguem a paleta do mapa desenhado, nos dois temas
  (`estiloClaroDoMapa` e `estiloEscuroDoMapa`, sem ícones de comércio).

## O que foi verificado e o que não foi

Verificado (29-30/10/2026):

- A projeção de Mercator e o enquadramento, em teste puro.
- A tela com um fundo de mentira: os pinos caem onde a projeção manda, seguem a
  câmera quando ela se mexe, e o mapa não volta sozinho depois do arrasto.
- O fundo do Google com um *Maps SDK* de mentira: câmera inicial, gestos
  desligados, estilo claro e escuro.
- **Um build Android de verdade** (`flutter build apk --debug`): com
  `--dart-define=GOOGLE_MAPS_KEY_ANDROID=…` o manifesto final traz o valor; sem
  ele, traz o valor vazio.

**Não verificado** (precisa da chave e de um aparelho):

- O mapa do Google desenhando de fato, o arrasto sobre o mapa real e o alinhamento
  dos pinos durante a animação da câmera.
- O iOS inteiro: não há Mac nesta máquina. `AppDelegate.swift`, `Info.plist`,
  o `.xcconfig` e o alvo mínimo do iOS (de 13.0 para **14.0**, exigido pelo
  plugin) foram escritos conforme a documentação do plugin e **nunca compilados**.

## O seletor de local do cadastro

Com a chave, o cadastro de resíduo ganha, depois que o CEP dá um ponto, a linha
**"Ajustar o local no mapa"**: abre o mapa no ponto do CEP (zoom de rua), com o
pino parado no centro, e a pessoa move o mapa até o lugar exato (a mesma ideia
do pino arrastável da web). O ponto confirmado vai no anúncio como `latOrigem` e
`lngOrigem`. Sem a chave, a linha não aparece, e o anúncio leva o ponto do
serviço de CEP.

**"Usar minha localização" (GPS) não foi feito, de propósito.** Hoje o
aplicativo, a política de privacidade e as fichas das lojas dizem que a
localização só é lida quando a transportadora compartilha a posição de uma
viagem. Ler o GPS no cadastro mudaria essa declaração (texto do pedido de
permissão, política e formulário de segurança de dados da Google Play), e isso é
decisão do João: ver pendência 0ai.

## Ainda no mapa desenhado

Estas telas continuam com o mapa desenhado e podem ganhar o fundo do Google com o
mesmo `FundoDoMapaGoogle` quando for hora: o fundo da tela de boas-vindas, o
esquema da Torre do painel de administração e a posição da carga (comprador).
