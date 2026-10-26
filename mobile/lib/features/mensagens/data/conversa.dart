import '../../../core/api/api_exceptions.dart';
import '../../../core/ui/feedback.dart';
import 'mensagem.dart';

/// O papel de quem lê a lista na coleta de uma conversa.
enum PapelNaConversa {
  gerador('Venda', JTone.ok),
  comprador('Compra', JTone.info),
  transportadora('Transporte', JTone.warn);

  const PapelNaConversa(this.rotulo, this.tom);

  final String rotulo;
  final JTone tom;

  static PapelNaConversa? doCodigo(String? codigo) {
    for (final p in values) {
      if (p.name == codigo) return p;
    }
    return null;
  }

  /// Uma frase para quem abre uma conversa vazia não ficar diante de um campo em
  /// branco (toque para preencher; nada é enviado sozinho).
  List<String> get sugestoes => switch (this) {
    comprador => const [
      'Olá! Comprei o lote e gostaria de combinar a retirada.',
      'Qual o melhor horário para a coleta?',
    ],
    gerador => const [
      'Olá! Vi que você comprou o lote. Posso ajudar com a retirada?',
      'O material já está pronto para sair.',
    ],
    transportadora => const [
      'Olá! Sou a transportadora deste frete. Posso retirar no horário combinado?',
      'Qual a melhor entrada para o caminhão?',
    ],
  };
}

/// As outras pessoas da coleta, do ponto de vista de quem lê.
class ParteDaConversa {
  const ParteDaConversa({
    required this.id,
    required this.nome,
    required this.papel,
  });

  final int id;
  final String nome;
  final PapelNaConversa? papel;
}

/// A última mensagem de uma conversa, o bastante para a prévia da lista.
class UltimaMensagem {
  const UltimaMensagem({
    required this.criadoEm,
    this.texto,
    this.remetenteId,
    this.doSistema = false,
    this.evento,
    this.anexoTipo,
  });

  final DateTime criadoEm;
  final String? texto;
  final int? remetenteId;
  final bool doSistema;
  final String? evento;
  final String? anexoTipo;
}

/// Uma linha da lista de conversas: uma por coleta em que a pessoa é parte.
class Conversa {
  const Conversa({
    required this.coletaId,
    required this.statusColeta,
    required this.resumoMaterial,
    required this.outras,
    required this.naoLidas,
    required this.novo,
    this.papel,
    this.ultima,
  });

  final int coletaId;
  final PapelNaConversa? papel;
  final String statusColeta;
  final String resumoMaterial;
  final List<ParteDaConversa> outras;
  final UltimaMensagem? ultima;

  /// Mensagens de outras pessoas depois da última leitura.
  final int naoLidas;

  /// Nunca aberta por esta pessoa (vale inclusive para a conversa vazia).
  final bool novo;

  /// O nome das outras partes: "Coop. Recicla Norte", "Coop. Recicla Norte +1"
  /// ou, sem ninguém ainda, "Coleta #12".
  String get nome {
    if (outras.isEmpty) return 'Coleta #$coletaId';
    return outras.length > 1
        ? '${outras.first.nome} +${outras.length - 1}'
        : outras.first.nome;
  }

  /// A linha de baixo da lista: o que foi dito por último.
  String previa(int usuarioId) {
    final u = ultima;
    if (u == null) return 'Nenhuma mensagem ainda';
    if (u.doSistema) return rotuloDoEvento(u.evento);
    final prefixo = u.remetenteId == usuarioId ? 'Você: ' : '';
    if (u.texto != null) return '$prefixo${u.texto}';
    if (u.anexoTipo != null) return '${prefixo}Imagem';
    return 'Nenhuma mensagem ainda';
  }

  factory Conversa.fromJson(Map<String, dynamic> json) {
    final ultima = (json['ultimaMensagem'] as Map?)?.cast<String, dynamic>();
    final texto = (ultima?['texto'] as String?)?.trim();
    return Conversa(
      coletaId: json['coletaId'] as int,
      papel: PapelNaConversa.doCodigo(json['papel'] as String?),
      statusColeta: (json['statusColeta'] as String?) ?? '',
      resumoMaterial: ((json['resumoMaterial'] as String?) ?? '').trim(),
      outras: [
        for (final p in (json['outrasPartes'] as List?) ?? const [])
          if (p is Map)
            ParteDaConversa(
              id: p['id'] as int,
              nome: ((p['nomeCompleto'] as String?) ?? 'Usuário').trim(),
              papel: PapelNaConversa.doCodigo(p['papel'] as String?),
            ),
      ],
      ultima: ultima == null
          ? null
          : UltimaMensagem(
              criadoEm: DateTime.parse(ultima['criadoEm'] as String).toLocal(),
              texto: texto == null || texto.isEmpty ? null : texto,
              remetenteId: ultima['remetenteId'] as int?,
              doSistema: ultima['tipo'] == 'sistema',
              evento: ultima['evento'] as String?,
              anexoTipo: ultima['anexoTipo'] as String?,
            ),
      naoLidas: (json['naoLidas'] as int?) ?? 0,
      novo: json['novo'] == true,
    );
  }
}

/// As conversas de uma resposta de `GET /mensagens/conversas` (`{ data: [...] }`
/// ou a lista solta). Uma linha ilegível fica de fora.
List<Conversa> conversasDaResposta(Object? resposta) {
  final lista = switch (resposta) {
    {'data': final List<dynamic> d} => d,
    final List<dynamic> d => d,
    _ => throw const ApiException('Resposta inesperada das conversas.'),
  };
  final conversas = <Conversa>[];
  for (final item in lista) {
    if (item is! Map) continue;
    try {
      conversas.add(Conversa.fromJson(item.cast<String, dynamic>()));
    } on Object {
      // Linha ilegível: segue com as outras.
    }
  }
  return conversas;
}
