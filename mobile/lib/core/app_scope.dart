import 'package:flutter/widgets.dart';

import '../features/auth/presentation/controllers/auth_controller.dart';
import 'api/api_client.dart';
import 'api/endpoints/admin_api.dart';
import 'api/endpoints/coletas_api.dart';
import 'api/endpoints/compras_api.dart';
import 'api/endpoints/documentos_api.dart';
import 'api/endpoints/frete_api.dart';
import 'api/endpoints/materiais_api.dart';
import 'api/endpoints/mensagens_api.dart';
import 'api/endpoints/notificacoes_api.dart';
import 'api/endpoints/pagamentos_api.dart';
import 'api/endpoints/preferencias_api.dart';
import 'api/endpoints/transporte_api.dart';
import 'api/endpoints/usuarios_api.dart';
import 'cep/cep_service.dart';
import 'device/compartilhador.dart';
import 'device/seletor_de_foto.dart';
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
  }) : seletorDeFoto = seletorDeFoto ?? SeletorDeFotoDoAparelho(),
       compartilhador = compartilhador ?? const CompartilhadorDoSistema(),
       cep = cep ?? CepService();

  /// Monta a partir do controlador de login, que já carrega o cliente da API.
  factory AppServices.from(AuthController auth, ThemeController theme) =>
      AppServices(client: auth.repository.client, auth: auth, theme: theme);

  final ApiClient client;
  final AuthController auth;
  final ThemeController theme;

  /// Câmera e galeria (foto do recebimento).
  final SeletorDeFoto seletorDeFoto;

  /// Folha de compartilhamento do sistema (PDF e arquivos dos documentos).
  final Compartilhador compartilhador;

  /// Consulta de CEP (preenche o endereço do cadastro).
  final CepService cep;

  late final AdminApi admin = AdminApi(client);
  late final ColetasApi coletas = ColetasApi(client);
  late final ComprasApi compras = ComprasApi(client);
  late final DocumentosApi documentos = DocumentosApi(client);
  late final FreteApi frete = FreteApi(client);
  late final MateriaisApi materiais = MateriaisApi(client);
  late final MensagensApi mensagens = MensagensApi(client);
  late final NotificacoesApi notificacoes = NotificacoesApi(client);
  late final PagamentosApi pagamentos = PagamentosApi(client);
  late final PreferenciasApi preferencias = PreferenciasApi(client);
  late final TransporteApi transporte = TransporteApi(client);
  late final UsuariosApi usuarios = UsuariosApi(client);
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

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}
