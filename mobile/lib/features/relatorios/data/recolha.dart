import '../../../core/format/coleta.dart';
import '../../../core/format/datas.dart';
import '../../../core/ui/feedback.dart';
import '../../mapa/data/oferta.dart';
import 'periodo.dart';

/// O que a pessoa foi numa recolha: quem vendeu, quem comprou ou quem levou.
enum PapelNaRecolha {
  vendeu('Venda', 'Você vendeu'),
  comprou('Compra', 'Você comprou'),
  transportou('Frete', 'Você transportou');

  const PapelNaRecolha(this.rotulo, this.frase);

  /// A palavra curta, para o CSV e o detalhe.
  final String rotulo;

  /// A frase que a lista usa na segunda linha.
  final String frase;
}

/// Em que pé a recolha está, na lente do relatório.
///
/// "Pendente" é tudo o que ainda não foi recolhido nem cancelado: anúncio no
/// mapa, negociando, agendado ou em trânsito. A web chama de pendente só o
/// anúncio disponível, o que escondia a carga que já está a caminho.
enum GrupoDeRecolha {
  realizada('Realizada'),
  pendente('Pendente'),
  cancelada('Cancelada');

  const GrupoDeRecolha(this.rotulo);

  final String rotulo;

  static GrupoDeRecolha doStatus(String status) => switch (status) {
    'finalizada' => GrupoDeRecolha.realizada,
    'cancelada' => GrupoDeRecolha.cancelada,
    _ => GrupoDeRecolha.pendente,
  };
}

/// Uma linha do relatório: um anúncio de que a pessoa participou, visto do lado
/// dela.
///
/// O relatório sai de `GET /coletas`, a única fonte (não há rota de relatório);
/// o app fica só com as coletas em que a pessoa é o vendedor, o comprador ou a
/// transportadora. A regra de quem pode ver o quê continua no servidor.
class Recolha {
  const Recolha({required this.oferta, required this.papel});

  final Oferta oferta;
  final PapelNaRecolha papel;

  /// A recolha da pessoa, ou `null` quando ela não participa da coleta.
  static Recolha? de(Oferta o, int usuarioId) {
    final PapelNaRecolha papel;
    if (o.geradorId == usuarioId) {
      papel = PapelNaRecolha.vendeu;
    } else if (o.compradorId == usuarioId) {
      papel = PapelNaRecolha.comprou;
    } else if (o.transportadoraId == usuarioId) {
      papel = PapelNaRecolha.transportou;
    } else {
      return null;
    }
    return Recolha(oferta: o, papel: papel);
  }

  int get id => oferta.id;

  GrupoDeRecolha get grupo => GrupoDeRecolha.doStatus(oferta.status);

  String get titulo => oferta.titulo;

  /// O estado em uma palavra, para a etiqueta da linha: o que o servidor chama
  /// de "finalizada" o relatório chama de "recolhida".
  String get estado => oferta.status == 'finalizada'
      ? 'Recolhida'
      : rotuloDaColeta(oferta.status);

  JTone get tom => switch (grupo) {
    GrupoDeRecolha.realizada => JTone.ok,
    GrupoDeRecolha.cancelada => JTone.neutral,
    GrupoDeRecolha.pendente =>
      oferta.status == 'agendada' || oferta.status == 'em_transito'
          ? JTone.info
          : JTone.warn,
  };

  /// A frase do alto do detalhe: o que aconteceu e quando.
  String get situacao {
    final dia = diaEMes(referencia);
    return switch (oferta.status) {
      'finalizada' => 'Recolhida em $dia',
      'cancelada' => 'Cancelada em $dia',
      'agendada' =>
        'Agendada para ${diaEHoraMarcados(oferta.agendadaPara) ?? dia}',
      'em_transito' => 'Em trânsito',
      'negociando' => 'Em negociação',
      'disponivel' => 'No mapa, esperando comprador',
      final outro => outro,
    };
  }

