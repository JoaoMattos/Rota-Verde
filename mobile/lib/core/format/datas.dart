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
