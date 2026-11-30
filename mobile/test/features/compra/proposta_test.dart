import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/compra/data/proposta.dart';

Map<String, dynamic> proposta({
  String status = 'recusada',
  int rodada = 1,
  String coletaStatus = 'disponivel',
  String modelo = 'fixo_negociavel',
}) => {
  'id': 5,
  'coletaId': 3,
  'valorProposto': 96000,
  'status': status,
  'rodada': rodada,
  'coleta': {
    'id': 3,
    'status': coletaStatus,
    'modeloPreco': modelo,
    'precoSugerido': 105000,
    'materiais': [
      {'categoria': 'plastico', 'descricao': 'Aparas de PEBD'},
    ],
    'gerador': {'nomeCompleto': 'EcoPack Indústria'},
  },
};

void main() {
  group('nova rodada depois de uma recusa', () {
    test('recusada num anúncio aberto que aceita proposta: pode', () {
      expect(Proposta.fromJson(proposta()).podeNovaRodada, isTrue);
    });

    test('só se aplica a proposta recusada', () {
      for (final s in ['pendente', 'aceita', 'expirada', 'contra_proposta']) {
        expect(Proposta.fromJson(proposta(status: s)).podeNovaRodada, isFalse);
      }
    });

    test('anúncio já fechado ou vendido não aceita mais proposta', () {
      for (final s in ['agendada', 'em_transito', 'finalizada', 'cancelada']) {
        expect(
          Proposta.fromJson(proposta(coletaStatus: s)).podeNovaRodada,
          isFalse,
        );
      }
      expect(
        Proposta.fromJson(proposta(coletaStatus: 'negociando')).podeNovaRodada,
        isTrue,
      );
    });

    test('preço fixo puro não aceita proposta', () {
      expect(
        Proposta.fromJson(proposta(modelo: 'fixo')).podeNovaRodada,
        isFalse,
      );
      expect(
        Proposta.fromJson(proposta(modelo: 'negociavel')).podeNovaRodada,
        isTrue,
      );
    });

    test('esgotadas as rodadas, não oferece mais', () {
      expect(
        Proposta.fromJson(
          proposta(rodada: Proposta.maximoDeRodadas - 1),
        ).podeNovaRodada,
        isTrue,
      );
      expect(
        Proposta.fromJson(
          proposta(rodada: Proposta.maximoDeRodadas),
        ).podeNovaRodada,
        isFalse,
      );
    });
  });
}
