import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/device/localizacao.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/transporte/data/consentimento_de_posicao.dart';
import 'package:rota_verde/features/transporte/presentation/rota_screen.dart';

import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/servidor_de_mentira.dart';
import '../../support/transporte_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;
  late LocalizacaoDeMentira gps;

  setUp(() {
    servidor = ServidorDeMentira()
      ..json('GET coletas/13', coletaDaViagem(13, status: 'em_transito'))
      ..json('PUT posicao/13', {'gravada': true})
      ..json('DELETE posicao/13', {'ok': true});
    gps = LocalizacaoDeMentira();
  });

  Map<String, dynamic> aceita(
    int id,
    int coletaId, {
    String coletaStatus = 'agendada',
    String titulo = 'Aparas de PEAD',
  }) => propostaDeFrete(
    id,
    coletaId: coletaId,
    minha: true,
    status: 'aceita',
    transportadoraId: 30,
    coletaStatus: coletaStatus,
    titulo: titulo,
    respondidaEm: '2026-10-25T11:00:00.000Z',
  );

  final emTransito = aceita(
    3,
    13,
    titulo: 'Big bag de PP',
    coletaStatus: 'em_transito',
  );

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> abrirViagem(WidgetTester tester) async {
    await abrirRota(
      tester,
      servidor,
      propostas: [emTransito],
      localizacao: gps,
    );
    await tocar(tester, find.text('Big bag de PP'));
  }

  Future<void> aceitarEConsentir(WidgetTester tester) async {
    await tocar(tester, botao('Compartilhar posição'));
    await tocar(tester, botao('Aceitar e compartilhar'));
  }

  Future<void> fecharAFolha(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
  }

  /// O compartilhamento liga um relógio; o teste que o deixa ligado o desliga,
  /// como a casca faz ao sair (o teste não monta a casca).
  Future<void> desligar(WidgetTester tester) async {
    await AppScope.of(
      tester.element(find.byType(RotaScreen)),
    ).gerenteDePosicao.pararTudo();
    await tester.pumpAndSettle();
  }

  group('a seção da viagem', () {
    testWidgets('só a viagem em trânsito tem a posição', (tester) async {
      await abrirRota(
        tester,
        servidor,
        propostas: [aceita(1, 11)],
        localizacao: gps,
      );
      servidor.json('GET coletas/11', coletaDaViagem(11));
      await tocar(tester, find.text('Aparas de PEAD'));

      expect(find.text('Posição para o comprador'), findsNothing);
    });

    testWidgets('em trânsito, começa desligada e promete pouco', (
      tester,
    ) async {
      await abrirViagem(tester);

      expect(find.text('Posição para o comprador'), findsOneWidget);
      expect(find.text('Posição desligada'), findsOneWidget);
      expect(botao('Compartilhar posição'), findsOneWidget);
      // Nada foi lido nem enviado só por abrir a viagem.
      expect(gps.escutas, 0);
      expect(servidor.de('PUT posicao/13'), isEmpty);
    });
  });

  group('o consentimento', () {
    testWidgets('mostra o que será compartilhado, e a versão do texto', (
      tester,
    ) async {
      await abrirViagem(tester);
      await tocar(tester, botao('Compartilhar posição'));

      expect(find.text('Compartilhar a posição?'), findsOneWidget);
      for (final item in itensDoConsentimentoDePosicao) {
        expect(find.text(item.titulo), findsOneWidget);
        expect(find.text(item.texto), findsOneWidget);
      }
      expect(
        find.text('Versão do texto: $versaoDoConsentimentoDePosicao'),
        findsOneWidget,
      );
    });

    testWidgets('"Agora não" não liga nada', (tester) async {
      await abrirViagem(tester);
      await tocar(tester, botao('Compartilhar posição'));
      await tocar(tester, botao('Agora não'));

      expect(find.text('Compartilhar a posição?'), findsNothing);
      expect(find.text('Posição desligada'), findsOneWidget);
      expect(gps.escutas, 0);
      expect(servidor.de('PUT posicao/13'), isEmpty);
    });

    testWidgets('fechar a folha também recusa', (tester) async {
      await abrirViagem(tester);
      await tocar(tester, botao('Compartilhar posição'));
      await tester.tap(find.byTooltip('Fechar').last);
      await tester.pumpAndSettle();

      expect(gps.escutas, 0);
      expect(find.text('Posição desligada'), findsOneWidget);
    });
  });

  group('compartilhar', () {
    testWidgets('só diz "compartilhando" depois que o servidor recebe', (
      tester,
    ) async {
      await abrirViagem(tester);
      await aceitarEConsentir(tester);

      // Aceitou e o GPS está escutando, mas nada chegou ao servidor ainda.
      expect(gps.escutando, isTrue);
      expect(find.text('Ligando o compartilhamento…'), findsOneWidget);
      expect(find.text('Compartilhando a posição'), findsNothing);
      expect(servidor.de('PUT posicao/13'), isEmpty);

      gps.emitir(-22.9056, -47.0608, DateTime.now(), precisaoM: 8);
      await tester.pumpAndSettle();

      final corpo = servidor.de('PUT posicao/13').single.corpo! as Map;
      expect(corpo['latitude'], -22.9056);
      expect(corpo['longitude'], -47.0608);
      expect(corpo['precisaoM'], 8);
      // O servidor guarda qual texto a pessoa aceitou.
      expect(corpo['consentimento'], versaoDoConsentimentoDePosicao);
      expect(find.text('Compartilhando a posição'), findsOneWidget);
      expect(botao('Parar de compartilhar'), findsOneWidget);
      await desligar(tester);
    });

    testWidgets('a lista da rota marca a viagem com a posição ligada', (
      tester,
    ) async {
      await abrirViagem(tester);
      await aceitarEConsentir(tester);
      await fecharAFolha(tester);
      // Ligando ainda: o cartão não afirma nada.
      expect(find.text('Posição ligada'), findsNothing);

      gps.emitir(-22.9, -47.0, DateTime.now());
      await tester.pumpAndSettle();
      expect(find.text('Posição ligada'), findsOneWidget);
      await desligar(tester);
    });

    testWidgets('a posição continua ligada ao fechar e reabrir a viagem', (
      tester,
    ) async {
      await abrirViagem(tester);
      await aceitarEConsentir(tester);
      gps.emitir(-22.9, -47.0, DateTime.now());
      await tester.pumpAndSettle();
      await fecharAFolha(tester);

      await tocar(tester, find.text('Big bag de PP'));
      expect(find.text('Compartilhando a posição'), findsOneWidget);
      // Não pede o consentimento de novo: já está ligada.
      expect(botao('Parar de compartilhar'), findsOneWidget);
      await desligar(tester);
    });

    testWidgets('o servidor diz que a carga saiu de trânsito: para e explica', (
      tester,
    ) async {
      servidor.erro('PUT posicao/13', 'fora de trânsito', status: 409);
      await abrirViagem(tester);
      await aceitarEConsentir(tester);

      gps.emitir(-22.9, -47.0, DateTime.now());
      await tester.pumpAndSettle();

      expect(find.text('Compartilhando a posição'), findsNothing);
      expect(find.text('Posição desligada'), findsOneWidget);
      expect(
        find.text(
          'A carga não está mais em trânsito, então o compartilhamento '
          'parou.',
        ),
        findsOneWidget,
      );
      expect(gps.escutando, isFalse);
    });

    testWidgets('envio que falha não vira "compartilhando"', (tester) async {
      servidor.erro('PUT posicao/13', 'caiu', status: 500);
      await abrirViagem(tester);
      await aceitarEConsentir(tester);

      gps.emitir(-22.9, -47.0, DateTime.now());
      await tester.pumpAndSettle();

      // O servidor foi chamado e não recebeu: a tela não afirma o contrário,
      // e continua tentando.
      expect(servidor.de('PUT posicao/13'), hasLength(1));
      expect(find.text('Compartilhando a posição'), findsNothing);
      expect(find.text('Ligando o compartilhamento…'), findsOneWidget);
      expect(botao('Parar de compartilhar'), findsOneWidget);
      await desligar(tester);
    });
  });

  group('a permissão', () {
    testWidgets('recusada para sempre: explica e leva aos ajustes', (
      tester,
    ) async {
      gps.permissao = EstadoDaPermissao.negadaParaSempre;
      await abrirViagem(tester);
      await aceitarEConsentir(tester);

      expect(
        find.textContaining('o sistema não pergunta mais'),
        findsOneWidget,
      );
      expect(gps.escutas, 0);
      expect(find.text('Posição desligada'), findsOneWidget);

      await tocar(tester, find.text('Abrir ajustes'));
      expect(gps.ajustesAbertos, [EstadoDaPermissao.negadaParaSempre]);
    });

    testWidgets(
      'localização do aparelho desligada: explica e leva aos ajustes',
      (tester) async {
        gps.permissao = EstadoDaPermissao.servicoDesligado;
        await abrirViagem(tester);
        await aceitarEConsentir(tester);

        expect(
          find.textContaining('A localização do aparelho está desligada'),
          findsOneWidget,
        );
        await tocar(tester, find.text('Abrir ajustes'));
        expect(gps.ajustesAbertos, [EstadoDaPermissao.servicoDesligado]);
        expect(gps.escutas, 0);
      },
    );

    testWidgets('negada agora: tenta de novo sem repetir o consentimento', (
      tester,
    ) async {
      gps
        ..permissao = EstadoDaPermissao.negada
        ..aoPedir = EstadoDaPermissao.negada;
      await abrirViagem(tester);
      await aceitarEConsentir(tester);

      expect(find.textContaining('não foi concedida'), findsOneWidget);
      expect(gps.escutas, 0);

      // Agora a pessoa concede.
      gps.aoPedir = EstadoDaPermissao.concedida;
      await tocar(tester, find.text('Tentar de novo'));

      expect(find.text('Compartilhar a posição?'), findsNothing);
      expect(gps.escutando, isTrue);
      expect(find.text('Ligando o compartilhamento…'), findsOneWidget);
      await desligar(tester);
    });
  });

  group('parar', () {
    Future<void> ligado(WidgetTester tester) async {
      await abrirViagem(tester);
      await aceitarEConsentir(tester);
      gps.emitir(-22.9, -47.0, DateTime.now());
      await tester.pumpAndSettle();
      expect(find.text('Compartilhando a posição'), findsOneWidget);
    }

    testWidgets('apaga a posição, solta o GPS e diz o que aconteceu', (
      tester,
    ) async {
      await ligado(tester);
      await tocar(tester, botao('Parar de compartilhar'));

      expect(servidor.de('DELETE posicao/13'), hasLength(1));
      expect(gps.escutando, isFalse);
      expect(find.text('Compartilhamento encerrado'), findsOneWidget);
      expect(
        find.text('A última posição foi apagada do servidor.'),
        findsOneWidget,
      );
      expect(find.text('Posição desligada'), findsOneWidget);
      expect(botao('Compartilhar posição'), findsOneWidget);
    });

    testWidgets(
      'se o servidor não apaga, diz isso em vez de dizer que apagou',
      (tester) async {
        servidor.erro('DELETE posicao/13', 'caiu', status: 500);
        await ligado(tester);
        await tocar(tester, botao('Parar de compartilhar'));

        expect(gps.escutando, isFalse);
        expect(
          find.textContaining('não foi possível apagar a última posição agora'),
          findsOneWidget,
        );
        expect(
          find.text('A última posição foi apagada do servidor.'),
          findsNothing,
        );
      },
    );

    testWidgets('ligar de novo pede o consentimento outra vez', (tester) async {
      await ligado(tester);
      await tocar(tester, botao('Parar de compartilhar'));
      await tocar(tester, botao('Compartilhar posição'));

      expect(find.text('Compartilhar a posição?'), findsOneWidget);
    });

    testWidgets('sair da conta desliga antes de o token acabar', (
      tester,
    ) async {
      String? autorizacao;
      servidor.rota('DELETE posicao/13', (r) {
        autorizacao = r.headers['Authorization'];
        return jsonResposta({'ok': true});
      });
      await ligado(tester);
      final s = AppScope.of(tester.element(find.byType(RotaScreen)));

      await s.auth.logout();
      await tester.pumpAndSettle();

      expect(servidor.de('DELETE posicao/13'), hasLength(1));
      expect(autorizacao, 'Bearer token');
      expect(s.gerenteDePosicao.quantas, 0);
      expect(gps.escutando, isFalse);
    });
  });

  testWidgets('o texto do consentimento só muda junto com a versão', (
    tester,
  ) async {
    // Se este teste falha, o texto mudou: atualize a versão em
    // `versaoDoConsentimentoDePosicao` e o texto aqui, juntos. O servidor
    // guarda, a cada viagem, qual versão a pessoa aceitou.
    expect(versaoDoConsentimentoDePosicao, '2026-10-26');
    expect(
      textoCompletoDoConsentimentoDePosicao(),
      'O que é compartilhado: A posição do seu aparelho (latitude e '
      'longitude), a cada cerca de 15 segundos. Nada além disso: nem o '
      'trajeto, nem seus contatos, nem outros aplicativos.\n'
      'Com quem: Só com o comprador desta entrega, para ele saber quando a '
      'carga chega. O vendedor e as outras pessoas não veem.\n'
      'Por quanto tempo: Só enquanto a carga estiver em trânsito e você '
      'mantiver o compartilhamento ligado. O Rota Verde guarda apenas a '
      'última posição, sem histórico do trajeto, e a apaga quando você para '
      'ou a entrega termina.\n'
      'Com o aplicativo em segundo plano: O compartilhamento continua com a '
      'tela bloqueada ou com outro aplicativo aberto. No iPhone, a barra azul '
      'do sistema mostra que a localização está em uso; no Android, um aviso '
      'fixo nas notificações faz o mesmo, se as notificações do aplicativo '
      'estiverem permitidas.\n'
      'Parar quando quiser: Em "Parar de compartilhar", na viagem. A posição '
      'guardada é apagada na hora. Vale só para esta viagem: na próxima, o '
      'aplicativo pergunta de novo.',
    );
  });
}
