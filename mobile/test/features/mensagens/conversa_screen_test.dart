import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';
import 'package:rota_verde/core/ui/buttons.dart';
import 'package:rota_verde/features/mensagens/data/conversa.dart';

import '../../support/dispositivos.dart';
import '../../support/fontes.dart';
import '../../support/mensagens_de_mentira.dart';
import '../../support/servidor_de_mentira.dart';

void main() {
  setUpAll(cargarFontes);

  late ServidorDeMentira servidor;

  setUp(() {
    servidor = ServidorDeMentira();
  });

  Finder botao(String rotulo) => find.widgetWithText(JButton, rotulo);
  Finder enviar() => find.byTooltip('Enviar');
  Finder campo() => find.byType(TextField);

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> escrever(WidgetTester tester, String texto) async {
    await tester.enterText(campo(), texto);
    await tester.pumpAndSettle();
  }

  final conversa = aberturaJson(
    [
      eventoJson(
        1,
        'compra_aceita',
        'A compra foi aceita pelo vendedor.',
        criadoEm: '2026-10-24T12:00:00.000Z',
      ),
      eventoJson(
        2,
        'pagamento_confirmado',
        'O pagamento foi confirmado e está em custódia.',
        criadoEm: '2026-10-25T11:00:00.000Z',
      ),
      mensagemJson(
        3,
        texto: 'Bom dia! Pode retirar às 9h.',
        criadoEm: '2026-10-25T12:00:00.000Z',
      ),
      mensagemJson(
        4,
        remetenteId: 9,
        nome: 'Coop. Recicla Norte',
        texto: 'Combinado, obrigado.',
        criadoEm: '2026-10-25T12:30:00.000Z',
      ),
    ],
    leitura: [
      reciboJson(
        2,
        'Plasmar Embalagens',
        ultimaLeituraEm: '2026-10-25T13:00:00.000Z',
      ),
    ],
  );

  group('a conversa', () {
    testWidgets('mostra a coleta fixada no alto e quem escreveu cada recado', (
      tester,
    ) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);

      expect(find.text('Plasmar Embalagens'), findsOneWidget);
      expect(find.text('Coleta #11 · Aparas de PEAD'), findsOneWidget);
      expect(find.text('Agendada'), findsOneWidget);
      expect(find.text('Bom dia! Pode retirar às 9h.'), findsOneWidget);
      expect(find.text('Combinado, obrigado.'), findsOneWidget);
      // Em conversa de duas pessoas o nome não se repete em cada balão.
      expect(find.text('Coop. Recicla Norte'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('as atualizações da transação entram como cartões do sistema', (
      tester,
    ) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);

      expect(find.text('Compra aceita'), findsOneWidget);
      expect(find.text('A compra foi aceita pelo vendedor.'), findsOneWidget);
      expect(find.text('Pagamento confirmado'), findsOneWidget);
      expect(
        find.text('O pagamento foi confirmado e está em custódia.'),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('os dias se separam por "Hoje" e "Ontem"', (tester) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);

      expect(find.text('ONTEM'), findsOneWidget);
      expect(find.text('HOJE'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('a hora de cada mensagem é a do aparelho', (tester) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);

      expect(
        find.text(horaDoAparelho('2026-10-25T12:00:00.000Z')),
        findsWidgets,
      );
      expect(
        find.text(horaDoAparelho('2026-10-25T12:30:00.000Z')),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('a mensagem minha mostra "visto" quando o outro já leu', (
      tester,
    ) async {
      servidor.json('GET mensagens/11', conversa);
      await abrirConversaDeTeste(tester, servidor);

      expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
      expect(find.byIcon(Icons.done_rounded), findsNothing);
      await desmontar(tester);
    });

    testWidgets('e só "enviado" quando o outro ainda não leu', (tester) async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson(
          [
            mensagemJson(
              4,
              remetenteId: 9,
              nome: 'Coop',
              texto: 'Combinado.',
              criadoEm: '2026-10-25T12:30:00.000Z',
            ),
          ],
          leitura: [reciboJson(2, 'Plasmar Embalagens')],
        ),
      );
      await abrirConversaDeTeste(tester, servidor);

      expect(find.byIcon(Icons.done_rounded), findsOneWidget);
      expect(find.byIcon(Icons.done_all_rounded), findsNothing);
      await desmontar(tester);
    });

    testWidgets('com mais de uma outra parte, cada balão leva o nome', (
      tester,
    ) async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson(
          [
            mensagemJson(3, texto: 'Bom dia!'),
            mensagemJson(
              4,
              remetenteId: 30,
              nome: 'TransLog Express',
              texto: 'Chego às 9h.',
            ),
          ],
          leitura: [
            reciboJson(2, 'Plasmar Embalagens'),
            reciboJson(30, 'TransLog Express', papel: 'transportadora'),
          ],
        ),
      );
      await abrirConversaDeTeste(tester, servidor);

      expect(find.text('Plasmar Embalagens'), findsNWidgets(2));
      expect(find.text('TransLog Express'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('a conversa que passou do teto avisa', (tester) async {
      servidor.json(
        'GET mensagens/11',
        aberturaJson([mensagemJson(3, texto: 'a')], truncado: true),
      );
      await abrirConversaDeTeste(tester, servidor);
      expect(
        find.text('Mostrando só as mensagens mais recentes desta conversa.'),
        findsOneWidget,
      );
      await desmontar(tester);
    });

    testWidgets('quem não é parte lê o motivo, com tentativa de novo', (
      tester,
    ) async {
      servidor.erro(
        'GET mensagens/11',
        'Apenas os participantes da coleta têm acesso a esta conversa',
        status: 403,
      );
      await abrirConversaDeTeste(tester, servidor);
      expect(find.text('Não foi possível abrir a conversa'), findsOneWidget);
      expect(find.textContaining('Apenas os participantes'), findsOneWidget);

      servidor.json('GET mensagens/11', conversa);
      await tocar(tester, botao('Tentar de novo'));
      expect(find.text('Combinado, obrigado.'), findsOneWidget);
      await desmontar(tester);
    });
  });

  group('a conversa vazia', () {
    setUp(() {
      servidor.json('GET mensagens/11', aberturaJson([]));
    });

    testWidgets('diz que dá para começar, com frases sugeridas', (
      tester,
    ) async {
      await abrirConversaDeTeste(tester, servidor);
      expect(
        find.text('Envie uma mensagem para iniciar o chat'),
        findsOneWidget,
      );
      for (final s in PapelNaConversa.comprador.sugestoes) {
        expect(find.text(s), findsOneWidget);
      }
      await desmontar(tester);
    });

    testWidgets('a frase só vai para o campo: nada é enviado sozinho', (
      tester,
    ) async {
      await abrirConversaDeTeste(tester, servidor);
      final frase = PapelNaConversa.comprador.sugestoes.first;
      await tocar(tester, find.text(frase));

      expect(tester.widget<TextField>(campo()).controller!.text, frase);
      expect(servidor.de('POST mensagens/11'), isEmpty);
      await desmontar(tester);
    });

    testWidgets('as frases mudam com o papel de quem escreve', (tester) async {
      await abrirConversaDeTeste(
        tester,
        servidor,
        papel: PapelNaConversa.transportadora,
      );
      for (final s in PapelNaConversa.transportadora.sugestoes) {
        expect(find.text(s), findsOneWidget);
      }
      expect(
        find.text(PapelNaConversa.comprador.sugestoes.first),
        findsNothing,
      );
      await desmontar(tester);
    });

    testWidgets('sem papel conhecido, não sugere nada', (tester) async {
      await abrirConversaDeTeste(tester, servidor, papel: null);
      expect(find.text('COMEÇAR COM'), findsNothing);
      await desmontar(tester);
    });
  });

  group('enviar', () {
    setUp(() {
      servidor.json('GET mensagens/11', conversa);
    });

    testWidgets('o botão só liga com algo para enviar', (tester) async {
      await abrirConversaDeTeste(tester, servidor);
      expect(
        tester
            .widget<Opacity>(
              find.ancestor(of: enviar(), matching: find.byType(Opacity)).first,
            )
            .opacity,
        0.4,
      );
      await escrever(tester, 'Oi');
      expect(
        tester
            .widget<Opacity>(
              find.ancestor(of: enviar(), matching: find.byType(Opacity)).first,
            )
            .opacity,
        1,
      );
      await desmontar(tester);
    });

    testWidgets('manda o texto, mostra o balão e limpa o campo', (
      tester,
    ) async {
      servidor.json(
        'POST mensagens/11',
        mensagemJson(
          5,
          remetenteId: 9,
          nome: 'Coop',
          texto: 'Chego em 20 minutos.',
          criadoEm: '2026-10-25T14:00:00.000Z',
        ),
      );
      await abrirConversaDeTeste(tester, servidor);
      await escrever(tester, '  Chego em 20 minutos.  ');
      await tocar(tester, enviar());

      expect(servidor.de('POST mensagens/11').single.corpo, {
        'texto': 'Chego em 20 minutos.',
      });
      expect(find.text('Chego em 20 minutos.'), findsOneWidget);
      expect(tester.widget<TextField>(campo()).controller!.text, isEmpty);
      await desmontar(tester);
    });

    testWidgets('a falha mostra o motivo e não apaga o que foi escrito', (
      tester,
    ) async {
      servidor.erro(
        'POST mensagens/11',
        'Você não participa mais desta coleta.',
      );
      await abrirConversaDeTeste(tester, servidor);
      await escrever(tester, 'Oi, tudo bem?');
      await tocar(tester, enviar());

      expect(
        find.text('Você não participa mais desta coleta.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(campo()).controller!.text,
        'Oi, tudo bem?',
      );
      // Voltar a digitar tira o aviso.
      await escrever(tester, 'Oi, tudo bem? Alguém aí?');
      expect(find.text('Você não participa mais desta coleta.'), findsNothing);
      await desmontar(tester);
    });
  });

  group('anexar uma foto', () {
    late SeletorDeMentira seletor;

    setUp(() {
      seletor = SeletorDeMentira(
        foto: FotoEscolhida(bytes: pngMinimo, mime: 'image/png'),
      );
      servidor.json('GET mensagens/11', conversa);
    });

    Future<void> escolherDaGaleria(WidgetTester tester) async {
      await tocar(tester, find.byTooltip('Anexar imagem'));
      expect(find.text('Tirar foto'), findsOneWidget);
      await tocar(tester, find.text('Escolher da galeria'));
    }

    testWidgets('abre a escolha, mostra a foto pronta e a envia', (
      tester,
    ) async {
      servidor.json(
        'POST mensagens/11',
        mensagemJson(
          5,
          remetenteId: 9,
          nome: 'Coop',
          anexoTipo: 'image/png',
          anexoNome: 'foto.png',
          criadoEm: '2026-10-25T14:00:00.000Z',
        ),
      );
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await escolherDaGaleria(tester);

      expect(seletor.pedidos, [OrigemDaFoto.galeria]);
      expect(find.text('Foto pronta para enviar'), findsOneWidget);

      await tocar(tester, enviar());
      final corpo = servidor.de('POST mensagens/11').single.corpo as Map;
      expect(corpo.containsKey('texto'), isFalse);
      expect((corpo['anexo'] as Map)['tipo'], 'image/png');
      expect(
        (corpo['anexo'] as Map)['conteudo'],
        startsWith('data:image/png;base64,'),
      );
      expect(find.text('Foto pronta para enviar'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('a câmera tem a própria opção', (tester) async {
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await tocar(tester, find.byTooltip('Anexar imagem'));
      await tocar(tester, find.text('Tirar foto'));
      expect(seletor.pedidos, [OrigemDaFoto.camera]);
      await desmontar(tester);
    });

    testWidgets('"Remover" tira a foto pendente', (tester) async {
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await escolherDaGaleria(tester);
      await tocar(tester, botao('Remover'));
      expect(find.text('Foto pronta para enviar'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('desistir da escolha não anexa nada', (tester) async {
      seletor.foto = null;
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await escolherDaGaleria(tester);
      expect(find.text('Foto pronta para enviar'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('sem permissão da galeria, leva aos ajustes do aparelho', (
      tester,
    ) async {
      final ajustes = AjustesDeMentira();
      seletor.erro = const FotoIndisponivel(
        'O aplicativo não tem permissão para a galeria. Libere nas '
        'configurações do aparelho.',
        permissaoNegada: true,
      );
      await abrirConversaDeTeste(
        tester,
        servidor,
        seletor: seletor,
        ajustes: ajustes,
      );
      await escolherDaGaleria(tester);

      expect(ajustes.aberturas, 0);
      await tocar(tester, find.text('Abrir os ajustes'));
      expect(ajustes.aberturas, 1);
      await desmontar(tester);
    });

    testWidgets('outro erro de foto não oferece os ajustes', (tester) async {
      seletor.erro = const FotoIndisponivel(
        'Não foi possível abrir a galeria.',
      );
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await escolherDaGaleria(tester);

      expect(find.text('Não foi possível abrir a galeria.'), findsOneWidget);
      expect(find.text('Abrir os ajustes'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('sem permissão, diz o que fazer', (tester) async {
      seletor.erro = const FotoIndisponivel(
        'O aplicativo não tem permissão para a câmera. Libere nas '
        'configurações do aparelho.',
      );
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await escolherDaGaleria(tester);
      expect(find.textContaining('Libere nas configurações'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('foto grande demais volta com o aviso do servidor', (
      tester,
    ) async {
      seletor.foto = FotoEscolhida(bytes: Uint8List(2 * 1024 * 1024 + 64));
      await abrirConversaDeTeste(tester, servidor, seletor: seletor);
      await escolherDaGaleria(tester);
      expect(
        find.text(
          'A imagem deve ter no máximo 2 MB. Reduza a resolução e tente novamente.',
        ),
        findsOneWidget,
      );
      expect(find.text('Foto pronta para enviar'), findsNothing);
      await desmontar(tester);
    });
  });

  group('as fotos da conversa', () {
    final comFoto = aberturaJson([
      mensagemJson(
        3,
        anexoTipo: 'image/png',
        anexoNome: 'carga.png',
        texto: 'Assim está a carga.',
      ),
    ]);

    testWidgets('a imagem é buscada à parte e aparece no balão', (
      tester,
    ) async {
      servidor
        ..json('GET mensagens/11', comFoto)
        ..json('GET mensagens/anexo/3', anexoJson(nome: 'carga.png'));
      await abrirConversaDeTeste(tester, servidor);

      expect(servidor.de('GET mensagens/anexo/3'), hasLength(1));
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Assim está a carga.'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('tocar abre a foto em tela cheia, que se compartilha', (
      tester,
    ) async {
      final compartilhador = CompartilhadorDeMentira();
      servidor
        ..json('GET mensagens/11', comFoto)
        ..json('GET mensagens/anexo/3', anexoJson(nome: 'carga.png'));
      await abrirConversaDeTeste(
        tester,
        servidor,
        compartilhador: compartilhador,
      );

      await tocar(tester, find.byType(Image));
      expect(find.byTooltip('Compartilhar'), findsOneWidget);
      expect(find.byTooltip('Fechar'), findsOneWidget);

      await tocar(tester, find.byTooltip('Compartilhar'));
      expect(compartilhador.enviados, hasLength(1));
      expect(compartilhador.enviados.single.nome, 'carga.png');
      expect(compartilhador.enviados.single.mime, 'image/png');
      expect(compartilhador.enviados.single.bytes, pngMinimo);

      await tocar(tester, find.byTooltip('Fechar'));
      expect(find.byTooltip('Compartilhar'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('se o compartilhamento falha, avisa', (tester) async {
      final compartilhador = CompartilhadorDeMentira()
        ..erro = StateError('sem folha');
      servidor
        ..json('GET mensagens/11', comFoto)
        ..json('GET mensagens/anexo/3', anexoJson());
      await abrirConversaDeTeste(
        tester,
        servidor,
        compartilhador: compartilhador,
      );
      await tocar(tester, find.byType(Image));
      await tocar(tester, find.byTooltip('Compartilhar'));
      expect(find.text('Não foi possível compartilhar'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tocar(tester, find.byTooltip('Fechar'));
      await desmontar(tester);
    });

    testWidgets('a imagem que não carrega oferece tentar de novo', (
      tester,
    ) async {
      servidor
        ..json('GET mensagens/11', comFoto)
        ..erro('GET mensagens/anexo/3', 'caiu', status: 500);
      await abrirConversaDeTeste(tester, servidor);
      expect(find.text('Não foi possível carregar a imagem.'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      servidor.json('GET mensagens/anexo/3', anexoJson());
      await tocar(tester, find.text('Tentar de novo'));
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Não foi possível carregar a imagem.'), findsNothing);
      await desmontar(tester);
    });
  });

  group('buscar na conversa', () {
    setUp(() {
      servidor.json('GET mensagens/11', conversa);
    });

    Future<void> abrirBusca(WidgetTester tester) =>
        tocar(tester, find.byIcon(Icons.search_rounded));

    testWidgets('mostra os trechos achados e o contador', (tester) async {
      await abrirConversaDeTeste(tester, servidor);
      await abrirBusca(tester);
      await tester.enterText(campo().first, 'retirar');
      await tester.pumpAndSettle();

      expect(find.text('1 resultado'), findsOneWidget);
      expect(
        find.textContaining('Bom dia! Pode retirar', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Combinado, obrigado.'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('o contador vai para o plural', (tester) async {
      await abrirConversaDeTeste(tester, servidor);
      await abrirBusca(tester);
      await tester.enterText(campo().first, 'foi');
      await tester.pumpAndSettle();
      expect(find.text('2 resultados'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('sem resultado, diz o texto da web', (tester) async {
      await abrirConversaDeTeste(tester, servidor);
      await abrirBusca(tester);
      await tester.enterText(campo().first, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma mensagem encontrada'), findsOneWidget);
      await desmontar(tester);
    });

    testWidgets('fechar a busca devolve a conversa inteira', (tester) async {
      await abrirConversaDeTeste(tester, servidor);
      await abrirBusca(tester);
      await tester.enterText(campo().first, 'retirar');
      await tester.pumpAndSettle();
      await tocar(tester, find.byIcon(Icons.close_rounded));

      expect(find.text('Combinado, obrigado.'), findsOneWidget);
      expect(find.text('1 resultado'), findsNothing);
      await desmontar(tester);
    });

    testWidgets('a busca não pede nada ao servidor', (tester) async {
      await abrirConversaDeTeste(tester, servidor);
      servidor.chamadas.clear();
      await abrirBusca(tester);
      await tester.enterText(campo().first, 'retirar');
      await tester.pumpAndSettle();
      expect(servidor.chamadas, isEmpty);
      await desmontar(tester);
    });
  });

  group('mensagem nova sem recarregar (polling)', () {
    testWidgets('a mensagem do outro aparece sozinha e a leitura é marcada', (
      tester,
    ) async {
      servidor
        ..json('GET mensagens/11', conversa)
        ..json('POST mensagens/11/lida', {
          'ultimaLeituraEm': '2026-10-25T14:00:00.000Z',
          'leitura': [reciboJson(2, 'Plasmar Embalagens')],
        })
        ..json(
          'GET mensagens/11/novas',
          novasJson([
            mensagemJson(
              5,
              texto: 'Cheguei no portão.',
              criadoEm: '2026-10-25T14:00:00.000Z',
            ),
          ], ultimoId: 5),
        );
      await abrirConversaDeTeste(
        tester,
        servidor,
        intervaloMinimo: const Duration(seconds: 1),
      );
      expect(find.text('Cheguei no portão.'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('Cheguei no portão.'), findsOneWidget);
      expect(servidor.de('GET mensagens/11/novas').first.consulta, {
        'depoisDe': '4',
      });
      expect(servidor.de('POST mensagens/11/lida'), isNotEmpty);
      await desmontar(tester);
    });

    testWidgets('em segundo plano para; ao voltar, marca a leitura e busca', (
      tester,
    ) async {
      servidor
        ..json('GET mensagens/11', conversa)
        ..json('POST mensagens/11/lida', {
          'ultimaLeituraEm': '2026-10-25T14:00:00.000Z',
          'leitura': [reciboJson(2, 'Plasmar Embalagens')],
        })
        ..json('GET mensagens/11/novas', novasJson([], ultimoId: 4));
      await abrirConversaDeTeste(
        tester,
        servidor,
        intervaloMinimo: const Duration(seconds: 1),
      );

      // O sistema passa por estados intermediários, nesta ordem.
      for (final e in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(e);
      }
      servidor.chamadas.clear();
      await tester.pump(const Duration(seconds: 10));
      expect(servidor.chamadas, isEmpty);

      for (final e in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(e);
      }
      await tester.pump();
      await tester.pumpAndSettle();
      expect(servidor.de('POST mensagens/11/lida'), hasLength(1));
      expect(servidor.de('GET mensagens/11/novas'), isNotEmpty);
      await desmontar(tester);
    });
  });
}
