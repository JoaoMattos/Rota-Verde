# Testes do aplicativo (tarefa #78)

Estado em **30/11/2026**: **1.648 testes** passam (mais 140 capturas de tela, que
só rodam sob demanda) e `flutter analyze` sem aviso. Os 97 novos são da versão
final do TCC (seção abaixo). A cobertura de linhas, recalculada em 30/11/2026
com `flutter test --coverage`, é de **95,6 %** (20.648 de 21.591); antes destas
mudanças, no mesmo dia, era de 95,5 % (19.659 de 20.579). A base era de 94
testes quando o desenvolvimento começou.

Num clone do Windows com `core.autocrlf` ligado, as três verificações das
fichas das lojas falhavam por causa do CRLF (não do texto);
`test/loja/contrato_da_loja_test.dart` passou a ler os arquivos sem o `\r`.

## O que entrou em 30/11/2026 (versão final do TCC)

Três mudanças, com o contrato da API escrito no mesmo ramo
(`feat/requisitos-do-tcc`; ver `lib/core/api/README.md`). Os testes usam o
servidor de mentira, que confere rota, método e corpo:

| Mudança | Testes |
|---|---|
| **RF29, contraproposta em rodadas** | `test/core/api/negociacao_e_rota_api_test.dart` (contrapropor, aceitar/recusar, rodadas, listas com `contraproposta` e `maxRodadas`, reais em centavos); `test/features/compra/negociacao_test.dart` (leitura tolerante da rodada, do histórico e da contraproposta aninhada, quinta rodada, prazo vencido); `test/features/vender/contraproposta_do_vendedor_test.dart` (o vendedor contrapõe com `negociacaoPaiId`, o botão some na quinta rodada e quando o servidor diz que não dá, a seção "Aguardando o comprador", o histórico em ordem); `test/features/compra/contraproposta_do_comprador_test.dart` (o comprador aceita e vai à escolha da data, recusa, manda nova proposta na rodada seguinte, sem nova proposta na quinta); casos novos em `minhas_compras_controller_test.dart` e `minhas_coletas_controller_test.dart` |
| **Quem faz o transporte** | `test/features/mapa/modo_de_transporte_test.dart` (os três modos, a combinação exata, o modo mais próximo por Jaccard com as combinações antigas e o empate, `modosTransporte`, `previaFechamento` e o modo único da oferta, o modo da janela); `cadastro_controller_test.dart` e `cadastrar_residuo_screen_test.dart` ("Quem faz o transporte?" por horário, o horário novo herda a escolha, as três listas exatas enviadas, frete maior que zero com transportadora); `compra_sheets_test.dart` (no modo do comprador o total muda entre "Sim" e "Não" e o fio leva `retirada` ou `terceirizada`; nos outros dois modos não há pergunta; a janela antiga segue como era); `contraproposta_do_comprador_test.dart` (a mesma escolha depois do aceite); rótulos novos em `mapa_screen_test.dart` e `filtros_do_mapa_test.dart` |
| **RF40, A Minha Rota** | `test/features/transporte/rota_do_dia_test.dart` (leitura tolerante das paradas, hoje em São Paulo, rótulos do dia; o controlador pede `?dia=`, anda pelos dias e descarta a resposta atrasada); `test/features/transporte/rota_do_dia_screen_test.dart` (seletor de dia e calendário, ordem, horário, contato com ligação e e-mail, cópia quando o aparelho não abre, a parada abre a viagem do frete com "Iniciar viagem", viagens de outros dias, vazio e erro); `test/features/transporte/minha_rota_screen_test.dart` (a rota de quem compra ou vende, aberta por Mais) |

Os testes antigos da aba Rota passaram a abrir a parte "Todas as viagens"
(`abrirRota(..., todasAsViagens: true)`, o padrão), onde a lista de fretes de
antes continua igual. As capturas ganharam a rota do dia (7.13), a
contraproposta (5.4, 6.14) e o histórico das rodadas (6.12, 6.13); as de
cadastro e de compra passaram a escolher quem faz o transporte.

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
