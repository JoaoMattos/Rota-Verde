# Rota Verde — aplicativo mobile

Aplicativo Android e iOS do Rota Verde, marketplace de resíduos com emissão de
documentos fiscais e ambientais. Consome **a mesma API** que a web; nenhuma
regra de negócio nova nasce aqui.

Tarefa de origem: **#59**, primeira das 21 do aplicativo. O índice está na
issue guarda-chuva **#42**.

---

## Como rodar, em três linhas

```bash
cd mobile
flutter pub get
flutter run -d android          # ou -d ios
```

Precisa de um emulador ou aparelho conectado — `flutter devices` lista o que
há. Para ver a interface rápido sem emulador, `flutter run -d chrome`
funciona, mas **a web não é alvo do produto**: serve só para olhar a tela.

## Versão do ferramental

| | |
|---|---|
| Flutter | **3.44.4**, canal `stable`, fixado em `.fvmrc` |
| Dart | 3.12.2 |

Divergência de versão de SDK entre duas pessoas produz erro de compilação que
parece erro de código. Se a sua for outra, use o FVM ou acerte antes de abrir
um defeito.

## Ambientes

O ambiente é escolhido na **compilação**, nunca editando arquivo:

```bash
flutter run --dart-define=ENV=dev     # padrão
flutter run --dart-define=ENV=qas
flutter run --dart-define=ENV=prd

# apontar para um servidor local (10.0.2.2 é o host visto do emulador Android)
flutter run --dart-define=API_URL=http://10.0.2.2:3000/api
```

Um `ENV` que não seja `dev`, `qas` ou `prd` **derruba o aplicativo na
partida**, com a mensagem dizendo o que fazer. É de propósito: um valor com
erro de digitação virando `dev` em silêncio é pior do que uma falha.

> [!important] Hoje os três ambientes falam com a MESMA API
> `https://rota-verde-api.onrender.com/api`. Não é engano de configuração: a
> web tem o endereço fixo em todas as branches, e dev, qas e prd usam o mesmo
> backend e o mesmo banco. Ver a nota `Branches e Ambientes` do vault e o
> cabeçalho de `lib/core/config/env.dart`.
>
> A separação por ambiente fica como costura: quando existir uma API por
> ambiente, muda-se o mapa em `env.dart` e o teste que guarda a igualdade.

Nenhuma chave, token ou credencial entra no repositório. Segredo vai por
`--dart-define` ou arquivo local não versionado.

## Onde o código mora, e por quê

Na pasta `mobile/` do repositório principal — **monorepo**.

