import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/money_codec.dart';
import 'package:rota_verde/features/compra/data/negociacao.dart';
import 'package:rota_verde/features/compra/data/proposta.dart';
import 'package:rota_verde/features/vender/data/proposta_recebida.dart';

import '../../support/vendas_de_mentira.dart' show historicoJson, rodadaJson;

/// O JSON como o app o lê: depois do `MoneyCodec` (reais viram centavos).
Map<String, dynamic> lido(Map<String, dynamic> json) =>
    MoneyCodec.decode(json)! as Map<String, dynamic>;

void main() {
  final agora = DateTime.utc(2026, 11, 30, 12);

  group('a rodada', () {
    test('lê valor em centavos, papel, quem propôs e as datas', () {
      final r = RodadaDaNegociacao.fromJson(
        lido(
          rodadaJson(
            21,
            rodada: 2,
            valor: '900.50',
            papel: 'vendedor',
            nome: '  Plasmar Embalagens ',
            justificativa: '  ',
          ),
        ),
      );
      expect(r.id, 21);
      expect(r.rodada, 2);
      expect(r.valorCentavos, 90050);
      expect(r.status, StatusProposta.pendente);
      expect(r.papel, PapelNaNegociacao.vendedor);
      expect(r.proponenteId, 2);
      expect(r.proponenteNome, 'Plasmar Embalagens');
      expect(r.justificativa, isNull);
      expect(r.criadoEm, isNotNull);
    });

    test('o papel do JSON vale mais que o padrão de quem lê', () {
      final r = RodadaDaNegociacao.fromJson(
        lido(rodadaJson(5, papel: 'comprador')),
        papel: PapelNaNegociacao.vendedor,
      );
      expect(r.papel, PapelNaNegociacao.comprador);
      expect(
        RodadaDaNegociacao.fromJson(
          lido(rodadaJson(5)),
          papel: PapelNaNegociacao.vendedor,
        ).papel,
        PapelNaNegociacao.vendedor,
      );
    });

    test('pendente passada do prazo conta como expirada', () {
      final r = RodadaDaNegociacao.fromJson(
        lido(rodadaJson(5, expiraEm: '2026-11-29T00:00:00.000Z')),
      );
      expect(r.vencida(agora), isTrue);
      expect(r.aberta(agora), isFalse);
      expect(r.estadoEm(agora), StatusProposta.expirada);
      expect(situacaoDaRodada(r, agora), 'Expirada');
    });

    test('a situação por extenso', () {
      String sit(String status) => situacaoDaRodada(
        RodadaDaNegociacao.fromJson(lido(rodadaJson(1, status: status))),
        agora,
      );
      expect(sit('pendente'), 'Aguardando resposta');
      expect(sit('aceita'), 'Aceita');
      expect(sit('recusada'), 'Recusada');
      expect(sit('expirada'), 'Expirada');
      expect(sit('contra_proposta'), 'Respondida com outra proposta');
    });

    test('ler tolera nulo e malformado', () {
      expect(RodadaDaNegociacao.ler(null), isNull);
      expect(RodadaDaNegociacao.ler('x'), isNull);
      expect(RodadaDaNegociacao.ler({'id': 'não é número'}), isNull);
      expect(RodadaDaNegociacao.ler({'id': 3})!.rodada, 1);
    });
  });

  group('o histórico', () {
    test('ordena as rodadas e lê o que quem pediu pode fazer', () {
      final h = HistoricoDaNegociacao.fromJson(
        lido(
          historicoJson(
            [
              rodadaJson(30, rodada: 3, papel: 'comprador'),
              rodadaJson(10, rodada: 1, papel: 'comprador'),
              rodadaJson(21, rodada: 2, papel: 'vendedor'),
            ],
            pendente: rodadaJson(30, rodada: 3, papel: 'comprador'),
            podeResponder: true,
            podeContrapropor: true,
          ),
        ),
      );
      expect([for (final r in h.rodadas) r.rodada], [1, 2, 3]);
      expect(h.pendente!.id, 30);
      expect(h.maxRodadas, 5);
      expect(h.podeResponder, isTrue);
      expect(h.podeContrapropor, isTrue);
      expect(h.compradorId, 9);
      expect(h.vendedorId, 2);
    });

    test('rodada ilegível na lista fica de fora; o resto segue', () {
      final h = HistoricoDaNegociacao.fromJson({
        'negociacaoId': 10,
        'coletaId': 1,
        'rodadas': [
          {'id': 'x'},
          'texto',
          lido(rodadaJson(10, rodada: 1)),
        ],
      });
      expect(h.rodadas, hasLength(1));
      expect(h.maxRodadas, Proposta.maximoDeRodadas);
      expect(h.rodadaAtual, 1);
      expect(h.pendente, isNull);
      expect(h.podeResponder, isFalse);
      expect(h.podeContrapropor, isFalse);
    });

    test('o limite da lista vale quando vem', () {
      expect(maxRodadasDa({'data': [], 'maxRodadas': 7}), 7);
      expect(maxRodadasDa({'data': []}), 5);
      expect(maxRodadasDa({'maxRodadas': 0}), 5);
      expect(maxRodadasDa([]), 5);
    });
  });

  group('a proposta do comprador', () {
    Map<String, dynamic> json({
      int rodada = 1,
      String status = 'contra_proposta',
      Object? contraproposta,
    }) => lido({
      'id': 5,
      'coletaId': 3,
      'valorProposto': '820.00',
      'status': status,
      'rodada': rodada,
      'contraproposta': contraproposta,
      'coleta': {'id': 3, 'status': 'negociando', 'modeloPreco': 'negociavel'},
    });

    test('a contraproposta aninhada é do vendedor', () {
      final p = Proposta.fromJson(json(contraproposta: rodadaJson(21)));
      expect(p.contraproposta!.valorCentavos, 90000);
      expect(p.contraproposta!.papel, PapelNaNegociacao.vendedor);
      expect(p.contrapropostaAberta(agora), isTrue);
      expect(p.podeResponderComNovaProposta(agora), isTrue);
      expect(p.temHistorico, isTrue);
    });

    test('na quinta rodada só cabe aceitar ou recusar', () {
      final p = Proposta.fromJson(
        json(rodada: 4, contraproposta: rodadaJson(21, rodada: 5)),
      );
      expect(p.contrapropostaAberta(agora), isTrue);
      expect(p.podeResponderComNovaProposta(agora), isFalse);
    });

    test('o limite que a lista trouxe vale no lugar do padrão', () {
      final p = Proposta.fromJson(
        json(contraproposta: rodadaJson(21, rodada: 3)),
        maxRodadas: 3,
      );
      expect(p.maxRodadas, 3);
      expect(p.podeResponderComNovaProposta(agora), isFalse);
    });

    test('contraproposta vencida, respondida, nula ou malformada', () {
      expect(
        Proposta.fromJson(
          json(
            contraproposta: rodadaJson(
              21,
              expiraEm: '2026-11-29T00:00:00.000Z',
            ),
          ),
        ).contrapropostaAberta(agora),
        isFalse,
      );
      expect(
        Proposta.fromJson(
          json(contraproposta: rodadaJson(21, status: 'aceita')),
        ).contrapropostaAberta(agora),
        isFalse,
      );
      final semContra = Proposta.fromJson(json(status: 'pendente'));
      expect(semContra.contraproposta, isNull);
      expect(semContra.temHistorico, isFalse);
      expect(
        Proposta.fromJson(json(contraproposta: 'quebrada')).contraproposta,
        isNull,
      );
    });
  });

  group('a proposta recebida pelo vendedor', () {
    test('contrapropor só antes da quinta rodada e dentro do prazo', () {
      PropostaRecebida ler(Map<String, dynamic> j, {int max = 5}) =>
          PropostaRecebida.fromJson(lido(j), maxRodadas: max);
      expect(
        ler(propostaRecebidaJson(rodada: 4)).podeContrapropor(agora),
        isTrue,
      );
      expect(
        ler(propostaRecebidaJson(rodada: 5)).podeContrapropor(agora),
        isFalse,
      );
      expect(
        ler(propostaRecebidaJson(rodada: 3), max: 3).podeContrapropor(agora),
        isFalse,
      );
      expect(
        ler(
          propostaRecebidaJson(expiraEm: '2026-11-29T00:00:00.000Z'),
        ).podeContrapropor(agora),
        isFalse,
      );
    });

    test('com a contraproposta aberta, espera o comprador', () {
      final p = PropostaRecebida.fromJson(
        lido(
          propostaRecebidaJson(
            status: 'contra_proposta',
            contraproposta: rodadaJson(21),
          ),
        ),
      );
      expect(p.podeResponder(agora), isFalse);
      expect(p.aguardandoComprador(agora), isTrue);
      expect(p.contraproposta!.valorCentavos, 90000);
      expect(p.temHistorico, isTrue);
    });
  });
}

/// Uma proposta recebida mínima (em reais, como o servidor a manda).
Map<String, dynamic> propostaRecebidaJson({
  int rodada = 1,
  String status = 'pendente',
  String expiraEm = '2099-01-01T00:00:00.000Z',
  Map<String, dynamic>? contraproposta,
}) => {
  'id': 10,
  'coletaId': 1,
  'valorProposto': '820.00',
  'status': status,
  'rodada': rodada,
  'expiraEm': expiraEm,
  'contraproposta': contraproposta,
  'coleta': {'id': 1},
  'proponente': {'id': 9, 'nomeCompleto': 'Coop. Recicla Norte'},
};
