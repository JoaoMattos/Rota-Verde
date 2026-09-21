import 'package:flutter/material.dart';

/// Estado da barra inferior: aba ativa, histórico para o botão voltar do
/// sistema, e o sinal de pausa/retomada de atualizações automáticas
/// (polling) quando o aplicativo sai e volta de segundo plano.
class NavigationController extends ChangeNotifier with WidgetsBindingObserver {
  NavigationController({int initialIndex = 0}) : _currentIndex = initialIndex {
    _history.add(initialIndex);
    WidgetsBinding.instance.addObserver(this);
  }

  int _currentIndex;
  final List<int> _history = [];
  bool _pollingPaused = false;
  bool _disposed = false;

  /// Índice da aba visível no `IndexedStack`.
  int get currentIndex => _currentIndex;

  /// `true` enquanto o aplicativo está em segundo plano: quem faz polling
  /// (notificações, chat, localização) deve consultar isto antes de agendar
  /// a próxima chamada.
  bool get pollingPaused => _pollingPaused;

  /// `true` quando há para onde voltar antes de fechar o aplicativo.
  bool get canGoBack => _history.length > 1;

  void reset() {
    _currentIndex = 0;
    _history
      ..clear()
      ..add(0);
    notifyListeners();
  }

  /// Troca a aba ativa e empilha o índice anterior no histórico.
  void selectTab(int index) {
    if (index == _currentIndex) return;
    _currentIndex = index;
    _history.add(index);
    notifyListeners();
  }

  /// Desfaz a última troca de aba. Devolve `false`, sem efeito, quando não
  /// há histórico — sinal de que o botão voltar deve fechar o aplicativo.
  bool goBack() {
    if (!canGoBack) return false;
    _history.removeLast();
    _currentIndex = _history.last;
    notifyListeners();
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _setPollingPaused(true);
      case AppLifecycleState.resumed:
        _setPollingPaused(false);
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  void _setPollingPaused(bool value) {
    if (_disposed || _pollingPaused == value) return;
    _pollingPaused = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
