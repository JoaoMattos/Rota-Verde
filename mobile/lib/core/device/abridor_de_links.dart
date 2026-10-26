import 'package:url_launcher/url_launcher.dart';

/// Abre um endereço fora do aplicativo: uma página no navegador, ou um
/// `mailto:` no aplicativo de e-mail. Os testes entregam um de mentira.
abstract class AbridorDeLinks {
  /// `true` se algum aplicativo abriu o [endereco]; `false` se nenhum pôde (sem
  /// navegador, sem aplicativo de e-mail configurado). Nunca lança: quem chama
  /// decide o que fazer quando não abriu (copiar o endereço, por exemplo).
  Future<bool> abrir(Uri endereco);
}

/// O navegador e o aplicativo de e-mail do aparelho (`url_launcher`).
class AbridorDeLinksDoAparelho implements AbridorDeLinks {
  const AbridorDeLinksDoAparelho();

  @override
  Future<bool> abrir(Uri endereco) async {
    try {
      return await launchUrl(endereco, mode: LaunchMode.externalApplication);
    } on Object {
      return false;
    }
  }
}
