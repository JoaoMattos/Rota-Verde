import '../api_client.dart';

/// A Minha Rota (RF40, `/rota/*`): as paradas do dia de quem pede, em ordem.
///
/// Quem monta a rota é o servidor: ele junta as coletas agendadas ou em
/// trânsito do dia em que a pessoa participa (a transportadora com as
/// retiradas e as entregas dos fretes que aceitou; o comprador que busca; o
/// vendedor que entrega), ordena pelo início da janela e, no mesmo horário,
/// pela mais próxima da parada anterior. O app só mostra.
class RotaApi {
  const RotaApi(this._client);

  final ApiClient _client;

  /// As paradas de um [dia] (`?dia=AAAA-MM-DD`): `{ dia, fusoHorario, total,
  /// paradas: [...] }`. Sem [dia], o servidor usa hoje em America/Sao_Paulo.
  Future<dynamic> minha({DateTime? dia}) =>
      _client.get('rota/minha', query: {'dia': dia == null ? null : _iso(dia)});

  /// "2026-11-30": só a data, do jeito que a rota espera.
  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
