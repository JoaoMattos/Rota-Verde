import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda qual tema está ativo (claro, escuro ou do sistema) e mantém a
/// escolha entre uma sessão e outra.
///
/// É um `ChangeNotifier`: quem constrói a árvore de widgets (`main.dart`)
/// escuta `notifyListeners()` para redesenhar o `MaterialApp` assim que o
/// tema muda, sem reiniciar o aplicativo.
class ThemeController extends ChangeNotifier {
  ThemeController();

  /// Chave usada em `SharedPreferences`. Compartilhada com os testes.
  static const String chavePreferencia = 'theme_mode';

  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  /// Lê a preferência salva no aparelho, se houver.
  ///
  /// Chamado uma vez, em `main()`, antes de `runApp`: sem preferência salva,
  /// o aplicativo abre seguindo o tema do sistema.
  Future<void> carregar() async {
    final preferencias = await SharedPreferences.getInstance();
    final modo = _fromString(preferencias.getString(chavePreferencia));
    if (modo != null && modo != _themeMode) {
      _themeMode = modo;
      notifyListeners();
    }
  }

  /// Troca o tema ativo, salva a escolha e avisa quem estiver ouvindo.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    final preferencias = await SharedPreferences.getInstance();
    await preferencias.setString(chavePreferencia, _toString(mode));
  }

  /// A pessoa já escolheu um tema neste aparelho (e não é só o padrão).
  Future<bool> temEscolhaSalva() async {
    final preferencias = await SharedPreferences.getInstance();
    return preferencias.getString(chavePreferencia) != null;
  }

  /// O tema como o servidor o guarda em `aparencia.tema`: `claro`, `escuro` ou
  /// `sistema`.
  static String paraServidor(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'claro',
    ThemeMode.dark => 'escuro',
    ThemeMode.system => 'sistema',
  };

  /// O tema de um valor do servidor, ou `null` se não for um dos três.
  static ThemeMode? doServidor(Object? valor) =>
      valor is String ? _fromString(valor) : null;

  /// Aplica a preferência de tema vinda de `GET /preferencias`, para quem
  /// está autenticado. Aceita os valores do servidor (`claro`, `escuro`,
  /// `sistema`) e os nomes em inglês que o aparelho guarda.
  Future<void> syncWithRemotePreferences(String? remoteTheme) async {
    final modo = _fromString(remoteTheme);
    if (modo == null) return;
    await setThemeMode(modo);
  }

  static ThemeMode? _fromString(String? valor) {
    switch (valor) {
      case 'light':
      case 'claro':
        return ThemeMode.light;
      case 'dark':
      case 'escuro':
        return ThemeMode.dark;
      case 'system':
      case 'sistema':
        return ThemeMode.system;
      default:
        return null;
    }
  }

  static String _toString(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}
