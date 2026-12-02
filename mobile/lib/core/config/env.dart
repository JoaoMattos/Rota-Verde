/// De onde o aplicativo fala com o servidor.
///
/// O ambiente é escolhido em tempo de COMPILAÇÃO, por `--dart-define`, e nunca
/// editando este arquivo:
///
/// ```bash
/// flutter run --dart-define=ENV=dev
/// flutter run --dart-define=ENV=qas
/// flutter run --dart-define=ENV=prd
/// flutter run --dart-define=API_URL=http://10.0.2.2:3000/api   # servidor local
/// ```
///
/// ## HOJE EXISTE UMA API SÓ, E ISSO É DE PROPÓSITO
///
/// Os três ambientes apontam para o MESMO endereço, e isso não é desleixo: é
/// o estado real do sistema. A web (`frontend/js/api.js`) escolhe a API pelo
/// endereço do site desde 02/12/2026, com um mapa igual a este, mas hoje os
/// três sites ainda apontam para `rota-verde-api.onrender.com/api` — dev, qas
/// e prd conversam com o mesmo backend e o mesmo banco até a homologação e a
/// produção ganharem o seu serviço na Render.
///
/// Separar de verdade exige três coisas que ainda não existem: um serviço por
/// ambiente na Render, uma `DATABASE_URL` por serviço, e o endereço deixando
/// de ser constante no front. Enquanto isso não acontecer, escrever três
/// endereços diferentes aqui seria **descrever um sistema que não existe** — e
/// quem for fazer a camada de API (#60) construiria em cima disso.
///
/// A separação fica como COSTURA: o mapa abaixo já é por ambiente. No dia em
/// que houver uma API por ambiente, muda-se uma linha por ambiente e mais
/// nada. O `env_test.dart` guarda a igualdade de hoje e diz, no próprio nome
/// do teste, que ele é o lugar de registrar a mudança quando ela vier.
///
/// ## O QUE ESTAVA AQUI ANTES, E POR QUE FOI TROCADO
///
/// A primeira versão apontava para `dev.rotaverde.com.br`,
/// `qas.rotaverde.com.br` e `rotaverde.com.br`. Nenhum dos três serve:
///
///   - o domínio do projeto é `rottaverde.com`, com **dois T**, em
///     50.6.138.40;
///   - `dev.` e `qas.rotaverde.com.br` não resolvem — o aplicativo não sairia
///     do lugar;
///   - `rotaverde.com.br` resolve, e para **177.104.164.21, que não é deste
///     projeto**. A configuração de produção mandaria as requisições, com o
///     token do usuário no cabeçalho, para o servidor de outra pessoa.
///
/// E, mesmo com o domínio certo, o endereço estaria errado: o front mora na
/// HostGator e a API mora na Render. São máquinas diferentes.
library;

/// Os três ambientes do projeto, espelhando as branches `Dev`, `QAS` e `main`.
enum Environment {
  dev,
  qas,
  prd;

  /// Aceita o nome do ambiente e alguns apelidos comuns.
  ///
  /// RECUSA o que não reconhece, em vez de cair no padrão. Um
  /// `--dart-define=ENV=prdd` que silenciosamente virasse `dev` é o pior dos
  /// dois mundos: quem quis produção recebe desenvolvimento e não há aviso
  /// nenhum. Como isto é resolvido na compilação, falhar aqui é barato — o
  /// erro aparece na hora de gerar o aplicativo, não no aparelho de alguém.
  static Environment fromString(String value) {
    switch (value.toLowerCase().trim()) {
      case 'dev':
      case 'desenvolvimento':
        return Environment.dev;
      case 'qas':
      case 'homolog':
      case 'homologacao':
        return Environment.qas;
      case 'prd':
      case 'prod':
      case 'producao':
        return Environment.prd;
      default:
        throw ArgumentError.value(
          value,
          'ENV',
          'Ambiente desconhecido. Use dev, qas ou prd '
              '(--dart-define=ENV=dev)',
        );
    }
  }
}

