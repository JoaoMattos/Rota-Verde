import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/coletas_api.dart';
import '../../../core/api/endpoints/frete_api.dart';
import '../../../core/cep/cep_service.dart';
import '../../../core/device/miniatura_da_foto.dart';
import '../../../core/device/seletor_de_foto.dart';
import '../../../core/format/datas.dart';
import '../../../core/format/quantidade.dart' as qtd;
import '../../../core/ui/material_visual.dart';
import '../../mapa/data/modo_de_transporte.dart';
import '../../mapa/data/oferta.dart';
import '../data/cadastro.dart';

/// As cinco etapas do cadastro de resíduo.
enum EtapaDoCadastro {
  informacoes('Informações', 'Que material é e onde ele está.'),
  preco('Preço', 'Defina como será o preço do seu resíduo.'),
  disponibilidade(
    'Disponibilidade',
    'Informe os dias e horários para entrega ou retirada.',
  ),
  pagamento('Pagamento', 'Selecione as formas de pagamento que você aceita.'),
  confirmar('Confirmar', 'Revise as informações antes de publicar.');

  const EtapaDoCadastro(this.titulo, this.subtitulo);

  final String titulo;
  final String subtitulo;
}

/// O cadastro de um resíduo para venda (`POST /coletas`), em cinco etapas.
///
/// **O app não calcula dinheiro nem frete**: o preço do lote e o do frete são o
/// que a pessoa digitou (em centavos inteiros), a sugestão de frete é a do
/// servidor, e o valor por quilo é só uma estimativa de leitura ao lado do
/// preço do lote.
///
/// **A foto do resíduo é obrigatória** (RF09): ao menos uma, até
/// [maximoDeFotos]. Vai como *data URL* dentro de `materiais[].fotos` — o mesmo
/// formato da foto do recebimento, já que o servidor ainda não tem onde guardar
/// arquivos (issue #3) —, todas no primeiro material, porque a regra do
/// servidor é do anúncio inteiro. A lista do mapa não engorda com isso: cada
/// foto vai com a sua MINIATURA (`materiais[].miniaturas`, na mesma ordem),
/// feita aqui no aparelho, e a lista do servidor leva só a miniatura da
/// primeira.
class CadastroDeResiduoController extends ChangeNotifier {
  CadastroDeResiduoController({
    required this._coletas,
    required this._frete,
    required this._cepService,
    required this._seletor,
    GeradorDeMiniatura? miniaturas,
    DateTime Function()? agora,
    String? cepInicial,
    String? enderecoInicial,
    String? numeroInicial,
  }) : _agora = agora ?? DateTime.now,
       _gerador = miniaturas ?? const GeradorDeMiniaturaNoAparelho(),
       _cep = CepService.formatar(cepInicial ?? ''),
       _endereco = enderecoInicial ?? '',
       _numero = numeroInicial ?? '' {
    // Um CEP do perfil já completo vem como localizado só depois da consulta.
    // Com o endereço do perfil já preenchido, a consulta só traz a posição: o
    // texto da pessoa não é trocado, e um CEP que o serviço não conhece não
    // acusa erro numa tela que ela ainda nem mexeu.
    if (CepService.normalizar(_cep) != null) {
      unawaited(_buscarCep(preencherEndereco: _endereco.isEmpty));
    }
  }

  /// O servidor aceita até cinco fotos por anúncio.
  static const maximoDeFotos = 5;

  /// E recusa imagem acima de 2 MB (contados no texto do data URL, como na
  /// foto do recebimento).
  static const limiteDaFoto = 2 * 1024 * 1024;

  final ColetasApi _coletas;
  final FreteApi _frete;
  final CepService _cepService;
  final SeletorDeFoto _seletor;
  final GeradorDeMiniatura _gerador;
  final DateTime Function() _agora;

  EtapaDoCadastro _etapa = EtapaDoCadastro.informacoes;
  String? _erro;
  bool _descartado = false;

  // Etapa 1
  final Set<MaterialCat> _materiais = {};
  final Map<MaterialCat, String> _pesos = {};
  String _quantidade = '';
  String _observacoes = '';
  String _cep;
  String _endereco;
  String _numero;
  bool _buscandoCep = false;
  bool _cepLocalizado = false;
  String? _erroCep;

