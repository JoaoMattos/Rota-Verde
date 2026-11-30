import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/config/env.dart';

/// O que as lojas leem do projeto (permissões, textos de permissão, manifesto de
/// privacidade, chave de assinatura, imagens) e as fichas em
/// `docs/lojas/fichas-das-lojas.md` têm de contar a **mesma história**. Estes
/// testes falham quando alguém mexe num lado e esquece do outro: uma permissão
/// nova sem justificativa nas fichas é rejeição na revisão.
///
/// Rodam na pasta `mobile/` (onde o `flutter test` roda).
void main() {
  /// Sem o `\r` do fim de linha: num clone do Windows com `core.autocrlf`
  /// ligado as fichas chegam com CRLF, e as expressões abaixo (que procuram
  /// `\n`) deixavam de achar as seções — três falhas que não eram do texto.
  String ler(String caminho) =>
      File(caminho).readAsStringSync().replaceAll('\r\n', '\n');

  /// O XML sem os comentários (os do manifesto citam permissões que o app NÃO
  /// pede, para explicar por quê).
  String semComentarios(String xml) =>
      xml.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

  final fichas = ler('docs/lojas/fichas-das-lojas.md');

  group('Android', () {
    final manifesto = semComentarios(
      ler('android/app/src/main/AndroidManifest.xml'),
    );

    test('pede só estas permissões, e nunca a localização "o tempo todo"', () {
      final pedidas = RegExp(
        r'<uses-permission\s+android:name="([^"]+)"',
      ).allMatches(manifesto).map((m) => m.group(1)!).toSet();

      expect(pedidas, {
        'android.permission.INTERNET',
        'android.permission.ACCESS_FINE_LOCATION',
        'android.permission.ACCESS_COARSE_LOCATION',
        'android.permission.FOREGROUND_SERVICE',
        'android.permission.FOREGROUND_SERVICE_LOCATION',
        'android.permission.POST_NOTIFICATIONS',
      });
      expect(manifesto, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
      // Cada uma delas está explicada nas fichas.
      expect(fichas, contains('ACCESS_BACKGROUND_LOCATION'));
      expect(fichas, contains('Serviço em primeiro plano'));
    });

    test('sem backup automático e só em pé', () {
      expect(manifesto, contains('android:allowBackup="false"'));
      expect(manifesto, contains('android:fullBackupContent="false"'));
      expect(manifesto, contains('android:screenOrientation="portrait"'));
    });

    test('a chave de assinatura e as senhas nunca entram no git', () {
      final ignorado = ler('.gitignore').split('\n').map((l) => l.trim());
      for (final padrao in ['key.properties', '*.jks', '*.keystore']) {
        expect(ignorado, contains(padrao), reason: padrao);
      }

      final gradle = ler('android/app/build.gradle.kts');
      expect(gradle, contains('key.properties'));
      expect(
        gradle,
        isNot(matches(RegExp(r'storePassword\s*=\s*"'))),
        reason: 'senha escrita no build.gradle',
      );
      expect(
        gradle,
        isNot(matches(RegExp(r'keyPassword\s*=\s*"'))),
        reason: 'senha escrita no build.gradle',
      );

      // O modelo versionado não pode trazer segredo: as senhas vêm vazias.
      final modelo = ler('android/key.properties.example');
      expect(modelo, matches(RegExp(r'^storePassword=$', multiLine: true)));
      expect(modelo, matches(RegExp(r'^keyPassword=$', multiLine: true)));
    });

    test('a versão publicada é encolhida (R8) e tira recursos sem uso', () {
      final gradle = ler('android/app/build.gradle.kts');
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('isShrinkResources = true'));
    });
  });

  group('iOS', () {
    final plist = ler('ios/Runner/Info.plist');

    test('só estas permissões, com o texto que as fichas mostram', () {
      final textos = {
        for (final m in RegExp(
          r'<key>(NS\w+UsageDescription)</key>\s*<string>([^<]*)</string>',
        ).allMatches(plist))
          m.group(1)!: m.group(2)!,
      };

      expect(textos.keys.toSet(), {
        'NSCameraUsageDescription',
        'NSPhotoLibraryUsageDescription',
        'NSLocationWhenInUseUsageDescription',
      });
      for (final e in textos.entries) {
        expect(e.value.trim(), isNotEmpty, reason: e.key);
        expect(
          fichas,
          contains(e.value),
          reason: '${e.key} não está nas fichas',
        );
      }
    });

    test('segundo plano só de localização, sem criptografia a declarar', () {
      final modos = RegExp(
        r'<key>UIBackgroundModes</key>\s*<array>(.*?)</array>',
        dotAll: true,
      ).firstMatch(plist)!.group(1)!;
      expect(
        RegExp(
          r'<string>([^<]*)</string>',
        ).allMatches(modos).map((m) => m.group(1)),
        ['location'],
      );
      expect(
        plist,
        matches(
          RegExp(
            r'<key>ITSAppUsesNonExemptEncryption</key>\s*<false/>',
            multiLine: true,
          ),
        ),
      );
    });

    test('só iPhone, com o manifesto de privacidade no projeto', () {
      final projeto = ler('ios/Runner.xcodeproj/project.pbxproj');
      expect(projeto, contains('TARGETED_DEVICE_FAMILY = 1;'));
      expect(projeto, isNot(contains('TARGETED_DEVICE_FAMILY = "1,2";')));
      expect(projeto, contains('PrivacyInfo.xcprivacy'));
    });

    test(
      'o manifesto de privacidade não rastreia e declara os dados das fichas',
      () {
        final manifesto = ler('ios/Runner/PrivacyInfo.xcprivacy');

        expect(
          manifesto,
          matches(
            RegExp(r'<key>NSPrivacyTracking</key>\s*<false/>', multiLine: true),
          ),
        );
        expect(
          manifesto,
          matches(
            RegExp(
              r'<key>NSPrivacyTrackingDomains</key>\s*<array/>',
              multiLine: true,
            ),
          ),
        );

        final tipos = RegExp(
          r'<key>NSPrivacyCollectedDataType</key>\s*<string>NSPrivacyCollectedDataType(\w+)</string>',
        ).allMatches(manifesto).map((m) => m.group(1)!).toSet();
        expect(tipos, {
          'Name',
          'EmailAddress',
          'PhysicalAddress',
          'OtherUserContactInfo',
          'PreciseLocation',
          'PhotosorVideos',
          'EmailsorTextMessages',
          'OtherFinancialInfo',
          'UserID',
          'OtherUsageData',
        });
        // O app não coleta telefone: a ficha diz, e o manifesto não o declara.
        expect(manifesto, isNot(contains('PhoneNumber')));
        expect(fichas, contains('não coleta telefone'));
      },
    );
  });

  group('versão', () {
    test('a da tela "Sobre o app" é a mesma do pacote (pubspec)', () {
      final m = RegExp(
        r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$',
        multiLine: true,
      ).firstMatch(ler('pubspec.yaml'));
      expect(m, isNotNull, reason: 'o pubspec precisa de "versão+build"');

      expect(
        AppConfig.versao,
        m!.group(1),
        reason:
            'mudou a versão do pubspec? mude o padrão de AppConfig.versao '
            '(lib/core/config/env.dart) e o --dart-define=APP_VERSION do envio',
      );
      // As lojas recusam um número de build repetido, e ele começa em 1.
      expect(int.parse(m.group(2)!), greaterThanOrEqualTo(1));
    });
  });

  group('imagens', () {
    ({int largura, int altura, int tipoDeCor}) png(String caminho) {
      final b = File(caminho).readAsBytesSync();
      expect(b.sublist(1, 4), 'PNG'.codeUnits, reason: '$caminho não é PNG');
      final d = b.buffer.asByteData();
      return (
        largura: d.getUint32(16),
        altura: d.getUint32(20),
        tipoDeCor: b[25],
      );
    }

    test('as imagens da Google Play têm o tamanho que ela pede', () {
      final icone = png('store/icone-512.png');
      expect((icone.largura, icone.altura), (512, 512));
      final grafico = png('store/grafico-de-recursos-1024x500.png');
      expect((grafico.largura, grafico.altura), (1024, 500));
    });

    test(
      'as capturas das lojas têm o tamanho exigido e não têm canal alfa',
      () {
        for (final (loja, largura, altura) in [
          ('ios', 1290, 2796), // iPhone 6,9"
          ('android', 1080, 2160), // proporção 2:1, o máximo da Play
        ]) {
          final capturas = Directory('store/capturas/$loja')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.png'))
              .toList();
          // A Play pede pelo menos 2; a App Store, de 1 a 10.
          expect(capturas.length, inInclusiveRange(2, 10), reason: loja);
          for (final f in capturas) {
            final i = png(f.path);
            expect((i.largura, i.altura), (largura, altura), reason: f.path);
            expect(i.tipoDeCor, 2, reason: '${f.path} tem canal alfa');
          }
        }
      },
    );

    test('o ícone do iOS é quadrado e sem canal alfa (a App Store recusa)', () {
      final pasta = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
      final icones = pasta
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.png'))
          .toList();
      expect(icones, isNotEmpty);
      for (final f in icones) {
        final i = png(f.path);
        expect(i.largura, i.altura, reason: f.path);
        expect(i.tipoDeCor, 2, reason: '${f.path} tem canal alfa');
      }
      final grande = png('${pasta.path}/Icon-App-1024x1024@1x.png');
      expect((grande.largura, grande.altura), (1024, 1024));
    });
  });

  group('fichas das lojas', () {
    /// O texto de uma seção `### título` das fichas, até a próxima.
    String secao(String titulo) {
      final inicio = fichas.indexOf('### $titulo');
      expect(inicio, isNonNegative, reason: 'sem a seção "$titulo"');
      final resto = fichas.substring(inicio + titulo.length + 4);
      final fim = RegExp(r'\n(###? |---)').firstMatch(resto)?.start;
      return fim == null ? resto : resto.substring(0, fim);
    }

    /// O que está no bloco de código (``` … ```) da seção.
    String codigo(String titulo) {
      final m = RegExp(
        r'```\n(.*?)\n```',
        dotAll: true,
      ).firstMatch(secao(titulo));
      expect(m, isNotNull, reason: 'a seção "$titulo" não tem bloco de código');
      return m!.group(1)!;
    }

    /// O que está na citação (`> …`) da seção.
    String citacao(String titulo) => secao(titulo)
        .split('\n')
        .where((l) => l.startsWith('> '))
        .map((l) => l.substring(2))
        .join(' ')
        .trim();

    int tamanho(String s) => s.runes.length;

    test('cada texto cabe no limite da loja', () {
      expect(
        tamanho(citacao('Descrição curta (Google Play, até 80 caracteres)')),
        lessThanOrEqualTo(80),
      );
      expect(
        tamanho(citacao('Texto promocional (App Store, até 170 caracteres)')),
        lessThanOrEqualTo(170),
      );
      expect(
        tamanho(
          codigo('Descrição completa (as duas lojas, até 4000 caracteres)'),
        ),
        lessThanOrEqualTo(4000),
      );
      expect(
        tamanho(
          codigo(
            'Palavras-chave (App Store, até 100 caracteres, sem espaço depois da vírgula)',
          ),
        ),
        lessThanOrEqualTo(100),
      );
      expect(tamanho('Rota Verde'), lessThanOrEqualTo(30));
      expect(tamanho('Resíduo vira negócio'), lessThanOrEqualTo(30));
      expect(fichas, contains('**Resíduo vira negócio**'));
    });

    test('as palavras-chave não têm espaço depois da vírgula', () {
      final chaves = codigo(
        'Palavras-chave (App Store, até 100 caracteres, sem espaço depois da vírgula)',
      );
      expect(chaves, isNot(contains(', ')));
    });

    test('nenhum texto promete pagamento real: o pagamento é simulado', () {
      final textos = [
        citacao('Descrição curta (Google Play, até 80 caracteres)'),
        citacao('Texto promocional (App Store, até 170 caracteres)'),
        codigo('Descrição completa (as duas lojas, até 4000 caracteres)'),
      ].join('\n');
      expect(textos, contains('SIMULADO'));
      expect(textos.toLowerCase(), isNot(contains('pagamento real')));
    });
  });
}
