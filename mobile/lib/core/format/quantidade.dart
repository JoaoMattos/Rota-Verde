import 'brl.dart';

/// Lê o peso, em kg, escrito no texto livre de "Quantidade aproximada".
///
/// É a **mesma regra** de `api/src/frete/peso-da-quantidade.ts`, que o
/// servidor usa na sugestão de frete (bug nº 16, 25/10/2026), e é testada com
/// os mesmos exemplos de `peso-da-quantidade.spec.ts`. Se uma das duas mudar,
/// a outra muda junto, ou o frete e o valor por quilo passam a discordar.
///
/// Só vale número seguido de unidade de peso: g, kg, t e as palavras por
/// extenso. Número solto ("50") ou outra unidade ("2 sacolas") não vira peso.
/// Mais de um peso no texto soma; faixa ("50 a 100 kg") fica com o maior
/// número. Devolve `null` quando não acha peso, ou quando dá zero.
double? pesoDaQuantidade(Object? texto) {
  final lidos = _ler(texto);
  if (lidos == null) return null;
  return _somar(lidos.normalizado, lidos.pesos).total;
}

/// O peso que serve para **dividir o preço**, ou `null` quando é arriscado.
///
/// Para o frete, errar para o lado do maior peso é seguro. Para o valor por
/// quilo não é: "5 sacos de 10 kg" lê 10 kg, e R$ 2.220 por 10 kg daria
/// R$ 222/kg. Por isso aqui só entra quando não há faixa ("50 a 100 kg": o
/// peso é incerto) nem contagem de volumes antes do peso ("5 sacos de 10 kg").
double? pesoParaPrecoPorKg(Object? texto) {
  final lidos = _ler(texto);
  if (lidos == null) return null;
  for (final peso in lidos.pesos) {
    final antes = lidos.normalizado.substring(0, peso.inicio);
    if (RegExp(r'\d\s*[a-z]+\s+(de|com|c/)\s*$').hasMatch(antes)) return null;
    // "50 a 100 kg": o primeiro número fica sem unidade, então a faixa não
    // aparece como dois pesos seguidos.
    if (RegExp('\\d\\s*(a|ate|ou|-|–|~)\\s*\$').hasMatch(antes)) return null;
    if (RegExp(r'entre\s+\d[\d.,]*\s*e\s*$').hasMatch(antes)) return null;
  }
  final soma = _somar(lidos.normalizado, lidos.pesos);
  if (soma.houveFaixa) return null;
  return soma.total;
}

/// O valor por quilo estimado, em centavos, ou `null` quando não dá para
/// estimar. É só uma conta de leitura: o preço de verdade é o do lote.
int? centavosPorKg(int precoDoLoteCentavos, Object? quantidade) {
  if (precoDoLoteCentavos <= 0) return null;
  final peso = pesoParaPrecoPorKg(quantidade);
  if (peso == null) return null;
  final centavos = (precoDoLoteCentavos / peso).round();
  return centavos > 0 ? centavos : null;
}

/// `≈ R$ 1,85/kg`, ou `null` quando não há estimativa.
String? textoPorKg(int precoDoLoteCentavos, Object? quantidade) {
  final centavos = centavosPorKg(precoDoLoteCentavos, quantidade);
  return centavos == null ? null : '≈ ${brl(centavos)}/kg';
}

/// O mesmo texto, para quando o peso já é conhecido (soma dos pesos
/// numéricos dos materiais do lote).
String? textoPorKgComPeso(int precoDoLoteCentavos, double pesoKg) {
  if (precoDoLoteCentavos <= 0 || pesoKg <= 0) return null;
  final centavos = (precoDoLoteCentavos / pesoKg).round();
  return centavos > 0 ? '≈ ${brl(centavos)}/kg' : null;
}

class _Peso {
  const _Peso(this.kg, this.inicio, this.fim);
  final double kg;
  final int inicio;
  final int fim;
}

class _Lidos {
  const _Lidos(this.normalizado, this.pesos);
  final String normalizado;
  final List<_Peso> pesos;
}

