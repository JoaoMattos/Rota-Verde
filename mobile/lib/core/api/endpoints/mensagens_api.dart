import '../api_client.dart';

/// O chat por coleta (`/mensagens/*`). Só quem é parte da coleta (vendedor,
/// comprador ou transportadora) lê e escreve: o servidor confere em cada rota.
class MensagensApi {
  const MensagensApi(this._client);

  final ApiClient _client;

  /// Uma linha por conversa, com a prévia, as não lidas e o selo de novidade:
  /// `{ data: [...] }`.
  Future<dynamic> conversas() => _client.get('mensagens/conversas');

  /// Abre a conversa (as mais recentes, até 500) **e a marca como lida**. Com
  /// [q] devolve só as mensagens que contêm o texto e não marca leitura.
  Future<dynamic> getMensagens(int coletaId, {String? q}) =>
      _client.get('mensagens/$coletaId', query: {'q': q});

  /// O que chegou depois da mensagem [depoisDe] (o delta do polling). **Não
  /// marca leitura**: quem marca é a abertura da conversa e [marcarLida].
  Future<dynamic> novas(int coletaId, {required int depoisDe}) =>
      _client.get('mensagens/$coletaId/novas', query: {'depoisDe': depoisDe});

  /// Leitura explícita: quando há alguém olhando a conversa.
  Future<dynamic> marcarLida(int coletaId) =>
      _client.post('mensagens/$coletaId/lida');

  /// A imagem de uma mensagem (`{ tipo, nome, conteudo }`, com `conteudo` em
  /// data URL de até 2 MB). Fora das listas de propósito, uma por vez.
  Future<dynamic> anexo(int mensagemId) =>
      _client.get('mensagens/anexo/$mensagemId');

  /// Envia texto, imagem ou os dois (um dos dois é obrigatório). [chaveUnica]
  /// é o código da ação (`Idempotency-Key`): um reenvio com o mesmo código não
  /// duplica a mensagem no servidor.
  Future<dynamic> enviarMensagem(
    int coletaId, {
    String? texto,
    Map<String, dynamic>? anexo,
    String? chaveUnica,
  }) => _client.request(
    'POST',
    'mensagens/$coletaId',
    body: {
      if (texto != null) 'texto': texto,
      if (anexo != null) 'anexo': anexo,
    },
    headers: chaveUnica == null ? null : {'Idempotency-Key': chaveUnica},
  );
}
