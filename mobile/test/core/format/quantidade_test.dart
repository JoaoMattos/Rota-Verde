import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/format/quantidade.dart';

/// Os casos de `pesoDaQuantidade` são os de
/// `api/src/frete/peso-da-quantidade.spec.ts`: a regra tem de ser a mesma no
/// servidor (frete) e no aplicativo (valor por quilo).
void main() {
  group('pesoDaQuantidade: o que vira peso', () {
    const casos = <String, double>{
      '1kg': 1,
      'Aprox. 150kg': 150,
      '150 KG': 150,
      '150 kgs': 150,
      '50 quilos': 50,
      '2 Quilogramas': 2,
      '30 kilos': 30,
      'aprox.1kg': 1,
      '1kg.': 1,
      // número à brasileira
      '1.500 kg': 1500,
      '1.500,5 kg': 1500.5,
      '2,5 kg': 2.5,
      '1.5kg': 1.5,
      // unidades
      '1 tonelada': 1000,
      '2 toneladas': 2000,
      '1,5 t': 1500,
      '3 ton': 3000,
      '500 g': 0.5,
      '250 gramas': 0.25,
      '100 gr': 0.1,
      // soma de cargas
      'papel 10 kg e vidro 20 kg': 30,
      '1 t de papelão, 500 kg de plástico': 1500,
      // faixa fica com o maior
      '50 a 100 kg': 100,
      '50kg a 100kg': 100,
      '50kg-100kg': 100,
      'entre 50kg e 100kg': 100,
      '80 kg até 120 kg': 120,
      '60kg ou 50kg': 60,
      // limite conhecido: não multiplica sacos
      '5 sacos de 10 kg': 10,
      // como o cadastro costuma ser escrito
      'Aprox. 1.200 kg, 6 big bags': 1200,
    };
    casos.forEach((texto, esperado) {
      test('"$texto" é $esperado kg', () {
        expect(pesoDaQuantidade(texto), esperado);
      });
    });
  });

  group('pesoDaQuantidade: o que não vira peso', () {
    for (final texto in [
      '2 sacolas',
      '50',
      '5 tambores',
      '10 galões',
      '3 toneladinhas',
      'uma caçamba',
      '0 kg',
      '0,0001 g',
      '',
      '   ',
    ]) {
      test('"$texto" fica sem peso', () {
        expect(pesoDaQuantidade(texto), isNull);
      });
    }

    test('o que não é texto fica sem peso', () {
      for (final valor in [
        null,
        50,
        <String, Object>{},
        ['1kg'],
      ]) {
        expect(pesoDaQuantidade(valor), isNull);
      }
    });
  });

  group('pesoParaPrecoPorKg: só quando a conta é segura', () {
    test('peso simples serve', () {
      expect(pesoParaPrecoPorKg('Aprox. 1.200 kg'), 1200);
      expect(pesoParaPrecoPorKg('Aprox. 1.200 kg, 6 big bags'), 1200);
      expect(pesoParaPrecoPorKg('papel 10 kg e vidro 20 kg'), 30);
    });

    test('faixa não serve: o peso é incerto', () {
      expect(pesoParaPrecoPorKg('50 a 100 kg'), isNull);
      expect(pesoParaPrecoPorKg('entre 50kg e 100kg'), isNull);
    });

    test('volumes de peso conhecido não servem: 5 sacos de 10 kg', () {
      expect(pesoParaPrecoPorKg('5 sacos de 10 kg'), isNull);
      expect(pesoParaPrecoPorKg('3 bags com 500 kg'), isNull);
    });

    test('sem peso, sem estimativa', () {
      expect(pesoParaPrecoPorKg('2 sacolas'), isNull);
      expect(pesoParaPrecoPorKg(null), isNull);
    });
  });

  group('valor por quilo estimado', () {
    test('os exemplos do desenho', () {
      expect(centavosPorKg(222000, 'Aprox. 1.200 kg'), 185);
      expect(centavosPorKg(96000, 'Aprox. 800 kg'), 120);
      expect(centavosPorKg(115200, 'Aprox. 1.800 kg'), 64);
      expect(centavosPorKg(38000, 'Aprox. 450 kg'), 84);
    });

    test('texto pronto para a tela', () {
      expect(textoPorKg(222000, 'Aprox. 1.200 kg'), '≈ R\$ 1,85/kg');
      expect(textoPorKg(96000, 'Aprox. 800 kg'), '≈ R\$ 1,20/kg');
    });

    test('some quando não dá para estimar', () {
      expect(textoPorKg(222000, '2 sacolas'), isNull);
      expect(textoPorKg(222000, '5 sacos de 10 kg'), isNull);
      expect(textoPorKg(0, 'Aprox. 1.200 kg'), isNull);
      expect(textoPorKg(-100, 'Aprox. 1.200 kg'), isNull);
    });

    test('valor que arredonda para zero centavos não é mostrado', () {
      expect(textoPorKg(100, '100 t'), isNull);
    });
  });

  group('pesoDigitado: o campo "peso real recebido (kg)"', () {
    test('lê milhar, vírgula decimal e número simples', () {
      expect(pesoDigitado('1.184'), 1184);
      expect(pesoDigitado('1184'), 1184);
      expect(pesoDigitado('1.184,5'), 1184.5);
      expect(pesoDigitado('2,5'), 2.5);
      expect(pesoDigitado('  80  '), 80);
    });

    test('vazio, texto, zero e negativo não são peso', () {
      expect(pesoDigitado(''), isNull);
      expect(pesoDigitado('uns mil'), isNull);
      expect(pesoDigitado('1.184 kg'), isNull);
      expect(pesoDigitado('0'), isNull);
      expect(pesoDigitado('-5'), isNull);
      expect(pesoDigitado('1,2,3'), isNull);
    });
  });
}
