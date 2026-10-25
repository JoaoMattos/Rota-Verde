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
}) => {
  'id': id,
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
  'fotos': fotos,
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
}) => Oferta.fromJson(
  ofertaJson(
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