  /// A outra ponta que a lista conhece: o vendedor, para quem comprou ou levou.
  /// Quem vendeu não vê o comprador na lista (só no detalhe).
  String? get contraparte => papel == PapelNaRecolha.vendeu
      ? null
      : (oferta.geradorNome.isEmpty ? null : oferta.geradorNome);

  /// O dia em que a recolha conta: quando foi recolhida ou cancelada, ou, se
  /// ainda está aberta, o dia marcado (senão o do anúncio). Em horário do
  /// aparelho, exceto o dia marcado, que o servidor guarda como relógio de
  /// parede e se lê como veio.
  DateTime? get referencia {
    DateTime? local(DateTime? d) => d?.toLocal();
    final marcada = oferta.agendadaPara?.toUtc();
    final dataMarcada = marcada == null
        ? null
        : DateTime(
            marcada.year,
            marcada.month,
            marcada.day,
            marcada.hour,
            marcada.minute,
          );
    return switch (grupo) {
      GrupoDeRecolha.realizada =>
        local(oferta.finalizadaEm) ??
            local(oferta.atualizadoEm) ??
            dataMarcada ??
            local(oferta.criadoEm),
      GrupoDeRecolha.cancelada =>
        local(oferta.canceladaEm) ??
            local(oferta.atualizadoEm) ??
            local(oferta.criadoEm),
      GrupoDeRecolha.pendente => dataMarcada ?? local(oferta.criadoEm),
    };
  }

  /// O peso foi medido no recebimento.
  ///
  /// O comprador digita **um** peso para a carga toda, e o servidor o grava no
  /// primeiro material (`finalizar-entrega`); por isso basta um material com
  /// peso real, e o que está nele vale para o lote inteiro.
  bool get pesoMedido => oferta.materiais.any((m) => (m.pesoRealKg ?? 0) > 0);

  /// O peso em kg, ou `null` quando não há como saber com segurança.
  ///
  /// Vale o peso medido; senão o peso de cada material, quando todos o têm; e,
  /// por último, o que está escrito na quantidade aproximada **se a leitura for
  /// segura** (a mesma regra do valor por quilo: faixa como "50 a 100 kg" e
  /// "5 sacos de 10 kg" ficam de fora, porque somar chute faria o total mentir).
  double? get pesoKg {
    if (pesoMedido) {
      return oferta.materiais.fold<double>(
        0,
        (s, m) => s + (m.pesoRealKg ?? 0),
      );
    }
    return oferta.pesoParaPrecoKg;
  }

  /// O peso de cada material, para o gráfico "Por material".
  ///
  /// Só se separa por material quando o servidor tem o **peso estimado de cada
  /// um** e a carga não foi pesada no recebimento. Em todo outro caso (peso
  /// medido da carga toda, ou peso lido do texto), o peso vai inteiro para o
  /// lote, com o nome dos materiais juntos: repartir seria inventar.
  List<({String nome, double kg})> get pesoPorMaterial {
    final materiais = oferta.materiais;
    final peso = pesoKg;
    if (materiais.isEmpty || peso == null) return const [];
    if (!pesoMedido && materiais.every((m) => (m.pesoKg ?? 0) > 0)) {
      return [
        for (final m in materiais) (nome: _nomeDoMaterial(m), kg: m.pesoKg!),
      ];
    }
    return [(nome: materiais.map(_nomeDoMaterial).join(' + '), kg: peso)];
  }

  static String _nomeDoMaterial(OfertaMaterial m) =>
      m.descricao.isEmpty ? m.categoria.label : m.descricao;

  /// O texto em que a busca procura: número, material, vendedor e quantidade.
  String get textoDeBusca => _semAcento(
    [
      '$id',
      '#$id',
      for (final m in oferta.materiais) _nomeDoMaterial(m),
      oferta.geradorNome,
      oferta.quantidade ?? '',
      papel.rotulo,
    ].join(' ').toLowerCase(),
  );

  bool combinaCom(String busca) {
    final t = _semAcento(busca.trim().toLowerCase());
    return t.isEmpty || textoDeBusca.contains(t);
  }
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
