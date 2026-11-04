import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/features/mensagens/data/conversa.dart';
import 'package:rota_verde/features/mensagens/data/mensagem.dart';

import '../../support/dispositivos.dart';
import '../../support/mensagens_de_mentira.dart';

Mensagem ler(Map<String, dynamic> json) => Mensagem.fromJson(json);

void main() {
  group('Mensagem.fromJson', () {
    test('uma mensagem de pessoa', () {
      final m = ler(mensagemJson(7, texto: '  Bom dia!  '));
      expect(m.id, 7);
      expect(m.coletaId, 11);
      expect(m.doSistema, isFalse);
      expect(m.texto, 'Bom dia!');
      expect(m.remetenteNome, 'Plasmar Embalagens');
      expect(m.temAnexo, isFalse);
      expect(m.ehMinha(2), isTrue);
      expect(m.ehMinha(9), isFalse);
    });

    test('uma linha do sistema não é de ninguém', () {
      final m = ler(eventoJson(3, 'compra_aceita', 'A compra foi aceita.'));
      expect(m.doSistema, isTrue);
      expect(m.remetenteId, isNull);
      expect(m.evento, 'compra_aceita');
      expect(m.ehMinha(9), isFalse);
    });

    test('só imagem: sem texto, com anexo', () {
      final m = ler(
        mensagemJson(
          8,
          anexoTipo: 'image/jpeg',
          anexoNome: 'foto.jpg',
          texto: '   ',
        ),
      );
      expect(m.texto, isNull);
      expect(m.temAnexo, isTrue);
      expect(m.anexoNome, 'foto.jpg');
    });

    test('o horário vem convertido para o aparelho', () {
      final m = ler(mensagemJson(1, criadoEm: '2026-10-25T12:30:00.000Z'));
      expect(m.criadoEm, DateTime.utc(2026, 10, 25, 12, 30).toLocal());
    });

    test('mensagensDaLista deixa de fora a linha ilegível', () {
      final lidas = mensagensDaLista([
        mensagemJson(1, texto: 'a'),
        'solta',
        {'id': 2},
        mensagemJson(3, texto: 'c'),
      ]);
      expect(lidas.map((m) => m.id), [1, 3]);
      expect(mensagensDaLista(null), isEmpty);
    });
  });

  group('eventos do sistema', () {
    test('cada evento tem nome e ícone', () {
      for (final e in EventoDoSistema.values) {
        expect(EventoDoSistema.doCodigo(e.codigo), e);
        expect(rotuloDoEvento(e.codigo), e.rotulo);
        expect(iconeDoEvento(e.codigo), e.icone);
      }
      expect(rotuloDoEvento('pagamento_confirmado'), 'Pagamento confirmado');
    });

    test('um evento desconhecido não quebra nem mostra o código cru', () {
      expect(rotuloDoEvento('evento_novo'), 'Atualização da transação');
      expect(rotuloDoEvento(null), 'Atualização da transação');
    });
  });

  group('statusDeLeitura', () {
    final minha = ler(
      mensagemJson(1, remetenteId: 9, criadoEm: '2026-10-25T12:00:00.000Z'),
    );
    ReciboDeLeitura recibo(String nome, String? quando) => ReciboDeLeitura(
      usuarioId: nome.hashCode,
      nome: nome,
      ultimaLeituraEm: quando == null ? null : DateTime.parse(quando).toLocal(),
    );

    test('sem outras partes, só enviado', () {
      final s = statusDeLeitura(minha, const []);
      expect(s.estado, StatusDeLeitura.enviado);
      expect(s.detalhe, isNull);
    });

    test('a outra parte leu depois: visto', () {
      final s = statusDeLeitura(minha, [
        recibo('Plasmar', '2026-10-25T12:05:00.000Z'),
      ]);
      expect(s.estado, StatusDeLeitura.visto);
      expect(s.detalhe, isNull);
    });

    test('a outra parte leu antes da mensagem: ainda enviado', () {
      final s = statusDeLeitura(minha, [
        recibo('Plasmar', '2026-10-25T11:59:00.000Z'),
      ]);
      expect(s.estado, StatusDeLeitura.enviado);
    });

    test('quem nunca abriu a conversa não viu', () {
      final s = statusDeLeitura(minha, [recibo('Plasmar', null)]);
      expect(s.estado, StatusDeLeitura.enviado);
    });

    test('com duas outras partes, só é visto quando as duas leram', () {
      final umaViu = statusDeLeitura(minha, [
        recibo('Plasmar', '2026-10-25T12:05:00.000Z'),
        recibo('TransLog', null),
      ]);
      expect(umaViu.estado, StatusDeLeitura.enviado);
      expect(umaViu.detalhe, 'Visto por: Plasmar');

      final duasViram = statusDeLeitura(minha, [
        recibo('Plasmar', '2026-10-25T12:05:00.000Z'),
        recibo('TransLog', '2026-10-25T12:06:00.000Z'),
      ]);
      expect(duasViram.estado, StatusDeLeitura.visto);
      expect(duasViram.detalhe, 'Visto por: Plasmar, TransLog');

      final ninguem = statusDeLeitura(minha, [
        recibo('Plasmar', null),
        recibo('TransLog', null),
      ]);
      expect(ninguem.detalhe, 'Ainda não visto');
    });

    test('ReciboDeLeitura.fromJson', () {
      final r = ReciboDeLeitura.fromJson(
        reciboJson(2, ' Plasmar ', ultimaLeituraEm: '2026-10-25T12:05:00.000Z'),
      );
      expect(r.usuarioId, 2);
      expect(r.nome, 'Plasmar');
      expect(r.ultimaLeituraEm, DateTime.utc(2026, 10, 25, 12, 5).toLocal());
      expect(
        ReciboDeLeitura.fromJson(reciboJson(3, 'X')).ultimaLeituraEm,
        isNull,
      );
    });
  });

  group('AnexoDaMensagem', () {
    test('lê a data URL do servidor e decodifica os bytes', () {
      final a = AnexoDaMensagem.fromJson(anexoJson());
      expect(a.tipo, 'image/png');
      expect(a.nome, 'foto.png');
      expect(a.bytes, pngMinimo);
      expect(a.conteudo, startsWith('data:image/png;base64,'));
    });

    test('nome em branco vira "imagem"', () {
      expect(AnexoDaMensagem.fromJson(anexoJson(nome: '  ')).nome, 'imagem');
    });

    test('conteúdo que não é imagem em data URL é erro', () {
      for (final conteudo in [
        'data:text/html;base64,AAAA',
        'sem-virgula',
        'data:image/png;base64,###',
        null,
      ]) {
        expect(
          () => AnexoDaMensagem.fromJson({
            'tipo': 'image/png',
            'nome': 'x',
            'conteudo': conteudo,
          }),
          throwsA(isA<ApiException>()),
          reason: '$conteudo',
        );
      }
    });

    test('deImagem monta o corpo do envio', () {
      final a = AnexoDaMensagem.deImagem(
        tipo: 'image/jpeg',
        nome: 'foto.jpg',
        bytes: Uint8List.fromList([1, 2, 3]),
      );
      expect(a.paraEnvio(), {
        'tipo': 'image/jpeg',
        'nome': 'foto.jpg',
        'conteudo': 'data:image/jpeg;base64,${base64Encode([1, 2, 3])}',
      });
    });
  });

  group('respostas do servidor', () {
    test('ConversaAberta', () {
      final a = ConversaAberta.fromJson(
        aberturaJson([mensagemJson(1, texto: 'oi')], truncado: true),
      );
      expect(a.mensagens, hasLength(1));
      expect(a.recibos.single.nome, 'Plasmar Embalagens');
      expect(a.truncado, isTrue);
      expect(
        () => ConversaAberta.fromJson('nada'),
        throwsA(isA<ApiException>()),
      );
    });

    test('MensagensNovas, com o padrão quando o servidor não manda o id', () {
      final n = MensagensNovas.fromJson(
        novasJson([mensagemJson(5, texto: 'a')], ultimoId: 5, completo: false),
        depoisDe: 4,
      );
      expect(n.ultimoId, 5);
      expect(n.completo, isFalse);

      final vazia = MensagensNovas.fromJson({'data': []}, depoisDe: 9);
      expect(vazia.ultimoId, 9);
      expect(vazia.completo, isTrue);
      expect(
        () => MensagensNovas.fromJson(null, depoisDe: 0),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('Conversa', () {
    Conversa conversa(Map<String, dynamic> json) => Conversa.fromJson(json);

    test('lê a linha da lista', () {
      final c = conversa(
        conversaJson(
          11,
          papel: 'transportadora',
          status: 'em_transito',
          ultima: ultimaJson(texto: 'Chego às 9h'),
          naoLidas: 3,
          novo: true,
        ),
      );
      expect(c.coletaId, 11);
      expect(c.papel, PapelNaConversa.transportadora);
      expect(c.statusColeta, 'em_transito');
      expect(c.resumoMaterial, 'Aparas de PEAD');
      expect(c.outras.single.nome, 'Plasmar Embalagens');
      expect(c.outras.single.papel, PapelNaConversa.gerador);
      expect(c.naoLidas, 3);
      expect(c.novo, isTrue);
    });

    test('o nome: uma parte, várias ou nenhuma', () {
      expect(conversa(conversaJson(1)).nome, 'Plasmar Embalagens');
      expect(
        conversa(
          conversaJson(
            1,
            outras: [parteJson(2, 'Plasmar'), parteJson(3, 'TransLog')],
          ),
        ).nome,
        'Plasmar +1',
      );
      expect(conversa(conversaJson(14, outras: [])).nome, 'Coleta #14');
    });

    test('a prévia diz quem falou e o que', () {
      String previa(Map<String, dynamic>? ultima) =>
          conversa(conversaJson(1, ultima: ultima)).previa(9);

      expect(previa(null), 'Nenhuma mensagem ainda');
      expect(previa(ultimaJson(texto: 'Olá')), 'Olá');
      expect(previa(ultimaJson(texto: 'Olá', remetenteId: 9)), 'Você: Olá');
      expect(
        previa(ultimaJson(anexoTipo: 'image/png', remetenteId: 9)),
        'Você: Imagem',
      );
      expect(previa(ultimaJson(anexoTipo: 'image/png')), 'Imagem');
      expect(
        previa(
          ultimaJson(
            tipo: 'sistema',
            evento: 'pagamento_confirmado',
            remetenteId: null,
          ),
        ),
        'Pagamento confirmado',
      );
      expect(previa(ultimaJson()), 'Nenhuma mensagem ainda');
    });

    test('papel desconhecido não derruba a leitura', () {
      expect(conversa(conversaJson(1, papel: 'estranho')).papel, isNull);
    });

    test(
      'conversasDaResposta aceita { data } e lista solta, e pula o lixo',
      () {
        final linha = conversaJson(1);
        expect(
          conversasDaResposta({
            'data': [
              linha,
              'lixo',
              {'coletaId': 'x'},
            ],
          }),
          hasLength(1),
        );
        expect(conversasDaResposta([linha, linha]), hasLength(2));
        expect(
          () => conversasDaResposta({'x': 1}),
          throwsA(isA<ApiException>()),
        );
      },
    );

    test('cada papel tem frases para começar a conversa', () {
      for (final p in PapelNaConversa.values) {
        expect(p.sugestoes, isNotEmpty, reason: p.name);
        expect(p.rotulo, isNotEmpty);
      }
    });
  });
}
