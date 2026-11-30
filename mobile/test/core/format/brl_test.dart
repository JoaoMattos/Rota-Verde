import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/format/brl.dart';

void main() {
  group('brl', () {
    test('formata com milhar e centavos', () {
      expect(brl(222000), 'R\$ 2.220,00');
      expect(brl(96000), 'R\$ 960,00');
      expect(brl(242220), 'R\$ 2.422,20');
      expect(brl(5), 'R\$ 0,05');
      expect(brl(0), 'R\$ 0,00');
      expect(brl(100000000), 'R\$ 1.000.000,00');
    });

    test('negativo usa o sinal de menos', () {
      expect(brl(-14000), '−R\$ 140,00');
    });

    test('sem centavos', () {
      expect(brl(222000, comCentavos: false), 'R\$ 2.220');
    });
  });

  group('kg', () {
    test('inteiro com milhar', () {
      expect(kg(1200), '1.200 kg');
      expect(kg(450), '450 kg');
    });

    test('decimal com vírgula', () {
      expect(kg(2.5), '2,5 kg');
      expect(kg(0.25), '0,25 kg');
    });
  });
}
