import '../../../core/format/brl.dart';
import 'periodo.dart';
import 'recolha.dart';

/// Uma coluna do gráfico por semana (ou por mês, no relatório de tudo).
class BarraDoGrafico {
  const BarraDoGrafico(this.rotulo, this.kg);

  final String rotulo;
  final double kg;
}

/// Quanto de um material foi recolhido no período.
class VolumePorMaterial {
  const VolumePorMaterial(this.nome, this.kg);

  final String nome;
  final double kg;
}

/// Os números do período (tela 9.1): o que foi recolhido, o que está
/// pendente, o que foi cancelado, por semana e por material.
///
/// Conta só **peso conhecido**: uma recolha sem peso seguro (texto livre sem
/// unidade, faixa, "5 sacos de 10 kg") não entra na soma de quilos, e o resumo
/// diz quantas ficaram de fora em vez de chutar. O app não faz conta de
/// dinheiro aqui; o relatório é de volume.
class ResumoDoPeriodo {
  const ResumoDoPeriodo({
    required this.periodo,
    required this.recolhas,
    required this.realizadas,
    required this.pendentes,
    required this.canceladas,
    required this.recolhidoKg,
    required this.semPeso,
    required this.barras,
    required this.materiais,
  });

  final PeriodoDoRelatorio periodo;

  /// Todas as recolhas do período, de qualquer estado.
  final List<Recolha> recolhas;
  final int realizadas;
  final int pendentes;
  final int canceladas;

  /// A soma dos pesos conhecidos das recolhas realizadas.
  final double recolhidoKg;

  /// Realizadas cujo peso não se sabe com segurança (fora de [recolhidoKg]).
  final int semPeso;
  final List<BarraDoGrafico> barras;
  final List<VolumePorMaterial> materiais;

  bool get vazio => recolhas.isEmpty;

  /// Há quilos para desenhar nos gráficos.
  bool get temPeso => recolhidoKg > 0;

  /// A semana do mês: S1 do dia 1 ao 7, S2 do 8 ao 14, S3 do 15 ao 21 e S4 do
  /// 22 ao fim.
  static int semanaDoMes(DateTime d) => ((d.day - 1) ~/ 7).clamp(0, 3);

  static const _mesesCurtos = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];

  static ResumoDoPeriodo calcular(
    List<Recolha> todas,
    PeriodoDoRelatorio periodo,
  ) {
    final doPeriodo = [
      for (final r in todas)
        if (periodo.contem(r.referencia)) r,
    ];
    var realizadas = 0;
    var pendentes = 0;
    var canceladas = 0;
    var semPeso = 0;
    var total = 0.0;
    final semanas = List<double>.filled(4, 0);
    final meses = <int, double>{};
    final porMaterial = <String, ({String nome, double kg})>{};

    for (final r in doPeriodo) {
      switch (r.grupo) {
        case GrupoDeRecolha.pendente:
          pendentes++;
        case GrupoDeRecolha.cancelada:
          canceladas++;
        case GrupoDeRecolha.realizada:
          realizadas++;
          final peso = r.pesoKg;
          if (peso == null) {
            semPeso++;
            continue;
          }
          total += peso;
          final dia = r.referencia;
          if (dia != null) {
            semanas[semanaDoMes(dia)] += peso;
            meses.update(
              dia.year * 12 + dia.month - 1,
              (v) => v + peso,
              ifAbsent: () => peso,
            );
          }
          for (final p in r.pesoPorMaterial) {
            final chave = p.nome.toLowerCase();
            final atual = porMaterial[chave];
            porMaterial[chave] = (
              nome: atual?.nome ?? p.nome,
              kg: (atual?.kg ?? 0) + p.kg,
            );
          }
      }
    }

    final barras = periodo.ehTudo
        ? _barrasPorMes(meses)
        : [for (var i = 0; i < 4; i++) BarraDoGrafico('S${i + 1}', semanas[i])];

    final ordenados = porMaterial.values.toList()
      ..sort((a, b) => b.kg.compareTo(a.kg));
    final materiais = <VolumePorMaterial>[
      for (final m in ordenados.take(5)) VolumePorMaterial(m.nome, m.kg),
    ];
    if (ordenados.length > 5) {
      materiais.add(
        VolumePorMaterial(
          'Outros materiais',
          ordenados.skip(5).fold<double>(0, (s, m) => s + m.kg),
        ),
      );
    }

    return ResumoDoPeriodo(
      periodo: periodo,
      recolhas: doPeriodo,
      realizadas: realizadas,
      pendentes: pendentes,
      canceladas: canceladas,
      recolhidoKg: total,
      semPeso: semPeso,
      barras: barras,
      materiais: materiais,
    );
  }

  /// Os últimos seis meses com recolha, do mais antigo ao mais novo.
  static List<BarraDoGrafico> _barrasPorMes(Map<int, double> meses) {
    final chaves = meses.keys.toList()..sort();
    return [
      for (final k in chaves.skip(chaves.length > 6 ? chaves.length - 6 : 0))
        BarraDoGrafico(
          '${_mesesCurtos[k % 12]}/${((k ~/ 12) % 100).toString().padLeft(2, '0')}',
          meses[k]!,
        ),
    ];
  }
}

/// `4300` vira `4,3 t`; `850` vira `850 kg`; `12.5` vira `12,5 kg`. Em
/// toneladas, [casas] casas decimais (o total usa uma; o material, duas).
String pesoBr(double kgValor, {int casas = 1}) {
  if (kgValor >= 1000) {
    final t = (kgValor / 1000).toStringAsFixed(casas).replaceFirst('.', ',');
    return '$t t';
  }
  return kg(kgValor);
}
