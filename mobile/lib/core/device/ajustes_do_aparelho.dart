import 'package:geolocator/geolocator.dart' as g;

/// Os ajustes do aparelho, na página deste aplicativo (onde a pessoa liga de
/// novo uma permissão que negou, como a câmera). Os testes entregam um de
/// mentira.
abstract class AjustesDoAparelho {
  /// Abre a página de ajustes do aplicativo. Nunca lança.
  Future<void> abrirOsDoApp();
}

/// A página de ajustes do aplicativo no Android e no iOS. Usa o que o
/// `geolocator` já traz (abre a página do app, serve para qualquer permissão),
/// em vez de um plugin só para isso.
class AjustesDoAparelhoNoSistema implements AjustesDoAparelho {
  const AjustesDoAparelhoNoSistema();

  @override
  Future<void> abrirOsDoApp() async {
    try {
      await g.Geolocator.openAppSettings();
    } on Object {
      // Sem a página de ajustes, a pessoa abre à mão: nada a fazer aqui.
    }
  }
}
