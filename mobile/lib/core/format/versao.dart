/// As partes numéricas de uma versão ("1.2.3", "1.2.3+45", "1.2.3-beta"): só os
/// números antes do `+` e do `-`. `null` se não for uma versão (letra no meio,
/// vazia, parte vazia).
List<int>? partesDaVersao(String versao) {
  final base = versao.trim().split(RegExp(r'[+\-]')).first;
  if (base.isEmpty) return null;
  final partes = <int>[];
  for (final p in base.split('.')) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    partes.add(n);
  }
  return partes;
}

/// Compara duas versões número a número: negativo se [a] é mais velha que [b],
/// zero se iguais, positivo se mais nova. "1.10.0" é maior que "1.9.0" (não se
/// compara como texto), e a parte que falta vale zero ("1.2" == "1.2.0"). Devolve
/// `null` quando uma delas não é uma versão: quem chama não decide nada por
/// palpite.
int? compararVersoes(String a, String b) {
  final pa = partesDaVersao(a);
  final pb = partesDaVersao(b);
  if (pa == null || pb == null) return null;
  final n = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < n; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x < y ? -1 : 1;
  }
  return 0;
}
