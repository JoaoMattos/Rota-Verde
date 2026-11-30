# Mapa do aplicativo: OpenStreetMap (padrão) e Google (opcional)

O fundo do mapa de ofertas e o seletor de local do cadastro de resíduo usam, por
padrão, o **OpenStreetMap**: o **mesmo mapa da web** (Leaflet com os blocos de
`tile.openstreetmap.org`). Não precisa de chave, de conta nem de cartão. O Google
Maps continua no código e volta com uma linha (seção "Voltar para o Google").

## Por que mudou (03/11/2026)

O fundo do Google (commit `49b47eb`) só aparece direito com uma chave válida,
restrita ao pacote e à impressão digital SHA-1 da chave que assinou o APK. Com a
chave recusada pelo Google (restrição que não confere, *Maps SDK for Android*
desligado, faturamento sem ativar), o *Maps SDK* abre, **não baixa nenhum bloco e
desenha só o fundo bege** do estilo, com os pinos por cima: foi o "mapa em branco
com 1 pino de 21" visto no aparelho. O aplicativo não tem como saber que a chave
foi recusada. O OpenStreetMap não depende disso.

## Como escolhe o provedor

`MAPA_PROVEDOR` na linha de comando (ou no `chaves.json`):

| Valor | O que o build usa |
|---|---|
| `osm` (padrão) | OpenStreetMap, como a web |
| `google` | Google Maps, **se** o build também recebeu a chave da plataforma; sem a chave, cai no OpenStreetMap (e não num mapa em branco) |
| `desenhado` | O mapa desenhado (`MapaSimulado`), sem rede |

Qualquer outro texto vira `osm`. O código está em
`lib/core/config/provedor_do_mapa.dart` e `fundoDoMapaDoBuild()`
(`lib/core/ui/fundo_do_mapa.dart`). Os testes rodam com `desenhado`
(`test/flutter_test_config.dart`), porque um teste não abre a rede.

## Voltar para o Google (quando a chave estiver certa)

No `mobile/chaves.json` (fora do git):

```json
{
  "MAPA_PROVEDOR": "google",
  "GOOGLE_MAPS_KEY_ANDROID": "a-chave-aqui",
  "GOOGLE_MAPS_KEY_IOS": "a-chave-aqui"
}
```

```
flutter run --dart-define-from-file=chaves.json
```

Antes, confira no console do Google (ver `mapa-do-google.md`): *Maps SDK for
Android* ativado, faturamento ligado e a restrição de aplicativo com o pacote
`br.com.rotaverde.rota_verde` e o SHA-1 **de quem assinou aquele APK** (o APK de
teste é assinado com a chave de depuração; a loja usa outra).

## Como funciona

- `FundoDoMapaOsm` (`lib/core/ui/fundo_do_mapa_osm.dart`) usa o pacote
  `flutter_map` e tem o **mesmo contrato** do fundo do Google: recebe a câmera
  alvo e devolve a câmera a cada quadro. Os pinos continuam sendo *widgets* do
  aplicativo posicionados pela projeção de Mercator
  (`ProjecaoMercator`): o OpenStreetMap usa a mesma conta e o mesmo zoom do Google
  (zoom 0 = 256 pontos), então **a projeção dos pinos não mudou**.
- Sem giro; arrasta, pinça e toque duplo. Abre enquadrando as ofertas e **desliza**
  até o novo enquadramento quando as ofertas mudam (o arrasto da pessoa interrompe
  o deslize).
- Tema escuro: os blocos são invertidos (filtro de cor por bloco), como o painel
  de administração da web faz.
- Os blocos vêm de `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, com o
  `User-Agent` `flutter_map (br.com.rotaverde.rota_verde)` em cada pedido, como a
  política de uso do OpenStreetMap exige. O `flutter_map` guarda os blocos no
  cache do aparelho.
- O crédito **"© colaboradores do OpenStreetMap"** fica à vista no alto à esquerda
  (embaixo é da folha de ofertas) e abre `openstreetmap.org/copyright`. É
  obrigação da licença (ODbL): **não tirar**.

## Limites e cuidados

- **O servidor público do OpenStreetMap não é para uso intenso.** Serve para a
  demonstração, a banca e testes; o `flutter_map` avisa isso no log. Antes de
  publicar na loja com muita gente, troque de provedor: o Google (acima), ou um
  serviço de blocos próprio ou pago (basta mudar `enderecoDosBlocosOsm`, e a
  chave, se houver, vai por `--dart-define`, nunca no git). A web usa o mesmo
  servidor e tem a mesma ressalva.
- Sem internet, os blocos que não estão no cache não aparecem: fica o fundo bege
  e os pinos (as ofertas também precisam da rede).
- O `flutter_map` entrou como dependência nova (com `latlong2` e outras pacotes
  só de Dart, sem código nativo).

## O que foi verificado e o que não foi

Verificado em 03/11/2026:
- `flutter analyze` e `dart format` limpos; 14 testes novos em
  `test/core/ui/fundo_do_mapa_osm_test.dart` (câmera inicial, blocos e
  `User-Agent`, sem giro, tema, **arrastar avisa a câmera e a projeção dos pinos
  bate com o mapa**, deslize até o novo alvo, crédito, e a escolha do provedor).
  Um deles pegou um defeito real do deslize (ponto de partida lido tarde demais),
  já corrigido.
- Com **blocos reais** do OpenStreetMap (baixados antes e entregues ao mapa) e a
  tela de ofertas inteira: o mapa desenha, o pino do meio cai em Campinas, o da
  esquerda em Sumaré e o da direita perto de Pedreira.

**Não verificado:** num aparelho de verdade (carregamento dos blocos pela rede do
celular, cache em disco, desempenho do arrasto com os pinos); iPhone (nunca
compilado); o seletor de local do cadastro com o OpenStreetMap (usa o mesmo fundo,
mas não foi aberto à mão); a pasta de cache do `flutter_map` no Android (em teste
o plugin `path_provider` não existe).
