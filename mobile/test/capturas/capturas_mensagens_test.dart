import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';

import '../support/capturas.dart';
import '../support/dispositivos.dart';
import '../support/fontes.dart';
import '../support/mensagens_de_mentira.dart';
import '../support/servidor_de_mentira.dart';

/// Capturas do módulo de mensagens: conversas, conversa, busca, anexo, imagem e
/// conversa nova (telas 8.1 a 8.6). Pulado sem `CAPTURAS`.
void main() {
  final pular = pastaDeCapturas == null ? 'defina CAPTURAS para gravar' : null;
  setUpAll(() async {
    await cargarFontes();
    usarGravadorDeCapturas();
  });

  void escuro(WidgetTester tester, bool valor) {
    tester.platformDispatcher.platformBrightnessTestValue = valor
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$nome.png'));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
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
        'O pagamento foi confirmado e o valor está em custódia.',
        criadoEm: '2026-10-25T11:00:00.000Z',
      ),
      eventoJson(
        3,
        'transporte_contratado',
        'Transporte contratado. A transportadora passa a acompanhar esta '
            'conversa e combina por aqui a retirada do material.',
        criadoEm: '2026-10-25T11:20:00.000Z',
      ),
      mensagemJson(
        4,
        texto: 'Bom dia! Pode retirar às 9h, o portão 2 estará aberto.',
        criadoEm: '2026-10-25T12:00:00.000Z',
      ),
      mensagemJson(
        5,
        remetenteId: 9,
        nome: 'Coop. Recicla Norte',
        texto: 'Combinado. Posso mandar uma foto da carga?',
        criadoEm: '2026-10-25T12:30:00.000Z',
      ),
      mensagemJson(
        6,
        anexoTipo: 'image/png',
        anexoNome: 'carga.png',
        texto: 'Assim está o material hoje.',
        criadoEm: '2026-10-25T13:00:00.000Z',
      ),
    ],
    leitura: [
      reciboJson(
        2,
        'Plasmar Embalagens',
        ultimaLeituraEm: '2026-10-25T12:45:00.000Z',
      ),
    ],
  );

  for (final modoEscuro in [false, true]) {
    final s = modoEscuro ? 'escuro' : 'claro';

    testWidgets('conversas $s', (tester) async {
      escuro(tester, modoEscuro);
      await abrirMensagens(
        tester,
        ServidorDeMentira(),
        conversas: [
          conversaJson(
            11,
            ultima: ultimaJson(
              texto: 'Bom dia! Pode retirar às 9h.',
              criadoEm: '2026-10-25T12:00:00.000Z',
            ),
            naoLidas: 2,
          ),
          conversaJson(
            12,
            papel: 'gerador',
            resumo: 'Papelão OCC',
            status: 'em_transito',
            outras: [
              parteJson(30, 'TransLog Express', papel: 'transportadora'),
            ],
            novo: true,
          ),
          conversaJson(
            13,
            resumo: 'Big bag de PP',
            outras: [parteJson(3, 'Vale Verde Papéis')],
            ultima: ultimaJson(
              texto: 'Obrigado, recebi tudo certo.',
              remetenteId: 9,
              criadoEm: '2026-10-24T12:00:00.000Z',
            ),
            status: 'finalizada',
          ),
          conversaJson(
            14,
            papel: 'transportadora',
            resumo: 'Filme stretch PEBD',
            outras: [parteJson(2, 'Plasmar Embalagens')],
            ultima: ultimaJson(
              tipo: 'sistema',
              evento: 'transporte_a_caminho',
              remetenteId: null,
              criadoEm: '2026-10-22T12:00:00.000Z',
            ),
            status: 'em_transito',
          ),
        ],
      );
      await foto(tester, '8.1-conversas-$s');
    }, skip: pular != null);

    testWidgets('conversa $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json('GET mensagens/11', conversa)
        ..json('GET mensagens/anexo/6', anexoJson(nome: 'carga.png'));
      await abrirConversaDeTeste(tester, servidor);
      await foto(tester, '8.2-conversa-$s');

      await tocar(tester, find.byIcon(Icons.search_rounded));
      await tester.enterText(find.byType(TextField).first, 'retirar');
      await foto(tester, '8.3-buscar-na-conversa-$s');
      await tocar(tester, find.byIcon(Icons.close_rounded));

      await tocar(tester, find.byType(Image));
      await foto(tester, '8.5-ver-imagem-$s');
      await tocar(tester, find.byTooltip('Fechar'));
      await desmontar(tester);
    }, skip: pular != null);

    testWidgets('anexar $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json('GET mensagens/11', conversa)
        ..json('GET mensagens/anexo/6', anexoJson(nome: 'carga.png'));
      await abrirConversaDeTeste(
        tester,
        servidor,
        seletor: SeletorDeMentira(
          foto: FotoEscolhida(bytes: pngMinimo, mime: 'image/png'),
        ),
      );
      await tocar(tester, find.byTooltip('Anexar imagem'));
      await foto(tester, '8.4-anexar-imagem-$s');
      await tocar(tester, find.text('Escolher da galeria'));
      await tester.enterText(find.byType(TextField), 'Segue a foto da carga.');
      await foto(tester, '8.4-foto-pronta-$s');
      await desmontar(tester);
    }, skip: pular != null);

    testWidgets('conversa nova $s', (tester) async {
      escuro(tester, modoEscuro);
      final servidor = ServidorDeMentira()
        ..json('GET mensagens/11', aberturaJson([]));
      await abrirConversaDeTeste(tester, servidor);
      await foto(tester, '8.6-conversa-nova-$s');
      await desmontar(tester);
    }, skip: pular != null);
  }
}
