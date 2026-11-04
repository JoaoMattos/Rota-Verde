import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/api_exceptions.dart';
import 'package:rota_verde/core/api/money_codec.dart';
import 'package:rota_verde/core/format/coleta.dart';
import 'package:rota_verde/features/transporte/data/frete.dart';

import '../../support/transporte_de_mentira.dart';

/// Lê uma proposta como o app a recebe: depois do `MoneyCodec`, em centavos.
FreteDaTransportadora ler(Map<String, dynamic> json) =>
    FreteDaTransportadora.fromJson(
      (MoneyCodec.decode(json)! as Map).cast<String, dynamic>(),
    );

void main() {
  group('FreteDaTransportadora.fromJson', () {
    test('um card de preço fixo de GET /transporte/disponiveis', () {
      final f = ler(propostaDeFrete(5, coletaId: 12));
      expect(f.id, 5);
      expect(f.coletaId, 12);
      expect(f.modelo, ModeloDoFrete.fixo);
      expect(f.leilao, isFalse);
      expect(f.status, StatusDoFrete.pendente);
      expect(f.freteCentavos, 18000);
      expect(f.titulo, 'Aparas de PEAD');
      expect(f.categoriaPrincipal.label, 'Plástico');
      expect(f.quantidadeTexto, 'Aprox. 1.200 kg');
      expect(f.regiao, 'Cambuí');
      expect(f.coletaMarcada, 'qui 29/10 · 09:00');
      expect(f.vendedor, 'Plasmar Embalagens');
      expect(f.lugarDoVendedor, 'Campinas, SP');
      expect(f.valorCentavos, 18000);
    });

    test('o recorte de minhas-propostas não traz vendedor nem quantidade', () {
      final f = ler(
        propostaDeFrete(
          5,
          minha: true,
          status: 'aceita',
          transportadoraId: 30,
          coletaStatus: 'em_transito',
        ),
      );
      expect(f.status, StatusDoFrete.aceita);
      expect(f.coletaStatus, 'em_transito');
      expect(f.vendedor, isNull);
      expect(f.quantidadeTexto, isNull);
      expect(f.distanciaKm, isNull);
    });

    test('o valor em reais do servidor vira centavos', () {
      final f = ler(
        propostaDeFrete(
          1,
          modelo: 'negociavel',
          valorFrete: null,
          proposto: '120.50',
        ),
      );
      expect(f.leilao, isTrue);
      expect(f.freteCentavos, isNull);
      expect(f.propostoCentavos, 12050);
      expect(f.valorCentavos, 12050);
    });

    test('a proposta feita vale mais que o frete do card', () {
      final f = ler(propostaDeFrete(1, proposto: '95.00'));
      expect(f.valorCentavos, 9500);
    });

    test('sem texto de quantidade, soma os quilos declarados', () {
      final json = propostaDeFrete(1, quantidade: null);
      final materiais = (json['coleta'] as Map)['materiais'] as List;
      (materiais[0] as Map)['quantidadeEstimadaKg'] = '300.000';
      materiais.add({
        'categoria': 'papel',
        'descricao': 'Papel misto',
        'quantidadeEstimadaKg': 450,
      });
      final f = ler(json);
      expect(f.quantidadeTexto, '750 kg');
      expect(f.outrosMateriais, '+ 1 material');
    });

    test('sem quantidade nem quilos, não há texto', () {
      expect(ler(propostaDeFrete(1, quantidade: null)).quantidadeTexto, isNull);
    });

    test('três materiais', () {
      final json = propostaDeFrete(1);
      ((json['coleta'] as Map)['materiais'] as List)
        ..add({'categoria': 'papel', 'descricao': 'Papel'})
        ..add({'categoria': 'vidro', 'descricao': 'Vidro'});
      expect(ler(json).outrosMateriais, '+ 2 materiais');
    });

    test('a distância é em linha reta entre a retirada e a entrega', () {
      final f = ler(
        propostaDeFrete(1, latDestino: -22.8219, lngDestino: -47.2669),
      );
      expect(f.distanciaKm, inInclusiveRange(15, 30));
      expect(ler(propostaDeFrete(1)).distanciaKm, isNull);
    });

    test('estado e modelo desconhecidos não derrubam a leitura', () {
      final f = ler(propostaDeFrete(1, status: 'qualquer', modelo: 'outro'));
      expect(f.status, StatusDoFrete.pendente);
      expect(f.modelo, ModeloDoFrete.fixo);
    });

    test('card sem material descrito tem nome', () {
      final json = propostaDeFrete(1);
      ((json['coleta'] as Map)['materiais'] as List).clear();
      final f = ler(json);
      expect(f.titulo, 'Material não descrito');
      expect(f.categoriaPrincipal.label, 'Outro');
    });
  });

  group('quem propôs', () {
    test('a proposta pendente de outra transportadora é dela', () {
      final f = ler(
        propostaDeFrete(
          1,
          modelo: 'negociavel',
          valorFrete: null,
          proposto: '120.00',
          transportadoraId: 31,
        ),
      );
      expect(f.jaProposto(30), isFalse);
      expect(f.outraProposta(30), isTrue);
      expect(f.jaProposto(31), isTrue);
      expect(f.outraProposta(31), isFalse);
    });

    test('card de preço fixo nunca tem proposta', () {
      final f = ler(propostaDeFrete(1, transportadoraId: 30));
      expect(f.jaProposto(30), isFalse);
      expect(f.outraProposta(31), isFalse);
    });
  });

  group('fretesDaResposta', () {
    test('lê { data: [...] } e a lista solta', () {
      final linha = MoneyCodec.decode(propostaDeFrete(1))! as Map;
      expect(
        fretesDaResposta({
          'data': [linha],
        }),
        hasLength(1),
      );
      expect(fretesDaResposta([linha, linha]), hasLength(2));
    });

    test('uma linha ilegível não derruba as outras', () {
      final boa = MoneyCodec.decode(propostaDeFrete(1))! as Map;
      final lidos = fretesDaResposta({
        'data': [
          'texto solto',
          {'semId': true},
          boa,
        ],
      });
      expect(lidos, hasLength(1));
      expect(lidos.single.id, 1);
    });

    test('resposta que não é lista é erro', () {
      expect(() => fretesDaResposta({'x': 1}), throwsA(isA<ApiException>()));
      expect(() => fretesDaResposta(null), throwsA(isA<ApiException>()));
    });
  });

  group('FiltroDePropostas', () {
    final aguardando = ler(propostaDeFrete(1));
    final aceita = ler(propostaDeFrete(2, status: 'aceita'));
    final recusada = ler(propostaDeFrete(3, status: 'recusada'));
    final expirada = ler(propostaDeFrete(4, status: 'expirada'));

    test('cada filtro separa os estados', () {
      final todas = [aguardando, aceita, recusada, expirada];
      List<int> ids(FiltroDePropostas f) =>
          todas.where(f.aceita).map((e) => e.id).toList();
      expect(ids(FiltroDePropostas.todas), [1, 2, 3, 4]);
      expect(ids(FiltroDePropostas.aguardando), [1]);
      expect(ids(FiltroDePropostas.aceitas), [2]);
      expect(ids(FiltroDePropostas.encerradas), [3, 4]);
    });
  });

  test('rótulos da coleta, como na web', () {
    expect(rotuloDaColeta('agendada'), 'Agendada');
    expect(rotuloDaColeta('em_transito'), 'Em trânsito');
    expect(rotuloDaColeta('finalizada'), 'Finalizada');
    expect(rotuloDaColeta('estranho'), 'estranho');
    expect(rotuloDaColeta(null), 'Sem estado');
  });
}
