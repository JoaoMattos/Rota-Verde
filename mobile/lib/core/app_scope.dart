import 'dart:async';

import 'package:flutter/widgets.dart';

import '../features/auth/presentation/controllers/auth_controller.dart';
import 'api/api_client.dart';
import 'api/endpoints/admin_api.dart';
import 'api/endpoints/bloqueios_api.dart';
import 'api/endpoints/coletas_api.dart';
import 'api/endpoints/compras_api.dart';
import 'api/endpoints/documentos_api.dart';
import 'api/endpoints/frete_api.dart';
import 'api/endpoints/materiais_api.dart';
import 'api/endpoints/mensagens_api.dart';
import 'api/endpoints/notificacoes_api.dart';
import 'api/endpoints/pagamentos_api.dart';
import 'api/endpoints/posicao_api.dart';
import 'api/endpoints/preferencias_api.dart';
import 'api/endpoints/rota_api.dart';
import 'api/endpoints/transporte_api.dart';
import 'api/endpoints/usuarios_api.dart';
import 'cep/cep_service.dart';
import 'conexao/conexao_controller.dart';
import 'device/abridor_de_links.dart';
import 'device/ajustes_do_aparelho.dart';
import 'device/compartilhador.dart';
import 'device/gerente_de_posicao.dart';
import 'device/localizacao.dart';
import 'device/miniatura_da_foto.dart';
import 'device/seletor_de_foto.dart';
import 'fila/armazenamento_da_fila.dart';
import 'fila/fila_de_acoes.dart';
import 'theme/theme_controller.dart';

/// Tudo o que as telas precisam para falar com o servidor e com o aparelho,
/// reunido num lugar só. As telas pedem com `AppScope.of(context)` em vez de
/// receber controlador por controlador, e os testes entregam um
/// [AppServices] com cliente de mentira.
class AppServices {
  AppServices({
    required this.client,
    required this.auth,
    required this.theme,
    SeletorDeFoto? seletorDeFoto,
    Compartilhador? compartilhador,
    CepService? cep,
    Localizacao? localizacao,
    ArmazenamentoDaFila? armazenamentoDaFila,
    AbridorDeLinks? abridorDeLinks,
    AjustesDoAparelho? ajustes,
    GeradorDeMiniatura? geradorDeMiniatura,
  }) : seletorDeFoto = seletorDeFoto ?? SeletorDeFotoDoAparelho(),
       geradorDeMiniatura =
           geradorDeMiniatura ?? const GeradorDeMiniaturaNoAparelho(),
       compartilhador = compartilhador ?? const CompartilhadorDoSistema(),
       cep = cep ?? CepService(),
       localizacao = localizacao ?? const LocalizacaoDoAparelho(),
       armazenamentoDaFila = armazenamentoDaFila ?? ArmazenamentoEmArquivo(),
       abridorDeLinks = abridorDeLinks ?? const AbridorDeLinksDoAparelho(),
       ajustes = ajustes ?? const AjustesDoAparelhoNoSistema() {
    // Sair da conta desliga a posição **antes** de o token ir embora: com ele
    // o servidor ainda aceita apagar a última posição guardada. E descarta a
    // fila de ações, que é desta conta (a tela de Mais avisa antes).
    auth.antesDeSair = () async {
      await gerenteDePosicao.pararTudo();
      await fila.descartarTudo();
    };
    // O cliente conta se o servidor está ao alcance; quando ele volta, a fila
    // envia o que esperava.
    client.aoFalharRede = conexao.registrarFalhaDeRede;
    client.aoResponder = conexao.registrarContato;
    conexao.aoVoltar = () => unawaited(fila.enviarAgora());
  }

  /// Monta a partir do controlador de login, que já carrega o cliente da API.
  factory AppServices.from(AuthController auth, ThemeController theme) =>
      AppServices(client: auth.repository.client, auth: auth, theme: theme);

  final ApiClient client;
  final AuthController auth;
  final ThemeController theme;

  /// Câmera e galeria (foto do recebimento).
  final SeletorDeFoto seletorDeFoto;

  /// A miniatura de cada foto do anúncio, feita no aparelho antes de publicar
  /// (é ela que a lista do mapa mostra).
  final GeradorDeMiniatura geradorDeMiniatura;

  /// Folha de compartilhamento do sistema (PDF e arquivos dos documentos).
  final Compartilhador compartilhador;

  /// Consulta de CEP (preenche o endereço do cadastro).
  final CepService cep;

  /// O GPS e a permissão de localização (só para compartilhar a posição numa
  /// viagem).
  final Localizacao localizacao;

  /// Onde a fila de ações guarda o que espera a conexão (um arquivo por conta).
  final ArmazenamentoDaFila armazenamentoDaFila;

  /// Abre páginas no navegador e e-mails no aplicativo de e-mail (denúncia,
  /// política de privacidade, loja).
  final AbridorDeLinks abridorDeLinks;

  /// A página de ajustes deste aplicativo (reativar uma permissão negada).
  final AjustesDoAparelho ajustes;

  late final AdminApi admin = AdminApi(client);
  late final BloqueiosApi bloqueios = BloqueiosApi(client);
  late final ColetasApi coletas = ColetasApi(client);
  late final ComprasApi compras = ComprasApi(client);
  late final DocumentosApi documentos = DocumentosApi(client);
  late final FreteApi frete = FreteApi(client);
  late final MateriaisApi materiais = MateriaisApi(client);
  late final MensagensApi mensagens = MensagensApi(client);
  late final NotificacoesApi notificacoes = NotificacoesApi(client);
  late final PagamentosApi pagamentos = PagamentosApi(client);
  late final PosicaoApi posicao = PosicaoApi(client);
  late final PreferenciasApi preferencias = PreferenciasApi(client);
  late final RotaApi rota = RotaApi(client);
  late final TransporteApi transporte = TransporteApi(client);
  late final UsuariosApi usuarios = UsuariosApi(client);

  /// Quem manda a posição da carga ao servidor, uma viagem de cada vez que a
  /// pessoa ligou. Vive enquanto o aplicativo vive; sair da conta o desliga.
  late final GerenteDePosicao gerenteDePosicao = GerenteDePosicao(
    localizacao: localizacao,
    api: posicao,
  );

  /// Se o servidor está ao alcance e o que ele sabe fazer (é por aqui que o
  /// app sabe que pode enfileirar mensagens).
  late final ConexaoController conexao = ConexaoController(client: client);

  /// As ações feitas sem sinal, esperando para ir ao servidor.
  late final FilaDeAcoes fila = FilaDeAcoes(
    client: client,
    armazenamento: armazenamentoDaFila,
    conexao: conexao,
  );
}

/// Entrega o [AppServices] à árvore de widgets.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final escopo = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(escopo != null, 'AppScope ausente acima desta tela.');
    return escopo!.services;
  }

  /// Os serviços, ou `null` fora do app (um widget mostrado sozinho, num
  /// teste). Para o widget que funciona com menos sem eles: a foto do anúncio
  /// sem o endereço da API fica na miniatura.
  static AppServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}
