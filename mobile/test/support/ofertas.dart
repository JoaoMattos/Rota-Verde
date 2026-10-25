import 'package:rota_verde/features/mapa/data/oferta.dart';
import 'package:rota_verde/features/mapa/data/ofertas_repository.dart';

/// JSON de uma oferta no formato que `GET /coletas` devolve **depois** do
/// `MoneyCodec` (valores em centavos).
Map<String, dynamic> ofertaJson({
  int id = 1,
  String titulo = 'Aparas de PEAD',
  String categoria = 'plastico',
  int? preco = 222000,
  String? quantidade = 'Aprox. 1.200 kg',
  double lat = -22.9056,
  double lng = -47.0608,
  String modelo = 'fixo',
  int geradorId = 2,
  String geradorNome = 'Plasmar Embalagens',
  String status = 'disponivel',
  int? frete = 18000,
  List<String> modalidades = const ['retirada', 'terceirizada'],
  List<String> fotos = const [],
  double? pesoKg,
  String endereco = 'Rua Barão de Jaguara, 215, Cambuí',
  String? observacoes,
  int? compradorId,
  String? agendadaPara,
  String? tipoLogistica,
  String? expiraEm,
  String? motivoCancelamento,
  String? atualizadoEm,
}) => {
  'id': id,
  'compradorId': compradorId,
  'agendadaPara': agendadaPara,
  'tipoLogistica': tipoLogistica,
  'expiraEm': expiraEm,
  'motivoCancelamento': motivoCancelamento,
  'atualizadoEm': atualizadoEm,
  'status': status,
  'modeloPreco': modelo,
  'precoSugerido': preco,
  'precoFinal': null,
  'precoFrete': frete,
  'enderecoOrigem': endereco,
  'latOrigem': lat,
  'lngOrigem': lng,
  'quantidadeEstimada': quantidade,
  'observacoes': observacoes,
  // `coleta.fotos` é a prova de recebimento, não a foto do anúncio: o app a
  // ignora. A foto do anúncio fica em `materiais[].fotos`.
  'fotos': const <String>[],
  'geradorId': geradorId,
  'gerador': {
    'id': geradorId,
    'nomeCompleto': geradorNome,
    'cidade': 'Campinas',
    'estado': 'SP',
  },
  'materiais': [
    {
      'categoria': categoria,
      'descricao': titulo,
      'quantidadeEstimadaKg': pesoKg,
      'fotos': fotos,
    },
  ],
  'modalidadesEntrega': modalidades,
};

Oferta oferta({
  int id = 1,
  String titulo = 'Aparas de PEAD',
  String categoria = 'plastico',
  int? preco = 222000,
  String? quantidade = 'Aprox. 1.200 kg',
  double lat = -22.9056,
  double lng = -47.0608,
  String modelo = 'fixo',
  int geradorId = 2,
  String geradorNome = 'Plasmar Embalagens',
  String status = 'disponivel',
  int? frete = 18000,
  List<String> modalidades = const ['retirada', 'terceirizada'],
  double? pesoKg,
  String endereco = 'Rua Barão de Jaguara, 215, Cambuí',
  int? compradorId,
  String? agendadaPara,
  String? tipoLogistica,
  String? expiraEm,
  String? motivoCancelamento,
}) => Oferta.fromJson(
  ofertaJson(
    compradorId: compradorId,
    agendadaPara: agendadaPara,
    tipoLogistica: tipoLogistica,
    expiraEm: expiraEm,
    motivoCancelamento: motivoCancelamento,
    id: id,
    titulo: titulo,
    categoria: categoria,
    preco: preco,
    quantidade: quantidade,
    lat: lat,
    lng: lng,
    modelo: modelo,
    geradorId: geradorId,
    geradorNome: geradorNome,
    status: status,
    frete: frete,
    modalidades: modalidades,
    pesoKg: pesoKg,
    endereco: endereco,
  ),
);

/// Repositório de mentira: devolve a lista dada, ou lança [erro].
class RepositorioDeMentira implements OfertasRepository {
  RepositorioDeMentira(this.ofertas, {this.erro});

  List<Oferta> ofertas;
  Object? erro;
  int chamadas = 0;

  @override
  Future<List<Oferta>> listar({int limite = 100}) async {
    chamadas++;
    if (erro != null) throw erro!;
    return ofertas;
  }
}