  /// Onde o material está, em graus: a posição que o serviço de CEP deu, ou a
  /// que a pessoa ajustou no mapa. `null` quando nenhuma das duas existe, e aí
  /// é o servidor que procura o endereço.
  double? _latitude;
  double? _longitude;
  bool _localAjustado = false;

  // Fotos do resíduo (RF09)
  final List<FotoEscolhida> _fotos = [];

  /// A miniatura de cada foto, na mesma posição; `null` onde não deu para
  /// fazê-la (a foto vai do mesmo jeito).
  final List<String?> _miniaturas = [];
  bool _lendoFoto = false;
  String? _erroDaFoto;

  /// O texto do erro que veio de uma permissão negada (câmera ou galeria).
  String? _erroDePermissao;

  // Etapa 2
  ModeloPreco _modelo = ModeloPreco.fixo;
  int? _precoCentavos;
  int? _freteCentavos;
  SugestaoDeFrete? _sugestao;
  bool _buscandoSugestao = false;
  String? _erroSugestao;

  // Etapa 3
  final List<JanelaDoCadastro> _janelas = [];
  ModoDeTransporte? _ultimoModo;

  // Etapa 4
  final Set<FormaDePagamento> _formas = {FormaDePagamento.pix};

  // Publicação
  bool _publicando = false;
  int? _idPublicado;

  EtapaDoCadastro get etapa => _etapa;
  int get indiceDaEtapa => _etapa.index;
  static int get totalDeEtapas => EtapaDoCadastro.values.length;

  /// O que impediu de avançar ou publicar, na linguagem da tela.
  String? get erro => _erro;

  Set<MaterialCat> get materiais => Set.unmodifiable(_materiais);
  String pesoDe(MaterialCat m) => _pesos[m] ?? '';
  String get quantidade => _quantidade;
  String get observacoes => _observacoes;
  String get cep => _cep;
  String get endereco => _endereco;
  String get numero => _numero;
  bool get buscandoCep => _buscandoCep;
  bool get cepLocalizado => _cepLocalizado;
  String? get erroCep => _erroCep;

  /// A posição do material, ou `null` se ainda não se sabe.
  double? get latitude => _latitude;
  double? get longitude => _longitude;
  bool get temLocal => _latitude != null && _longitude != null;

  /// A pessoa moveu o pino no mapa: a posição dela vale mais que a do CEP.
  bool get localAjustado => _localAjustado;

  /// As fotos do resíduo, já reduzidas na origem; a primeira é a capa.
  List<FotoEscolhida> get fotos => List.unmodifiable(_fotos);

  /// A miniatura de cada foto de [fotos], na mesma ordem.
  List<String?> get miniaturas => List.unmodifiable(_miniaturas);
  bool get lendoFoto => _lendoFoto;

  /// Ainda cabe mais uma foto.
  bool get cabeFoto => _fotos.length < maximoDeFotos;

  /// Por que a última foto não entrou (permissão, tamanho), ou `null`.
  String? get erroDaFoto => _erroDaFoto;

  /// O erro da foto é a permissão negada: só a pessoa a liga de novo, nos
  /// ajustes do aparelho.
  bool get precisaDosAjustes =>
      _erroDaFoto != null && _erroDaFoto == _erroDePermissao;

  ModeloPreco get modelo => _modelo;
  int? get precoCentavos => _precoCentavos;
  int? get freteCentavos => _freteCentavos;
  SugestaoDeFrete? get sugestao => _sugestao;
  bool get buscandoSugestao => _buscandoSugestao;
  String? get erroSugestao => _erroSugestao;

  List<JanelaDoCadastro> get janelas => List.unmodifiable(_janelas);
  Set<FormaDePagamento> get formas => Set.unmodifiable(_formas);

  bool get publicando => _publicando;

  /// O anúncio foi publicado: o id que o servidor deu.
  int? get idPublicado => _idPublicado;
  bool get publicado => _idPublicado != null;

  /// A pessoa já mexeu em algo: sair pede confirmação.
  bool get temAlteracao =>
      _materiais.isNotEmpty ||
      _fotos.isNotEmpty ||
      _quantidade.isNotEmpty ||
      _observacoes.isNotEmpty ||
      _precoCentavos != null ||
      _freteCentavos != null ||
      _janelas.isNotEmpty;

