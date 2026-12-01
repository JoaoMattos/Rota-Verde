import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:rota_verde/core/device/abridor_de_links.dart';
import 'package:rota_verde/core/device/ajustes_do_aparelho.dart';
import 'package:rota_verde/core/device/compartilhador.dart';
import 'package:rota_verde/core/device/localizacao.dart';
import 'package:rota_verde/core/device/seletor_de_foto.dart';

/// Um PNG de 1 × 1 pixel: pequeno, e uma imagem de verdade (a tela a decodifica).
final Uint8List pngMinimo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
  'hKmMIQAAAABJRU5ErkJggg==',
);

/// Câmera e galeria de mentira: devolve [foto] (ou lança [erro]) e guarda de
/// onde a pessoa pediu.
class SeletorDeMentira implements SeletorDeFoto {
  SeletorDeMentira({this.foto, this.erro});

  FotoEscolhida? foto;
  Object? erro;
  final List<OrigemDaFoto> pedidos = [];

  @override
  Future<FotoEscolhida?> escolher(OrigemDaFoto origem) async {
    pedidos.add(origem);
    if (erro != null) throw erro!;
    return foto;
  }
}

/// Uma câmera de mentira que sempre devolve o [pngMinimo].
SeletorDeMentira fotoDeMentira() => SeletorDeMentira(
  foto: FotoEscolhida(bytes: pngMinimo, mime: 'image/png'),
);

/// Os ajustes do aparelho de mentira: conta quantas vezes o aplicativo os abriu.
class AjustesDeMentira implements AjustesDoAparelho {
  int aberturas = 0;

  @override
  Future<void> abrirOsDoApp() async => aberturas++;
}

/// O navegador e o e-mail de mentira: guarda o que seria aberto e responde
/// [consegue] (`false` simula "nenhum aplicativo de e-mail configurado").
class AbridorDeMentira implements AbridorDeLinks {
  AbridorDeMentira({this.consegue = true});

  bool consegue;
  final List<Uri> abertos = [];

  @override
  Future<bool> abrir(Uri endereco) async {
    abertos.add(endereco);
    return consegue;
  }
}

/// Um arquivo que a folha de compartilhamento receberia.
class ArquivoCompartilhado {
  const ArquivoCompartilhado(this.bytes, this.nome, this.mime, this.texto);

  final Uint8List bytes;
  final String nome;
  final String mime;
  final String? texto;
}

/// Folha de compartilhamento de mentira: guarda o que seria compartilhado.
class CompartilhadorDeMentira implements Compartilhador {
  final List<ArquivoCompartilhado> enviados = [];
  Object? erro;

  @override
  Future<void> arquivo({
    required Uint8List bytes,
    required String nome,
    required String mime,
    String? texto,
  }) async {
    if (erro != null) throw erro!;
    enviados.add(ArquivoCompartilhado(bytes, nome, mime, texto));
  }
}

/// O GPS e a permissão de localização de mentira.
///
/// [permissao] é o que o aparelho concede hoje; [aoPedir], se informado, é o que
/// passa a valer depois que o sistema mostrar o pedido (a pessoa aceitou ou
/// recusou). [emitir] faz o GPS "ler" uma posição.
class LocalizacaoDeMentira implements Localizacao {
  LocalizacaoDeMentira({
    this.permissao = EstadoDaPermissao.concedida,
    this.aoPedir,
  });

  EstadoDaPermissao permissao;
  EstadoDaPermissao? aoPedir;

  /// Quantas vezes o sistema foi chamado para perguntar à pessoa.
  int pedidos = 0;

  /// Quantas vezes alguém começou a escutar o GPS, e quantas parou.
  int escutas = 0;
  int cancelamentos = 0;

  /// Os ajustes que o aplicativo abriu.
  final List<EstadoDaPermissao> ajustesAbertos = [];

  StreamController<PosicaoDoAparelho>? _atual;

  /// O GPS está sendo escutado agora.
  bool get escutando => _atual != null && _atual!.hasListener;

  @override
  Future<EstadoDaPermissao> estado() async => permissao;

  @override
  Future<EstadoDaPermissao> pedir() async {
    if (permissao == EstadoDaPermissao.negada && aoPedir != null) {
      pedidos++;
      permissao = aoPedir!;
    }
    return permissao;
  }

  @override
  Stream<PosicaoDoAparelho> acompanhar() {
    final c = _atual = StreamController<PosicaoDoAparelho>(
      onListen: () => escutas++,
      onCancel: () => cancelamentos++,
    );
    return c.stream;
  }

  @override
  Future<void> abrirAjustes(EstadoDaPermissao estado) async =>
      ajustesAbertos.add(estado);

  /// O GPS leu uma posição.
  void emitir(
    double latitude,
    double longitude,
    DateTime quando, {
    double? precisaoM,
  }) {
    _atual?.add(
      PosicaoDoAparelho(
        latitude: latitude,
        longitude: longitude,
        registradaEm: quando,
        precisaoM: precisaoM,
      ),
    );
  }

  /// O GPS falhou (permissão retirada, localização desligada).
  void falhar(Object erro) => _atual?.addError(erro);
}