// A unidade não pode estar colada a outra letra: "5 tambores" não é 5 t,
// "10 galoes" não é 10 g.
final RegExp _padrao = RegExp(
  r'(\d+(?:[.,]\d+)*)\s*(quilogramas?|kilogramas?|quilos?|kilos?|kgs?|toneladas?|tons?|t|gramas?|gr|g)(?![a-z0-9])',
);

_Lidos? _ler(Object? texto) {
  if (texto is! String || texto.trim().isEmpty) return null;
  final normalizado = _semAcento(texto.toLowerCase());
  final pesos = <_Peso>[];
  for (final achado in _padrao.allMatches(normalizado)) {
    final numero = _numeroEmPortugues(achado.group(1)!);
    if (!numero.isFinite) continue;
    pesos.add(
      _Peso(numero * _fator(achado.group(2)!), achado.start, achado.end),
    );
  }
  if (pesos.isEmpty) return null;
  return _Lidos(normalizado, pesos);
}

({double? total, bool houveFaixa}) _somar(String texto, List<_Peso> pesos) {
  var total = 0.0;
  var houveFaixa = false;
  _Peso? anterior;
  for (final peso in pesos) {
    if (anterior != null && _ehFaixa(texto, anterior, peso)) {
      houveFaixa = true;
      // A faixa já entrou na soma pelo primeiro número; fica o maior dos dois.
      total += (peso.kg - anterior.kg) > 0 ? (peso.kg - anterior.kg) : 0;
      anterior = _Peso(
        peso.kg > anterior.kg ? peso.kg : anterior.kg,
        peso.inicio,
        peso.fim,
      );
      continue;
    }
    total += peso.kg;
    anterior = peso;
  }
  // Três casas: grama vira quilo sem deixar 0,30000000000000004 na conta.
  final arredondado = (total * 1000).round() / 1000;
  return (total: arredondado > 0 ? arredondado : null, houveFaixa: houveFaixa);
}

/// O peso, em kg, que a pessoa digitou num campo ("1.184", "1184,5", "2,5"),
/// ou `null` se está vazio, não é número ou não passa de zero. Sem unidade: o
/// campo já diz que é em kg.
double? pesoDigitado(String texto) {
  final t = texto.trim();
  if (!RegExp(r'^\d[\d.,]*$').hasMatch(t)) return null;
  try {
    final v = _numeroEmPortugues(t);
    return v > 0 && v.isFinite ? v : null;
  } on FormatException {
    return null;
  }
}

/// "1.500" e "1.500,5" têm ponto de milhar; "1,5" tem vírgula decimal; "1.5",
/// sem grupo de três depois do ponto, é decimal escrito à moda inglesa.
double _numeroEmPortugues(String texto) {
  if (texto.contains(',')) {
    return double.parse(texto.replaceAll('.', '').replaceFirst(',', '.'));
  }
  if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(texto)) {
    return double.parse(texto.replaceAll('.', ''));
  }
  return double.parse(texto);
}

double _fator(String unidade) {
  if (RegExp(r'^(t|tons?|toneladas?)$').hasMatch(unidade)) return 1000;
  if (RegExp(r'^(g|gr|gramas?)$').hasMatch(unidade)) return 0.001;
  return 1;
}

/// Dois pesos seguidos formam faixa quando só um "a", "até", "ou" ou traço os
/// separa — ou um "e" depois de "entre". O "e" sozinho é soma.
bool _ehFaixa(String texto, _Peso anterior, _Peso atual) {
  final entre = texto.substring(anterior.fim, atual.inicio);
  if (RegExp('^\\s*(a|ate|ou|-|–|~)\\s*\$').hasMatch(entre)) return true;
  return RegExp(r'^\s*e\s*$').hasMatch(entre) &&
      RegExp(r'entre\s*$').hasMatch(texto.substring(0, anterior.inicio));
}

String _semAcento(String texto) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final buffer = StringBuffer();
  for (final rune in texto.runes) {
    final c = String.fromCharCode(rune);
    final i = de.indexOf(c);
    buffer.write(i >= 0 ? para[i] : c);
  }
  return buffer.toString();
}