  /// O título do anúncio: o material (ou materiais) escolhido.
  String get titulo {
    final nomes = [
      for (final m in MaterialCat.values)
        if (_materiais.contains(m)) m.label,
    ];
    return nomes.isEmpty ? 'Resíduo' : nomes.join(', ');
  }

  /// O valor por quilo estimado ("≈ R$ 1,85/kg"), só com o preço do lote e um
  /// peso confiável: a soma dos pesos digitados (se todos os materiais têm
  /// peso) ou o peso lido da quantidade aproximada. Nunca entra em conta
  /// nenhuma.
  String? get textoPorKg {
    final preco = _precoCentavos;
    if (preco == null || !_modelo.temPreco) return null;
    final pesos = [for (final m in _materiais) qtd.pesoDigitado(pesoDe(m))];
    if (pesos.isNotEmpty && pesos.every((p) => p != null)) {
      return qtd.textoPorKgComPeso(
        preco,
        pesos.fold<double>(0, (s, p) => s + p!),
      );
    }
    return qtd.textoPorKg(preco, _quantidade);
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  void _limparErro() => _erro = null;

  // ---- Etapa 1 -----------------------------------------------------------

  void alternarMaterial(MaterialCat m) {
    if (!_materiais.remove(m)) {
      _materiais.add(m);
    } else {
      _pesos.remove(m);
    }
    _limparErro();
    _avisar();
  }

  void definirPeso(MaterialCat m, String texto) {
    _pesos[m] = texto;
    _avisar();
  }

  void definirQuantidade(String texto) {
    _quantidade = texto;
    _avisar();
  }

  void definirObservacoes(String texto) {
    _observacoes = texto;
  }

  /// Tira ou escolhe uma foto do resíduo. O seletor já a reduz na origem
  /// (lado maior de 1280 px, qualidade 80), como na foto do recebimento.
  Future<void> escolherFoto(OrigemDaFoto origem) async {
    if (_lendoFoto || _publicando) return;
    if (!cabeFoto) {
      _erroDaFoto =
          'O anúncio aceita até $maximoDeFotos fotos. Remova uma para trocar.';
      _avisar();
      return;
    }
    _lendoFoto = true;
    _erroDaFoto = null;
    _avisar();
    try {
      final f = await _seletor.escolher(origem);
      if (f != null) {
        if (f.dataUrl.length > limiteDaFoto) {
          _erroDaFoto =
              'A imagem passa de 2 MB. Tire a foto de novo, de mais longe, ou '
              'escolha outra.';
        } else {
          // A miniatura é feita enquanto a tela ainda diz "lendo a foto", e
          // falhar nela não recusa a foto.
          final miniatura = await _gerador.miniaturaDe(f);
          _fotos.add(f);
          _miniaturas.add(miniatura);
          _limparErro();
        }
      }
    } on FotoIndisponivel catch (e) {
      _erroDaFoto = e.mensagem;
      _erroDePermissao = e.permissaoNegada ? e.mensagem : null;
    } on Object {
      _erroDaFoto = 'Não foi possível pegar a foto. Tente de novo.';
    } finally {
      _lendoFoto = false;
    }
    _avisar();
  }

  void removerFoto(int i) {
    if (i < 0 || i >= _fotos.length) return;
    _fotos.removeAt(i);
    if (i < _miniaturas.length) _miniaturas.removeAt(i);
    _erroDaFoto = null;
    _avisar();
  }

  void definirEndereco(String texto) {
    _endereco = texto;
  }

  void definirNumero(String texto) {
    _numero = texto;
  }

  /// O CEP muda: com os 8 dígitos, consulta o endereço (e o preenche).
  void definirCep(String texto) {
    final formatado = CepService.formatar(texto);
    if (formatado == _cep) return;
    _cep = formatado;
    _cepLocalizado = false;
    _erroCep = null;
    // Outro CEP é outro lugar: nem a posição do CEP antigo nem o ajuste feito
    // sobre ela valem mais.
    _latitude = null;
    _longitude = null;
    _localAjustado = false;
    _avisar();
    if (CepService.normalizar(_cep) != null) unawaited(_buscarCep());
  }

  /// A pessoa confirmou o pino no mapa.
  void definirLocal(double latitude, double longitude) {
    _latitude = latitude;
    _longitude = longitude;
    _localAjustado = true;
    _avisar();
  }

  Future<void> _buscarCep({bool preencherEndereco = true}) async {
    final consultado = _cep;
    _buscandoCep = true;
    _avisar();
    final r = await _cepService.buscar(consultado);
    if (_descartado || consultado != _cep) return;
    _buscandoCep = false;
    if (r == null) {
      if (preencherEndereco) {
        _erroCep = 'CEP não encontrado. Digite o endereço.';
      }
    } else {
      _cepLocalizado = true;
      if (preencherEndereco && r.endereco.isNotEmpty) _endereco = r.endereco;
      // A mesma posição que a web manda: a do serviço de CEP. Sem ela, o
      // servidor geocodifica o endereço, e o Nominatim erra o logradouro
      // brasileiro com frequência. O que a pessoa já ajustou no mapa não é
      // trocado por uma consulta que chegou depois.
      final la = r.latitude;
      final lo = r.longitude;
      if (!_localAjustado &&
          la != null &&
          lo != null &&
          _coordenadaValida(la, lo)) {
        _latitude = la;
        _longitude = lo;
      }
    }
    _avisar();
  }

  static bool _coordenadaValida(double la, double lo) =>
      la.isFinite &&
      lo.isFinite &&
      la.abs() <= 90 &&
      lo.abs() <= 180 &&
      // O serviço de CEP devolve 0,0 quando não conhece a posição.
      !(la == 0 && lo == 0);

  // ---- Etapa 2 -----------------------------------------------------------

  void escolherModelo(ModeloPreco m) {
    _modelo = m;
    _limparErro();
    _avisar();
  }

  void definirPreco(int? centavos) {
    _precoCentavos = centavos;
    _avisar();
  }

  void definirFrete(int? centavos) {
    _freteCentavos = centavos;
    _avisar();
  }

  /// Pede ao servidor a sugestão de frete, com os materiais e os pesos de
  /// agora. É chamada ao entrar na etapa do preço e no "Recalcular".
  Future<void> buscarSugestao() async {
    if (_materiais.isEmpty) return;
    _buscandoSugestao = true;
    _erroSugestao = null;
    _avisar();
    try {
      final cep = CepService.normalizar(_cep);
      final resposta = await _frete.calcularFrete(
        materiais: _materiaisParaEnvio(comDescricao: false),
        cepOrigem: cep,
        quantidadeEstimada: _quantidade.trim().isEmpty
            ? null
            : _quantidade.trim().substring(
                0,
                _quantidade.trim().length.clamp(0, 100),
              ),
      );
      if (resposta is! Map) {
        throw const ApiException('Resposta inesperada do servidor de frete.');
      }
      _sugestao = SugestaoDeFrete.fromJson(resposta.cast<String, dynamic>());
    } on Object catch (e) {
      _sugestao = null;
      _erroSugestao = e is ApiException
          ? e.message
          : 'Não foi possível sugerir o frete agora.';
    }
    _buscandoSugestao = false;
    _avisar();
  }

  /// Passa a sugestão do servidor para o preço do frete.
  void usarSugestao() {
    final s = _sugestao;
    if (s == null) return;
    _freteCentavos = s.valorCentavos;
    _limparErro();
    _avisar();
  }

  // ---- Etapa 3 e 4 -------------------------------------------------------

  /// O modo de transporte escolhido por último (ao adicionar ou trocar um
  /// horário): o horário novo começa com ele. A escolha continua por janela
  /// (RF12), mas quase sempre se repete, e refazer a cada horário seria só
  /// trabalho. `null` antes do primeiro horário: aí a pessoa escolhe.
  ModoDeTransporte? get modoParaNovaJanela => _ultimoModo;

  void adicionarJanela(JanelaDoCadastro j) {
    _janelas.add(j);
    _ultimoModo = j.modo;
    _limparErro();
    _avisar();
  }

  void removerJanela(int i) {
    if (i < 0 || i >= _janelas.length) return;
    _janelas.removeAt(i);
    _avisar();
  }

  /// Troca quem faz o transporte num horário já adicionado.
  void escolherModo(int i, ModoDeTransporte modo) {
    if (i < 0 || i >= _janelas.length) return;
    _janelas[i] = _janelas[i].comModo(modo);
    _ultimoModo = modo;
    _limparErro();
    _avisar();
  }

  void alternarForma(FormaDePagamento f) {
    if (!_formas.remove(f)) _formas.add(f);
    _limparErro();
    _avisar();
  }

  /// As modalidades que o comprador poderá escolher: a união das janelas.
  List<Modalidade> get modalidadesOferecidas => [
    for (final m in Modalidade.values)
      if (_janelas.any((j) => j.tipos.contains(m))) m,
  ];

  /// Quem faz o transporte nos horários, sem repetir, na ordem terceiro,
  /// comprador, vendedor (a mesma de `modosTransporte` no servidor).
  List<ModoDeTransporte> get modosOferecidos => [
    for (final m in ModoDeTransporte.values)
      if (_janelas.any((j) => j.modo == m)) m,
  ];

  /// Algum horário passa por transportadora, que cobra o frete: nele o frete
  /// precisa ser maior que zero. Frete zero só faz sentido quando é o próprio
  /// vendedor quem entrega (ele pode entregar sem cobrar).
  bool get freteObrigatorio =>
      _janelas.any((j) => j.modo.envolveTransportadora);

  /// O frete está em zero num anúncio que depende de transportadora.
  bool get freteZeroComTransportadora =>
      freteObrigatorio && _freteCentavos == 0;

  // ---- Navegação e validação ----------------------------------------------

  /// O motivo de a etapa [e] ainda não poder seguir, ou `null` se está pronta.
  String? problemaDa(EtapaDoCadastro e) {
    switch (e) {
      case EtapaDoCadastro.informacoes:
        if (_materiais.isEmpty) {
          return 'Selecione pelo menos um tipo de material.';
        }
        for (final m in _materiais) {
          final bruto = pesoDe(m).trim();
          if (bruto.isNotEmpty && qtd.pesoDigitado(bruto) == null) {
            return 'O peso de ${m.label.toLowerCase()} precisa ser um número '
                'em kg.';
          }
        }
        if (_quantidade.trim().isEmpty) {
          return 'Informe a quantidade aproximada.';
        }
        // Na ordem da tela: as fotos ficam entre a quantidade e o endereço.
        if (_fotos.isEmpty) {
          return 'Adicione ao menos uma foto do resíduo: é por ela que o '
              'comprador confere o material.';
        }
        if (CepService.normalizar(_cep) == null) {
          return 'Informe o CEP do local, com os 8 dígitos.';
        }
        if (_endereco.trim().isEmpty) return 'Informe o endereço.';
        return null;
      case EtapaDoCadastro.preco:
        if (_modelo.temPreco && (_precoCentavos ?? 0) <= 0) {
          return 'Informe o preço do lote.';
        }
        if (_freteCentavos == null) {
          return 'Informe o preço do frete. Use a sugestão do sistema se '
              'preferir.';
        }
        // Só pega quem voltou ao preço depois de escolher os horários: na
        // primeira passagem ainda não há horário nenhum.
        if (freteZeroComTransportadora) {
          return 'Com transportadora o frete precisa ser maior que zero. '
              'Frete zero só vale quando você mesmo entrega ("Eu, o '
              'vendedor").';
        }
        return null;
      case EtapaDoCadastro.disponibilidade:
        if (_janelas.isEmpty) return 'Adicione pelo menos um horário.';
        if (freteZeroComTransportadora) {
          return 'O frete está em zero, e a transportadora cobra o frete. '
              'Volte ao preço e informe o frete, ou escolha "Eu, o vendedor" '
              'nos horários.';
        }
        return null;
      case EtapaDoCadastro.pagamento:
        if (_formas.isEmpty) {
          return 'Selecione pelo menos uma forma de pagamento.';
        }
        return null;
      case EtapaDoCadastro.confirmar:
        for (final anterior in EtapaDoCadastro.values) {
          if (anterior == EtapaDoCadastro.confirmar) break;
          final p = problemaDa(anterior);
          if (p != null) return p;
        }
        return null;
    }
  }

  /// Avança se a etapa de agora estiver pronta; senão, mostra o motivo.
  bool avancar() {
    final p = problemaDa(_etapa);
    if (p != null) {
      _erro = p;
      _avisar();
      return false;
    }
    if (_etapa == EtapaDoCadastro.confirmar) return false;
    _erro = null;
    _etapa = EtapaDoCadastro.values[_etapa.index + 1];
    _avisar();
    return true;
  }

  /// Volta uma etapa; na primeira, não faz nada (a tela fecha).
  bool voltar() {
    if (_etapa.index == 0) return false;
    _erro = null;
    _etapa = EtapaDoCadastro.values[_etapa.index - 1];
    _avisar();
    return true;
  }

  /// Vai direto a uma etapa anterior (os atalhos da revisão).
  void irPara(EtapaDoCadastro e) {
    if (e.index > _etapa.index) return;
    _erro = null;
    _etapa = e;
    _avisar();
  }

  // ---- Publicar -------------------------------------------------------------

  List<Map<String, Object>> _materiaisParaEnvio({required bool comDescricao}) {
    return [
      for (final m in MaterialCat.values)
        if (_materiais.contains(m))
          {
            'categoria': m.codigo,
            if (comDescricao) 'descricao': m.label,
            if (qtd.pesoDigitado(pesoDe(m)) case final kg?)
              'quantidadeEstimadaKg': kg,
          },
    ];
  }

  /// Os materiais do anúncio com as fotos no primeiro. A regra do servidor é
  /// ao menos uma foto no anúncio inteiro, e quem lê (o mapa, a web) procura
  /// em todos os materiais. Fora de [_materiaisParaEnvio] porque aquela lista
  /// também vai para a sugestão de frete, que não precisa de imagem.
  List<Map<String, Object>> _materiaisComFotos() {
    final materiais = _materiaisParaEnvio(comDescricao: true);
    if (materiais.isEmpty || _fotos.isEmpty) return materiais;
    materiais[0] = {
      ...materiais[0],
      'fotos': [for (final f in _fotos) f.dataUrl],
      // Na mesma ordem das fotos; `null` onde a miniatura não saiu.
      'miniaturas': [
        for (var i = 0; i < _fotos.length; i++)
          i < _miniaturas.length ? _miniaturas[i] : null,
      ],
    };
    return materiais;
  }

  /// O corpo de `POST /coletas`. Os valores vão em **centavos inteiros**: o
  /// cliente da API os converte para reais na saída.
  Map<String, Object?> corpo() {
    final obs = _observacoes.trim();
    final numero = _numero.trim();
    final endereco = _endereco.trim();
    return {
      'enderecoOrigem': numero.isEmpty ? endereco : '$endereco, $numero',
      'cepOrigem': _cep,
      if (temLocal) ...{'latOrigem': _latitude, 'lngOrigem': _longitude},
      'modeloPreco': _modelo.codigo,
      'precoSugerido': _modelo.temPreco ? _precoCentavos : null,
      'precoFrete': _freteCentavos,
      'quantidadeEstimada': _quantidade.trim(),
      'observacoes': obs.isEmpty ? null : obs,
      'formasPagamento': [
        for (final f in FormaDePagamento.values)
          if (_formas.contains(f)) f.codigo,
      ],
      'materiais': _materiaisComFotos(),
      'disponibilidades': [for (final j in _janelas) j.paraEnvio()],
    };
  }

  /// Dia mínimo para um horário: hoje.
  DateTime get hoje => soData(_agora());

  /// Publica o anúncio. Devolve `true` se o servidor criou.
  Future<bool> publicar() async {
    final p = problemaDa(EtapaDoCadastro.confirmar);
    if (p != null) {
      _erro = p;
      _avisar();
      return false;
    }
    if (_publicando) return false;
    _publicando = true;
    _erro = null;
    _avisar();
    try {
      final r = await _coletas.createColeta(corpo());
      _idPublicado = (r is Map ? r['id'] as int? : null) ?? 0;
      _publicando = false;
      _avisar();
      return true;
    } on Object catch (e) {
      _erro = e is ApiException
          ? e.message
          : 'Não foi possível publicar o resíduo. Tente de novo.';
      _publicando = false;
      _avisar();
      return false;
    }
  }

  /// Zera o cadastro para anunciar outro resíduo (mantém o endereço).
  void recomecar() {
    _etapa = EtapaDoCadastro.informacoes;
    _erro = null;
    _materiais.clear();
    _pesos.clear();
    _fotos.clear();
    _miniaturas.clear();
    _erroDaFoto = null;
    _quantidade = '';
    _observacoes = '';
    _modelo = ModeloPreco.fixo;
    _precoCentavos = null;
    _freteCentavos = null;
    _sugestao = null;
    _erroSugestao = null;
    _janelas.clear();
    _ultimoModo = null;
    _formas
      ..clear()
      ..add(FormaDePagamento.pix);
    _idPublicado = null;
    _avisar();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
