import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/theme/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('comeca no tema do sistema quando nao ha preferencia salva', () async {
    final controller = ThemeController();
    expect(controller.themeMode, ThemeMode.system);

    await controller.carregar();
    expect(controller.themeMode, ThemeMode.system);
  });

  test('setThemeMode salva a escolha e avisa quem esta ouvindo', () async {
    final controller = ThemeController();
    var notificacoes = 0;
    controller.addListener(() => notificacoes++);

    await controller.setThemeMode(ThemeMode.dark);

    expect(controller.themeMode, ThemeMode.dark);
    expect(notificacoes, 1);

    final preferencias = await SharedPreferences.getInstance();
    expect(
      preferencias.getString(ThemeController.chavePreferencia),
      'dark',
    );
  });

  test('carregar le a preferencia salva por uma sessao anterior', () async {
    SharedPreferences.setMockInitialValues({
      ThemeController.chavePreferencia: 'light',
    });

    final controller = ThemeController();
    await controller.carregar();

    expect(controller.themeMode, ThemeMode.light);
  });

  test('setThemeMode nao notifica quando o modo repete o atual', () async {
    final controller = ThemeController();
    var notificacoes = 0;
    controller.addListener(() => notificacoes++);

    await controller.setThemeMode(ThemeMode.system);

    expect(notificacoes, 0);
  });

  test('syncWithRemotePreferences aplica o tema vindo da API', () async {
    final controller = ThemeController();

    await controller.syncWithRemotePreferences('dark');
    expect(controller.themeMode, ThemeMode.dark);
  });

  test('syncWithRemotePreferences ignora valor nulo ou desconhecido', () async {
    final controller = ThemeController();
    await controller.setThemeMode(ThemeMode.light);

    await controller.syncWithRemotePreferences(null);
    expect(controller.themeMode, ThemeMode.light);

    await controller.syncWithRemotePreferences('sistema-solar');
    expect(controller.themeMode, ThemeMode.light);
  });
}
