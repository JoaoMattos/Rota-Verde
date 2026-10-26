import '../../../core/config/env.dart';

/// O que está sendo denunciado.
enum TipoDeDenuncia {
  mensagem('mensagem', 'Denunciar mensagem'),
  conversa('conversa', 'Denunciar conversa'),
  anuncio('anúncio', 'Denunciar anúncio'),
  empresa('empresa', 'Denunciar empresa');

  const TipoDeDenuncia(this.rotulo, this.titulo);

  /// Para dentro da frase ("Denúncia de mensagem").
  final String rotulo;

  /// O título da folha.
  final String titulo;
}

/// Por que a pessoa denuncia.
enum MotivoDaDenuncia {
  ofensivo('Conteúdo ofensivo ou ameaça'),
  golpe('Golpe, fraude ou spam'),
  dadosPessoais('Expõe dados pessoais de alguém'),
  falso('Anúncio ou perfil falso'),
  outro('Outro motivo');

  const MotivoDaDenuncia(this.rotulo);

  final String rotulo;
}

/// Uma denúncia de conteúdo de outra pessoa (mensagem, conversa, anúncio ou
/// empresa), pronta para virar um e-mail à equipe do Rota Verde.
///
/// **O aplicativo não envia nada sozinho:** abre o aplicativo de e-mail da
/// pessoa com o texto pronto, e ela confere e envia. Não há rota de denúncia no
/// servidor, e o texto traz o necessário para a equipe achar o conteúdo (o que
/// foi denunciado e a conta de quem denuncia).
class Denuncia {
  const Denuncia({
    required this.tipo,
    required this.motivo,
    required this.referencia,
    required this.denuncianteId,
    required this.denuncianteNome,
    this.trecho,
    this.detalhes,
    this.versaoDoApp = AppConfig.versao,
  });

  /// O quanto do texto denunciado vai no e-mail.
  static const limiteDoTrecho = 300;

  final TipoDeDenuncia tipo;
  final MotivoDaDenuncia motivo;

  /// O que foi denunciado, para a equipe achar ("Coleta #11 · mensagem #5").
  final String referencia;

  /// O texto denunciado, quando há um (a mensagem).
  final String? trecho;

  /// O que a pessoa escreveu a mais, opcional.
  final String? detalhes;
  final int denuncianteId;
  final String denuncianteNome;
  final String versaoDoApp;

  String get assunto => 'Denúncia de ${tipo.rotulo}: ${motivo.rotulo}';

  String get corpo {
    final t = trecho?.trim();
    final d = detalhes?.trim();
    final cortado = t != null && t.length > limiteDoTrecho
        ? '${t.substring(0, limiteDoTrecho)}…'
        : t;
    return [
      'Denúncia enviada pelo aplicativo Rota Verde.',
      '',
      'Tipo: ${tipo.rotulo}',
      'Motivo: ${motivo.rotulo}',
      'O que foi denunciado: $referencia',
      if (cortado != null && cortado.isNotEmpty) 'Trecho: "$cortado"',
      if (d != null && d.isNotEmpty) 'Detalhes: $d',
      '',
      'Conta de quem denuncia: $denuncianteNome (conta #$denuncianteId)',
      'Versão do aplicativo: $versaoDoApp',
    ].join('\n');
  }

  /// O `mailto:` para a equipe, com assunto e texto. `Uri.encodeComponent`
  /// escreve o espaço como `%20` (os parâmetros de `Uri` o escreveriam como
  /// `+`, que os aplicativos de e-mail mostram literalmente).
  Uri get mailto => Uri.parse(
    'mailto:${AppConfig.emailDeContato}'
    '?subject=${Uri.encodeComponent(assunto)}'
    '&body=${Uri.encodeComponent(corpo)}',
  );

  /// O mesmo texto, completo, para quem não tem aplicativo de e-mail: vai para
  /// a área de transferência.
  String get textoCompleto =>
      'Para: ${AppConfig.emailDeContato}\nAssunto: $assunto\n\n$corpo';
}