/// O endereço da API por ambiente.
///
/// Hoje os três são iguais — ver a explicação no topo do arquivo. É este o
/// mapa que muda quando cada ambiente ganhar a sua API.
const Map<Environment, String> _enderecoDaApi = {
  Environment.dev: 'https://rota-verde-api.onrender.com/api',
  Environment.qas: 'https://rota-verde-api.onrender.com/api',
  Environment.prd: 'https://rota-verde-api.onrender.com/api',
};

class AppConfig {
  AppConfig._();

  /// O que veio em `--dart-define=ENV=...`.
  static const String _envBruto = String.fromEnvironment(
    'ENV',
    defaultValue: 'dev',
  );

  /// Endereço alternativo, para apontar a um servidor local durante o
  /// desenvolvimento: `--dart-define=API_URL=http://10.0.2.2:3000/api`.
  ///
  /// No emulador do Android, `localhost` é o próprio emulador — o computador
  /// que o hospeda é `10.0.2.2`. É o engano mais comum neste tipo de teste, e
  /// por isso está escrito aqui.
  static const String _apiUrlDefinida = String.fromEnvironment('API_URL');

  static final Environment currentEnvironment = Environment.fromString(
    _envBruto,
  );

  /// A versão do aplicativo que as telas mostram (Mais, Sobre o app). Segue o
  /// `version` do `pubspec.yaml`; um build de loja a define com
  /// `--dart-define=APP_VERSION=1.0.0`, junto com `--build-name`.
  static const String versao = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );

  /// O e-mail da equipe: suporte, pedido de exclusão de conta e denúncias.
  static const String emailDeContato = 'contato@rotaverde.com.br';

  /// Os endereços públicos dos textos jurídicos e da página do aplicativo na
  /// loja. **Só valem se forem definidos** no build
  /// (`--dart-define=URL_TERMOS=https://…`, `URL_POLITICA` e `URL_LOJA`):
  /// vazios, as telas dizem a verdade (os textos ainda não foram publicados)
  /// em vez de abrir uma página que não existe.
  static const String urlDosTermos = String.fromEnvironment('URL_TERMOS');
  static const String urlDaPolitica = String.fromEnvironment('URL_POLITICA');
  static const String urlDaLoja = String.fromEnvironment('URL_LOJA');

  /// Força a leitura do `--dart-define` no início do processo.
  ///
  /// `currentEnvironment` é `static final`, ou seja, preguiçoso: sem esta
  /// chamada, um ENV inválido só explodiria na primeira tela que o lesse, com
  /// uma pilha de erro que não aponta para a causa. Chamada no `main()`, ela
  /// vira uma falha imediata e legível.
  static void validar() {
    currentEnvironment;
    if (_apiUrlDefinida.isNotEmpty && !_apiUrlDefinida.startsWith('http')) {
      throw ArgumentError.value(
        _apiUrlDefinida,
        'API_URL',
        'Precisa comecar com http:// ou https://',
      );
    }
  }

  /// Nome por extenso, para aparecer na tela.
  static String get environmentName => switch (currentEnvironment) {
    Environment.dev => 'Desenvolvimento (DEV)',
    Environment.qas => 'Homologacao (QAS)',
    Environment.prd => 'Producao (PRD)',
  };

  /// Sigla curta, para o selo do canto da tela.
  static String get environmentTag => currentEnvironment.name.toUpperCase();

  static String get apiBaseUrl {
    if (_apiUrlDefinida.isNotEmpty) return _apiUrlDefinida;
    return _enderecoDaApi[currentEnvironment]!;
  }

  /// Verdadeiro quando o endereço veio de `--dart-define=API_URL`, e não do
  /// mapa por ambiente. A tela mostra isso: apontar para outro servidor sem
  /// perceber é fonte de confusão na hora de depurar.
  static bool get apiUrlFoiSobrescrita => _apiUrlDefinida.isNotEmpty;

  static bool get isDev => currentEnvironment == Environment.dev;
  static bool get isQas => currentEnvironment == Environment.qas;
  static bool get isPrd => currentEnvironment == Environment.prd;
}
