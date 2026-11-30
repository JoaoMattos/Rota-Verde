# Testes do aplicativo (tarefa #78)

Estado em **03/11/2026**: **1.551 testes** passam (mais 136 capturas de tela, que
só rodam sob demanda) e `flutter analyze` sem aviso. Os 14 novos são do mapa do
OpenStreetMap (`test/core/ui/fundo_do_mapa_osm_test.dart`). A cobertura de linhas
foi de **95,5 %** (19.567 de 20.485) em 30/10/2026 e **não foi recalculada**
depois do OpenStreetMap. A base era de 94 testes quando o desenvolvimento
começou.

Os testes rodam com o mapa **desenhado** (`test/flutter_test_config.dart` põe
`ProvedorDoMapa.desenhado`), porque o build de verdade usa o OpenStreetMap, que
baixa blocos da rede, e um teste não abre a rede. Quem testa o OpenStreetMap
passa um provedor de blocos falso.

## Como rodar

Na pasta `mobile/`:

```bash
flutter analyze                 # tem de ficar sem aviso
dart format --output=none --set-exit-if-changed lib test tool
flutter test                    # a suíte inteira, em ~30 s, sem aparelho nem rede
flutter test --coverage         # grava coverage/lcov.info (a pasta é ignorada pelo git)
flutter test test/features/mapa # só uma pasta
```

Resumo de cobertura por módulo (sem instalar nada):

```bash
awk -F: '/^SF:/{f=$2} /^LF:/{lf=$2} /^LH:/{lh=$2; print f, lf, lh}' coverage/lcov.info
```

Há também um fluxo no GitHub Actions (`.github/workflows/mobile.yml`) que roda
tudo isso a cada mudança em `mobile/`. Foi escrito sem acesso ao Actions e
**rodou pela primeira vez em 03/11/2026** (push na `Dev`); o resultado fica na
aba Actions do repositório. Se falhar só lá, confira a versão do Flutter.

## O que cada camada garante

| Camada | Onde | O que prova |
|---|---|---|
| Unidade | `test/core/**`, `test/features/*/dados_*`, `*_controller_test.dart` | Regras que não dependem de tela: leitura tolerante do JSON, peso e valor por quilo, fila de ações, conexão, versões, denúncia |
| Tela | `test/features/**/*_screen_test.dart` e afins | O que a pessoa lê e toca, com servidor de mentira que **registra o fio** (rota, método e corpo exatos) |
| Aplicativo inteiro | `*_no_app_test.dart`, `auth_test.dart` | A casca, a navegação por papel, o 401 que derruba as telas privadas, a atualização obrigatória |
| Contrato com o servidor | `test/loja`, `test/core/api`, `notificacoes` | Os testes **leem arquivos do servidor** (`schema.prisma`, `categorias-notificacao.ts`) e acusam quando o app e a API se afastam |
| Contrato com as lojas | `test/loja/contrato_da_loja_test.dart` | Permissões, textos de uso, manifesto de privacidade, `.gitignore` das chaves, imagens e limites das fichas |
| Capturas | `test/capturas/**` | Não provam nada: gravam PNG das telas, nos dois temas, para olhar sem emulador (`CAPTURAS=<pasta> flutter test test/capturas`) |

## Apoios (`test/support`)

- `AppHarness`: monta o app com cliente de API de mentira; `usarTelaDeCelular`
  dá a tela de iPhone (390 × 844 pt a 3×; `CAPTURAS_TELA=430x932` muda o tamanho
  só para gravar as imagens das lojas).
- `ESCALA_DE_TEXTO=1.5` (ou `2.0`) faz `usarTelaDeCelular` rodar o teste com a
  letra do aparelho ampliada, como em "texto maior" nos ajustes de
  acessibilidade. Rodar a suíte inteira assim acusa tela que estoura (erro
  `RenderFlex overflowed`). Os pontos achados a 150 % já estão corrigidos e
  travados em `test/core/ui/letra_grande_test.dart`. **Nem todo teste passa
  nessa escala**: restam testes que procuram um item que a letra maior empurrou
  para fora da tela (lista preguiçosa) ou para fora de um filtro horizontal;
  isso é do teste, não da tela. Use a variável para caçar `overflowed`, não
  para exigir verde.
