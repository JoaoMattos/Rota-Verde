import 'package:flutter/services.dart';

import '../format/brl.dart';

/// Máscara de valor em reais: o que a pessoa digita vai preenchendo da direita
/// para a esquerda, como em qualquer app de banco (`2` → `0,02`, `2220` →
/// `22,20`). O valor vive em **centavos inteiros**, sem ponto flutuante.
class FormatadorDeReais extends TextInputFormatter {
  const FormatadorDeReais({this.maxCentavos = 99999999999});

  /// Teto de segurança (R$ 999.999.999,99), para o número não estourar.
  final int maxCentavos;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue novo,
  ) {
    final digitos = novo.text.replaceAll(RegExp(r'\D'), '');
    if (digitos.isEmpty) return const TextEditingValue();
    var centavos = int.tryParse(digitos) ?? 0;
    if (centavos > maxCentavos) centavos = maxCentavos;
    final texto = reaisSemSimbolo(centavos);
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

/// `222000` → `2.220,00` (sem o "R$").
String reaisSemSimbolo(int centavos) => brl(centavos).replaceFirst('R\$ ', '');

/// O texto do campo (`2.220,00`) em centavos, ou `null` se estiver vazio.
int? centavosDoTexto(String texto) {
  final digitos = texto.replaceAll(RegExp(r'\D'), '');
  if (digitos.isEmpty) return null;
  return int.tryParse(digitos);
}
