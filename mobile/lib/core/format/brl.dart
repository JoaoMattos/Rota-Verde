/// Formatação de dinheiro e peso no padrão brasileiro.
///
/// Só **mostra**: o aplicativo não calcula preço, comissão nem total (o
/// servidor é a fonte), e por isso estas funções recebem centavos inteiros,
/// como o `MoneyCodec` entrega.
library;

const String _menos = '−';

/// `222000` vira `R$ 2.220,00`. Valor negativo usa o sinal de menos
/// tipográfico: `−R$ 140,00`.
String brl(int centavos, {bool comCentavos = true}) {
  final negativo = centavos < 0;
  final absoluto = centavos.abs();
  final reais = absoluto ~/ 100;
  final resto = absoluto % 100;
  final inteiro = _agrupar(reais);
  final texto = comCentavos
      ? 'R\$ $inteiro,${resto.toString().padLeft(2, '0')}'
      : 'R\$ $inteiro';
  return negativo ? '$_menos$texto' : texto;
}

/// `1200` vira `1.200 kg`; `2.5` vira `2,5 kg`.
String kg(double valor) {
  final inteiro = valor == valor.roundToDouble();
  final texto = inteiro
      ? _agrupar(valor.round())
      : valor
            .toStringAsFixed(3)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst('.', ',');
  return '$texto kg';
}

/// `1234567` vira `1.234.567`; negativo leva o sinal de menos tipográfico.
String inteiroBr(int n) => n < 0 ? '$_menos${_agrupar(-n)}' : _agrupar(n);

String _agrupar(int n) {
  final digitos = n.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digitos[i]);
  }
  return buffer.toString();
}
