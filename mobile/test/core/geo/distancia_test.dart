import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/geo/distancia.dart';

void main() {
  test('Campinas a Sumaré passa de 15 km e não chega a 30', () {
    expect(
      kmEntre(-22.9056, -47.0608, -22.8219, -47.2669),
      inInclusiveRange(15, 30),
    );
  });

  test('é a mesma nos dois sentidos', () {
    final ida = kmEntre(-22.9056, -47.0608, -23.5505, -46.6333);
    final volta = kmEntre(-23.5505, -46.6333, -22.9056, -47.0608);
    expect(ida, closeTo(volta, 0.0001));
    // Campinas a São Paulo, em linha reta: perto de 85 km.
    expect(ida, inInclusiveRange(80, 95));
  });

  test('o mesmo ponto fica a zero', () {
    expect(kmEntre(-22.9, -47.0, -22.9, -47.0), closeTo(0, 0.0001));
  });
}