O motivo é o risco concreto deste projeto, não preferência: a API e o cliente
mudam juntos com frequência (a comissão mudou em #51, o pagamento em #50, os
documentos em #41), e o aplicativo tem mais de uma pessoa trabalhando em
paralelo. Contrato quebrado que só aparece em tempo de execução é o defeito
mais caro desta lista.

> A documentação de arquitetura do vault registra "repositório separado", pelo
> argumento de ciclos de entrega independentes. A decisão foi revista ao
> executar a #59 e **precisa ficar escrita nos dois lugares**.

## Plataformas

Só **Android** e **iOS** são alvo, como a #42 define. A pasta `web/` fica
porque ajuda a olhar a interface durante o desenvolvimento.

As pastas `macos/`, `linux/` e `windows/` que o `flutter create` gerou foram
**removidas**: 63 arquivos de andaime para plataformas que o produto não tem,
e cujos arquivos gerados eram reescritos a cada `flutter pub get`, sujando o
diretório de trabalho com sete modificações fantasma. Se um dia houver alvo
desktop, `flutter create --platforms=windows .` traz de volta.

## Estrutura

```
mobile/lib/
├── core/
│   ├── config/       # env.dart — ambiente e endereço da API
│   └── theme/        # cores, tipografia, espaçamento, raio, tema
├── features/         # um módulo por funcionalidade, vazios até serem feitos
│   ├── auth/         # entrar e sessão (#61)
│   ├── discovery/    # mapa e filtros (#64)
│   ├── waste_registration/  # cadastro em cinco etapas (#65)
│   ├── transactions/ # compra, propostas, pagamento, documentos (#66 #67 #68 #71)
│   ├── routes/       # transportadora e posição na rota (#69 #75)
│   ├── chat/         # conversa por transação (#70)
│   ├── reports/      # relatórios (#72)
│   └── profile/      # perfil e configurações (#73)
└── main.dart         # entrada e tela de andaime
```

A navegação e os três papéis são a **#62**. A troca de tema claro/escuro/do
sistema, com persistência em `SharedPreferences`, é a **#63**.

## Tema: a regra que não se quebra

**Token de tipografia não carrega cor.** Tamanho e peso ficam em
`app_typography.dart`; a cor é aplicada em `app_theme.dart`, que é o único
lugar que sabe em que tema está. A tela lê de `Theme.of(context).textTheme`.

Isso não é preferência de estilo. A primeira versão deste esqueleto gravava
`color: textPrimary` (#111827) nos tokens, e o fundo escuro é `backgroundDark`
(#111827) — **a mesma cor**, contraste 1,0, texto invisível. O mesmo erro
custou uma rodada inteira de correção na web em 20/09/2026.

`test/theme_test.dart` mede o contraste de cada estilo contra o fundo e contra
o card, nos dois temas, e reprova abaixo de 4,5 (WCAG AA). Foi esse teste que
encontrou o segundo defeito: `gray-500` para texto de apoio dá 4,31 sobre o
fundo claro e não passa — por isso o token é `gray-600`.

`ThemeController` (`core/theme/theme_controller.dart`) é quem decide qual dos
três `ThemeMode` está ativo. É um `ChangeNotifier` comum: `main.dart` o escuta
com `ListenableBuilder`, então trocar o tema nos botões da barra (tela de
andaime) redesenha o `MaterialApp` na hora, sem reiniciar o aplicativo. A
escolha é salva em `SharedPreferences` sob a chave `theme_mode` e recarregada
no próximo `main()`. `syncWithRemotePreferences` já existe para quando a tela
de perfil (#73) trouxer a preferência de `GET /preferencias` de uma pessoa
autenticada — hoje nada ainda chama esse método.

## Conferir

```bash
flutter analyze     # sem aviso
flutter test        # suíte completa, incluindo contrato com ../api/src
```

Como a suíte é organizada, a cobertura por módulo, as armadilhas e o que ela
**não** cobre (GPS, câmera, release, Xcode): [`docs/testes.md`](docs/testes.md).

As regras de lint em `analysis_options.yaml` foram **escolhidas**, não
herdadas com tudo comentado: cada uma corresponde a um defeito que este
projeto já cometeu. `unawaited_futures` e
`use_build_context_synchronously` são **erro**, não aviso.

## Publicar nas lojas e entregar à banca

Assinatura de release, ícone, tela de abertura, manifesto de privacidade do
iOS, fichas das lojas, política de privacidade (rascunho), notas para o
revisor, capturas de tela e o que só o dono das contas pode fazer estão em
[`docs/lojas/`](docs/lojas/README.md) e em [`store/`](store). Um teste
(`test/loja/contrato_da_loja_test.dart`) falha se as permissões, os textos de
permissão, o manifesto de privacidade ou as imagens saírem de acordo com as
fichas. O app mostra a tela de **atualização obrigatória** quando o `GET
/health` informa `app.versaoMinima` maior que a versão instalada, e a exclusão
de conta quando informa `recursos.exclusaoDeConta`.

## Papéis e primeira conexão

Contas com vários papéis usam o seletor **Atuando como**. A barra inferior
mostra somente os destinos do papel selecionado, com até cinco posições. A
cooperativa abre no primeiro papel com telas de trabalho, `cooperativa` não
aparece no seletor quando há outro papel, e a escolha é lembrada entre
aberturas.
Cooperativa não implica gerador: as ações de compra e transporte dependem
dos papéis adicionais concedidos pela API. Trocar de papel reinicia a aba e
o histórico; alternar abas dentro do mesmo papel preserva o estado.

Na primeira chamada — e de novo sempre que o servidor passou 14 minutos
sem contato, porque a Render dorme aos 15 — o aplicativo informa **Acordando
o servidor** e mostra progresso enquanto prepara a conexão. Operações de escrita não têm retry
automático. Ver decisões, medições e limites em
[Revisão #83–#85](docs/revisao-83-84-85.md).
