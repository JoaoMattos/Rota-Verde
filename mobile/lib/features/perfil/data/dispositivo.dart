import 'dart:io';

/// O sistema do aparelho em uma palavra ("iOS", "Android"), para a tela de
/// sessões e a de diagnóstico. Nunca lança.
String sistemaDoAparelho() {
  try {
    return switch (Platform.operatingSystem) {
      'ios' => 'iOS',
      'android' => 'Android',
      'macos' => 'macOS',
      'windows' => 'Windows',
      'linux' => 'Linux',
      final outro => outro,
    };
  } on Object {
    return 'Aparelho';
  }
}

/// O sistema com a versão, **só quando a versão que o aparelho informa é a do
/// sistema**: no iOS ela vem como "Version 17.2 (Build …)"; no Android é a do
/// núcleo do Linux (5.10…), que não é "Android 14", e mostrá-la como versão do
/// sistema enganaria quem lê o diagnóstico. Nos demais, só o nome.
String sistemaComVersao() {
  final nome = sistemaDoAparelho();
  try {
    if (Platform.isIOS) {
      final m = RegExp(
        r'Version\s+([\d.]+)',
      ).firstMatch(Platform.operatingSystemVersion);
      if (m != null) return '$nome ${m.group(1)}';
    }
  } on Object {
    // Sem a versão, vale o nome.
  }
  return nome;
}
