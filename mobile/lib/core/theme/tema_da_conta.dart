import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/endpoints/preferencias_api.dart';
import 'theme_controller.dart';

/// O tema que acompanha a conta: vale no aparelho na hora e **sobe** para o
/// servidor (`PATCH /preferencias`, `aparencia.tema`), para a pessoa o ver em
/// outro aparelho.
///
/// Duas fontes com papéis diferentes, como na web (`tema.js`): o aparelho é a
/// fonte **rápida** (vale antes de qualquer rede) e o servidor é a **verdadeira**
/// (é ele que viaja entre aparelhos). Na divergência, o servidor vence. A
/// exceção é a escolha **antiga**, feita neste aparelho antes de o app falar
/// com o servidor sobre tema: ela ainda nunca subiu, e deixar o servidor (que
/// responde "sistema" quando não tem nada guardado) desfazê-la seria uma
/// regressão visível. Por isso cada conta guarda se este aparelho já
/// sincronizou, e só então o servidor passa a mandar.
class TemaDaConta {
  TemaDaConta({
    required this.theme,
    required this.api,
    required this.usuarioId,
  });

  final ThemeController theme;
  final PreferenciasApi api;
  final int usuarioId;

  String get _chaveSincronizado => 'tema_sincronizado.$usuarioId';

  /// Compara o tema deste aparelho com o da conta e acerta o que divergir. Não
  /// lança: sem rede, o aparelho segue com o que tem.
  Future<void> reconciliar() async {
    final ThemeMode? remoto;
    try {
      remoto = ThemeController.doServidor(_temaDe(await api.getPreferencias()));
    } on Object {
      return;
    }
    if (remoto == null) return;
    final prefs = await SharedPreferences.getInstance();
    final sincronizado = prefs.getBool(_chaveSincronizado) ?? false;
    if (!sincronizado &&
        await theme.temEscolhaSalva() &&
        theme.themeMode != remoto) {
      // Escolha só deste aparelho, que nunca subiu: sobe.
      await salvar(theme.themeMode);
      return;
    }
    await theme.setThemeMode(remoto);
    await prefs.setBool(_chaveSincronizado, true);
  }

  /// Grava o tema na conta. `true` se o servidor confirmou; `false` deixa o
  /// tema valendo só neste aparelho (quem chama avisa a pessoa).
  Future<bool> salvar(ThemeMode modo) async {
    try {
      await api.updatePreferencias({
        'aparencia': {'tema': ThemeController.paraServidor(modo)},
      });
    } on Object {
      return false;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chaveSincronizado, true);
    return true;
  }

  static Object? _temaDe(Object? resposta) => switch (resposta) {
    {'aparencia': {'tema': final Object? tema}} => tema,
    _ => null,
  };
}
