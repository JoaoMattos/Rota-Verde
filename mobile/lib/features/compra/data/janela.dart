import 'dart:convert';

import '../../../core/format/datas.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';

/// Uma janela de data e hora que o vendedor deixou livre para a coleta
/// (`Disponibilidade` do servidor).
///
/// **Dia e hora vêm em UTC, e são lidos em UTC.** O servidor grava o que o
/// vendedor digitou ("09:00") como se fosse UTC e devolve
/// `1970-01-01T09:00:00.000Z`; a data vem como `2026-10-29T00:00:00.000Z`.
/// Converter para o fuso do aparelho mostraria 06:00 e, para a data, o dia
/// anterior. Ler os campos em UTC devolve exatamente o que foi digitado.
class Janela {
  const Janela({
    required this.id,
    required this.dia,
    required this.horaInicio,
    required this.minutoInicio,
    required this.horaFim,
    required this.minutoFim,
    required this.modalidades,
  });

  final int id;

  /// Só a data (sem hora nem fuso).
  final DateTime dia;
  final int horaInicio;
  final int minutoInicio;
  final int horaFim;
  final int minutoFim;

  /// Como o material pode sair nesta janela. Vazia quando a janela foi
  /// cadastrada sem nenhuma forma de entrega: o servidor recusa o agendamento.
  final List<Modalidade> modalidades;

  String get faixa =>
      '${hora(horaInicio, minutoInicio)} às ${hora(horaFim, minutoFim)}';

  bool get semModalidade => modalidades.isEmpty;

  /// A única modalidade da janela, quando não há o que escolher.
  Modalidade? get modalidadeUnica =>
      modalidades.length == 1 ? modalidades.first : null;

  /// Quem faz o transporte nesta janela, quando ela é uma das três combinações
  /// novas; `null` numa janela antiga, que fica com o comportamento de antes
  /// (a lista de modalidades para escolher).
  ModoDeTransporte? get modo => ModoDeTransporte.exato(modalidades);

  factory Janela.fromJson(Map<String, dynamic> json) {
    final dia = DateTime.parse(json['dia'] as String).toUtc();
    final inicio = DateTime.parse(json['horaInicio'] as String).toUtc();
    final fim = DateTime.parse(json['horaFim'] as String).toUtc();
    return Janela(
      id: json['id'] as int,
      dia: DateTime(dia.year, dia.month, dia.day),
      horaInicio: inicio.hour,
      minutoInicio: inicio.minute,
      horaFim: fim.hour,
      minutoFim: fim.minute,
      modalidades: _modalidades(json['tiposLogistica']),
    );
  }

  /// A coluna é JSON: volta como lista, como texto com a lista, ou nula.
  static List<Modalidade> _modalidades(Object? bruto) {
    var valor = bruto;
    if (valor is String) {
      try {
        valor = jsonDecode(valor);
      } on FormatException {
        return const [];
      }
    }
    if (valor is! List) return const [];
    return [
      for (final v in valor) ?Modalidade.doCodigo(v is String ? v : null),
    ];
  }
}

/// As janelas agrupadas por dia, em ordem de data e, dentro do dia, de hora.
Map<DateTime, List<Janela>> agruparPorDia(Iterable<Janela> janelas) {
  final ordenadas = janelas.toList()
    ..sort((a, b) {
      final porDia = a.dia.compareTo(b.dia);
      if (porDia != 0) return porDia;
      return (a.horaInicio * 60 + a.minutoInicio).compareTo(
        b.horaInicio * 60 + b.minutoInicio,
      );
    });
  final mapa = <DateTime, List<Janela>>{};
  for (final j in ordenadas) {
    mapa.putIfAbsent(j.dia, () => []).add(j);
  }
  return mapa;
}
