/// Datas e horas em português, sem depender do pacote `intl`.
library;

const _meses = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

const _diasDaSemana = [
  'segunda-feira',
  'terça-feira',
  'quarta-feira',
  'quinta-feira',
  'sexta-feira',
  'sábado',
  'domingo',
];

String nomeDoMes(int mes) => _meses[mes - 1];

/// "outubro de 2026".
String mesEAno(DateTime d) => '${nomeDoMes(d.month)} de ${d.year}';

/// "quinta-feira".
String diaDaSemana(DateTime d) => _diasDaSemana[d.weekday - 1];

/// "qui" (três letras).
String diaDaSemanaCurto(DateTime d) =>
    _diasDaSemana[d.weekday - 1].substring(0, 3);

/// "quinta-feira, 29 de outubro".
String diaExtenso(DateTime d) =>
    '${diaDaSemana(d)}, ${d.day} de ${nomeDoMes(d.month)}';

/// "qui 29/10".
String diaCurto(DateTime d) =>
    '${diaDaSemanaCurto(d)} ${_doisDigitos(d.day)}/${_doisDigitos(d.month)}';

/// "09:00".
String hora(int h, int m) => '${_doisDigitos(h)}:${_doisDigitos(m)}';

String _doisDigitos(int n) => n.toString().padLeft(2, '0');

/// Só a data (ano, mês, dia), sem hora nem fuso: chave de comparação de dias.
DateTime soData(DateTime d) => DateTime(d.year, d.month, d.day);

/// A data e a hora marcadas para uma coleta, como o servidor as guarda: o relógio
/// de parede escrito em UTC. Lê-las em UTC (e não converter para o fuso do
/// aparelho) é o que mantém "09:00" como 09:00 em qualquer lugar.
///
/// "qui 29/10 · 09:00", ou `null` sem data.
String? diaEHoraMarcados(DateTime? quando) {
  final q = quando?.toUtc();
  if (q == null) return null;
  final dia = DateTime(q.year, q.month, q.day);
  return '${diaCurto(dia)} · ${hora(q.hour, q.minute)}';
}

/// "Hoje", "Amanhã" ou "qui 29/10" para o dia marcado ([quando], em UTC como
/// o servidor guarda) visto de [agora] (horário do aparelho).
String rotuloDoDiaMarcado(DateTime quando, DateTime agora) {
  final q = quando.toUtc();
  final dia = DateTime(q.year, q.month, q.day);
  final dias = dia.difference(soData(agora)).inDays;
  return switch (dias) {
    0 => 'Hoje',
    1 => 'Amanhã',
    _ => diaCurto(dia),
  };
}