- `ServidorDeMentira`: rotas registradas por `"MÉTODO caminho"`, rota não
  registrada responde 404 (acusa chamada inesperada) e `de('MÉTODO caminho')`
  devolve as chamadas feitas.
- Dispositivos de mentira (`dispositivos.dart`): foto, compartilhar, GPS,
  abridor de links, ajustes do aparelho. **Nenhum teste usa câmera, GPS, disco
  ou rede de verdade**; a fila, por exemplo, grava em memória.
- Um arquivo de apoio por módulo (`*_de_mentira.dart`) com os JSON e o
  `abrir...` da tela.

## Armadilhas que já custaram tempo

- `cargarFontes()` antes de tudo: sem Inter e MaterialIcons o texto estoura em
  Ahem.
- A tela de baixo continua **montada** sob uma folha ou rota transparente: um
  `find.text` pode achar o mesmo texto duas vezes. Escope com `find.descendant`.
- `tester.pageBack()` não acha o "voltar" do `JNavBar`: toque no texto dele.
- `Timer.periodic` (fila, posição, polling) fica pendente: termine o teste com
  `encerrarFilaDe(s)`, `gerenteDePosicao.pararTudo()` ou `desmontar(tester)`.
- Depois de uma exclusão de conta bem-sucedida o botão continua girando (a
  entrada tomaria o lugar da tela): não use `pumpAndSettle` ali.
- `JSectionHeader` escreve em **caixa alta**: `find.text('SOBRE')`.
- `ListView` preguiçoso só monta o que está à vista: para conferir uma tela
  inteira, aumente `tester.view.physicalSize`.

## Cobertura por módulo

| Módulo | Linhas |
|---|---|
| `features/notificacoes`, `empresa`, `perfil`, `denuncia`, `transporte`, `mensagens` | 97 a 99 % |
| `features/mapa`, `admin`, `auth`, `vender`, `relatorios` | 95 a 97 % |
| `features/compra` | 93 % |
| `features/shell` | 89 % |
| `core/api`, `core/fila`, `core/cep` | 91 a 94 % |
| `core/device` | 68 % |
| `main.dart` | 62 % |

**Os pontos mais baixos, e por quê:**

| Arquivo | Linhas | Motivo |
|---|---|---|
| `core/device/localizacao.dart` | 5 % | É o GPS de verdade (`geolocator`): só roda em aparelho. A lógica em volta é testada com `LocalizacaoDeMentira` |
| `core/device/seletor_de_foto.dart` | 22 % | É a câmera e a galeria de verdade (`image_picker`). Idem |
| `main.dart` | 62 % | `main()` liga o aplicativo de verdade (armazenamento seguro, rede); `RotaVerdeApp` é testada |
| `core/config/env.dart` | 79 % | `--dart-define` só vale em tempo de compilação |
| `compra/pagamento_sheet.dart` | 83 % | Ramos de cartão com parcelas e de recusa fora do roteiro dos testes de tela |
| `shell/app_shell.dart` | 83 % | Troca de conta com o app aberto e restauração do modo, que dependem de tempo real |

## O que os testes **não** cobrem

Nada disto foi verificado fora de teste automatizado, e precisa de aparelho ou
de ferramenta que este computador não tem (roteiro em
[`docs/lojas/README.md`](lojas/README.md) e no guia das pendências):

- GPS, serviço em primeiro plano (Android) e modo de fundo (iOS);
- câmera e galeria;
- a fila de ações com o app encerrado no meio de um envio;
- o pacote de release (R8, assinatura) e o projeto do Xcode;
- o servidor real: os testes usam o contrato **lido do código**, não uma
  chamada de verdade (a Render dorme, e dev, qas e prd usam o mesmo banco).

Teste de integração com `integration_test` (aplicativo num aparelho falando com
o servidor de dev) **não foi escrito**: exige aparelho e conta de teste.
