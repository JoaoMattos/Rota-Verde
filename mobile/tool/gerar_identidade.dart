// Gera o ícone, a tela de abertura e as imagens das lojas do Rota Verde.
//
// Não é um teste do aplicativo: é uma ferramenta que usa o motor de desenho do
// Flutter para escrever os PNGs, sem depender de programa de imagem nem de
// pacote extra. Roda assim, na pasta `mobile/`:
//
//   GERAR_IDENTIDADE=1 flutter test tool/gerar_identidade.dart
//
// (no PowerShell: `$env:GERAR_IDENTIDADE='1'; flutter test tool/gerar_identidade.dart`)
//
// Sem a variável de ambiente nada é escrito, para ninguém sobrescrever os
// arquivos por acidente. O desenho é uma folha na diagonal com uma nervura, em
// verde da marca (`JPalette.tint`, #0E7A44); mudar a marca é mudar as cores e a
// função [folha] aqui e rodar de novo.
//
// Escreve em:
//   android/app/src/main/res/mipmap-*/ic_launcher.png      (ícone antigo)
//   android/app/src/main/res/drawable-nodpi/ic_launcher_foreground.png
//   android/app/src/main/res/drawable-nodpi/ic_launcher_monochrome.png
//   ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png    (sem transparência)
//   ios/Runner/Assets.xcassets/LaunchImage.imageset/*.png
//   store/icone-512.png, store/grafico-de-recursos-1024x500.png
//
// Com `CAPTURAS_PRONTAS=<pasta>` ele também passa as capturas de tela gravadas por
// `test/capturas` para `store/capturas/<loja>/` sem canal alfa (ver o README de
// `docs/lojas`, "Refazer as capturas").
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/fontes.dart';

const _verde = Color(0xFF0E7A44);
const _verdeClaro = Color(0xFF12934F);
const _verdeEscuro = Color(0xFF0A5C32);

/// Desenha a folha centrada num quadrado de lado [lado]. [escala] é a fração do
/// lado que a folha ocupa (sem o cabo).
void _folha(
  Canvas c,
  double lado, {
  required Color cor,
  required Color nervura,
  double escala = 0.46,
  bool furar = false,
}) {
  final l = lado * escala;
  c.save();
  c.translate(lado / 2, lado / 2);
  final a = Offset(-0.5 * l, 0.5 * l);
  final b = Offset(0.5 * l, -0.5 * l);
  final folha = Path()
    ..moveTo(a.dx, a.dy)
    ..quadraticBezierTo(-0.5 * l, -0.5 * l, b.dx, b.dy)
    ..quadraticBezierTo(0.5 * l, 0.5 * l, a.dx, a.dy)
    ..close();
  final tinta = Paint()
    ..color = cor
    ..isAntiAlias = true;
  c.drawPath(folha, tinta);

  // O cabo, saindo da ponta de baixo.
  final cabo = Paint()
    ..color = cor
    ..strokeWidth = 0.075 * l
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  c.drawLine(a, Offset(-0.66 * l, 0.66 * l), cabo);

  // A nervura central e duas laterais.
  // Com [furar], a nervura apaga a folha (ícone de uma cor só: o furo deixa o
  // fundo aparecer).
  final veia = Paint()
    ..color = nervura
    ..blendMode = furar ? BlendMode.clear : BlendMode.srcOver
    ..strokeWidth = 0.055 * l
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  Offset ao(double t) => Offset.lerp(a, b, t)!;
  c.drawLine(a + const Offset(0.02, -0.02) * l, ao(0.82), veia);
  // As laterais saem para a frente (para a ponta de cima), uma de cada lado,
  // como numa folha de verdade: cruzando a nervura virariam um "X".
  for (final t in [0.3, 0.52]) {
    final p = ao(t);
    c.drawLine(p, p + Offset(0, -0.17 * l), veia);
    c.drawLine(p, p + Offset(0.17 * l, 0), veia);
  }
  c.restore();
}

void _fundo(Canvas c, double w, double h, {double raio = 0}) {
  final r = Rect.fromLTWH(0, 0, w, h);
  final paint = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [
      _verdeClaro,
      _verdeEscuro,
    ]);
  if (raio == 0) {
    c.drawRect(r, paint);
  } else {
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(raio)), paint);
  }
}

Future<Uint8List> _png(int w, int h, void Function(Canvas c) desenhar) async {
  final gravador = ui.PictureRecorder();
  final c = Canvas(gravador, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  desenhar(c);
  final imagem = await gravador.endRecording().toImage(w, h);
  final dados = await imagem.toByteData(format: ui.ImageByteFormat.png);
  return dados!.buffer.asUint8List();
}

/// A tabela do CRC-32 que o PNG usa em cada bloco.
final List<int> _tabelaCrc = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _tabelaCrc[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// PNG de 8 bits, RGB, **sem canal alfa**. A App Store recusa o ícone com canal
/// alfa mesmo quando todos os pontos são opacos, e o `toImage` do Flutter só
/// escreve RGBA; por isso o ícone do iOS é codificado aqui, à mão.
Future<Uint8List> _pngSemAlfa(
  int w,
  int h,
  void Function(Canvas c) desenhar,
) async {
  final gravador = ui.PictureRecorder();
  final c = Canvas(gravador, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  desenhar(c);
  final imagem = await gravador.endRecording().toImage(w, h);
  return _rgbaParaPngSemAlfa((await imagem.toByteData())!, w, h);
}

/// Codifica pontos RGBA (já opacos) como PNG RGB, sem o canal alfa.
Uint8List _rgbaParaPngSemAlfa(ByteData pontos, int w, int h) {
  final rgba = pontos.buffer.asUint8List(
    pontos.offsetInBytes,
    pontos.lengthInBytes,
  );
  final linhas = BytesBuilder(copy: false);
  for (var y = 0; y < h; y++) {
    linhas.addByte(0); // filtro "nenhum"
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      linhas
        ..addByte(rgba[i])
        ..addByte(rgba[i + 1])
        ..addByte(rgba[i + 2]);
    }
  }

  final saida = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void bloco(String tipo, List<int> dados) {
    final corpo = [...tipo.codeUnits, ...dados];
    saida
      ..add((ByteData(4)..setUint32(0, dados.length)).buffer.asUint8List())
      ..add(corpo)
      ..add((ByteData(4)..setUint32(0, _crc32(corpo))).buffer.asUint8List());
  }

  final cabecalho = ByteData(13)
    ..setUint32(0, w)
    ..setUint32(4, h)
    ..setUint8(8, 8) // 8 bits por canal
    ..setUint8(9, 2); // cor verdadeira, sem alfa
  bloco('IHDR', cabecalho.buffer.asUint8List());
  bloco('IDAT', ZLibCodec(level: 9).encode(linhas.takeBytes()));
  bloco('IEND', const []);
  return saida.takeBytes();
}

Future<void> _gravar(String caminho, Uint8List bytes) async {
  final arquivo = File(caminho);
  await arquivo.parent.create(recursive: true);
  await arquivo.writeAsBytes(bytes);
}

/// As capturas que vão para as lojas, na ordem em que aparecem na ficha:
/// (arquivo gravado por `test/capturas`, nome em `store/capturas/<loja>/`).
const _capturasDasLojas = [
  ('3.1-mapa-claro', '01-mapa'),
  ('4.1-card-preco-fixo-claro', '02-lote-e-preco'),
  ('5.1-minhas-compras-claro', '03-compras'),
  ('7.1-fretes-disponiveis-claro', '04-fretes'),
  ('6.10-minhas-coletas-claro', '05-vender'),
  ('7.7-a-minha-rota-claro', '06-rota'),
  ('posicao_7_9_compartilhando_claro', '07-compartilhar-posicao'),
  ('posicao_5_8_ao_vivo_claro', '08-onde-esta-a-carga'),
  ('8.2-conversa-claro', '09-conversa'),
  ('3.1-mapa-escuro', '10-modo-escuro'),
];

void main() {
  final gerar = Platform.environment['GERAR_IDENTIDADE'] != null;
  final prontas = Platform.environment['CAPTURAS_PRONTAS'];

  // Passa as capturas gravadas por `test/capturas` (RGBA) para `store/capturas`
  // em PNG sem canal alfa, como a App Store e a Google Play pedem. A pasta de
  // [prontas] tem uma subpasta por loja (`ios/`, `android/`). Ver o README de
  // `docs/lojas`.
  testWidgets('grava as capturas das lojas sem canal alfa', (tester) async {
    await tester.runAsync(() async {
      for (final loja in ['ios', 'android']) {
        for (final (arquivo, nome) in _capturasDasLojas) {
          final origem = File('$prontas/$loja/$arquivo.png');
          if (!origem.existsSync()) continue;
          final codec = await ui.instantiateImageCodec(
            await origem.readAsBytes(),
          );
          final imagem = (await codec.getNextFrame()).image;
          final pontos = (await imagem.toByteData())!;
          await _gravar(
            'store/capturas/$loja/$nome.png',
            _rgbaParaPngSemAlfa(pontos, imagem.width, imagem.height),
          );
        }
      }
    });
  }, skip: prontas == null);

  testWidgets('gera o ícone, a abertura e as imagens das lojas', (
    tester,
  ) async {
    await cargarFontes();
    await tester.runAsync(() async {
      const res = 'android/app/src/main/res';

      // Android antigo (anterior ao 8): o ícone inteiro, com cantos
      // arredondados, em cada densidade.
      for (final (pasta, lado) in [
        ('mdpi', 48),
        ('hdpi', 72),
        ('xhdpi', 96),
        ('xxhdpi', 144),
        ('xxxhdpi', 192),
      ]) {
        final bytes = await _png(lado, lado, (c) {
          final s = lado.toDouble();
          _fundo(c, s, s, raio: s * 0.225);
          _folha(c, s, cor: Colors.white, nervura: _verde, escala: 0.52);
        });
        await _gravar('$res/mipmap-$pasta/ic_launcher.png', bytes);
      }

      // Android 8 em diante (ícone adaptativo): a folha sozinha, dentro dos
      // 66% centrais, e a versão de uma cor só para o ícone temático (13+).
      await _gravar(
        '$res/drawable-nodpi/ic_launcher_foreground.png',
        await _png(432, 432, (c) {
          _folha(c, 432, cor: Colors.white, nervura: _verde, escala: 0.46);
        }),
      );
      await _gravar(
        '$res/drawable-nodpi/ic_launcher_monochrome.png',
        await _png(432, 432, (c) {
          _folha(
            c,
            432,
            cor: Colors.black,
            nervura: Colors.black,
            escala: 0.46,
            furar: true,
          );
        }),
      );

      // iOS: todos os tamanhos do conjunto, quadrados e SEM transparência (a
      // App Store recusa ícone com canal alfa; o sistema arredonda).
      const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      for (final (nome, lado) in [
        ('Icon-App-20x20@1x', 20),
        ('Icon-App-20x20@2x', 40),
        ('Icon-App-20x20@3x', 60),
        ('Icon-App-29x29@1x', 29),
        ('Icon-App-29x29@2x', 58),
        ('Icon-App-29x29@3x', 87),
        ('Icon-App-40x40@1x', 40),
        ('Icon-App-40x40@2x', 80),
        ('Icon-App-40x40@3x', 120),
        ('Icon-App-60x60@2x', 120),
        ('Icon-App-60x60@3x', 180),
        ('Icon-App-76x76@1x', 76),
        ('Icon-App-76x76@2x', 152),
        ('Icon-App-83.5x83.5@2x', 167),
        ('Icon-App-1024x1024@1x', 1024),
      ]) {
        final bytes = await _pngSemAlfa(lado, lado, (c) {
          final s = lado.toDouble();
          _fundo(c, s, s);
          _folha(c, s, cor: Colors.white, nervura: _verde, escala: 0.52);
        });
        await _gravar('$ios/$nome.png', bytes);
      }

      // Tela de abertura do iOS: a folha branca (o fundo verde é da tela).
      const abertura = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
      for (final (nome, lado) in [
        ('LaunchImage', 120),
        ('LaunchImage@2x', 240),
        ('LaunchImage@3x', 360),
      ]) {
        final bytes = await _png(lado, lado, (c) {
          _folha(
            c,
            lado.toDouble(),
            cor: Colors.white,
            nervura: _verde,
            escala: 0.8,
          );
        });
        await _gravar('$abertura/$nome.png', bytes);
      }

      // Google Play: ícone 512 × 512 (quadrado inteiro, a loja arredonda) e o
      // gráfico de recursos 1024 × 500.
      await _gravar(
        'store/icone-512.png',
        await _png(512, 512, (c) {
          _fundo(c, 512, 512);
          _folha(c, 512, cor: Colors.white, nervura: _verde, escala: 0.52);
        }),
      );
      await _gravar(
        'store/grafico-de-recursos-1024x500.png',
        await _png(1024, 500, (c) {
          _fundo(c, 1024, 500);
          c.save();
          c.translate(40, 70);
          _folha(c, 360, cor: Colors.white, nervura: _verde, escala: 0.84);
          c.restore();
          void texto(String t, double tam, double peso, double y, double a) {
            final p = TextPainter(
              text: TextSpan(
                text: t,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: tam,
                  color: Colors.white.withValues(alpha: a),
                  fontVariations: [FontVariation('wght', peso)],
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout(maxWidth: 560);
            p.paint(c, Offset(420, y));
          }

          texto('Rota Verde', 92, 800, 150, 1);
          texto('Resíduo vira negócio', 40, 500, 262, 0.92);
        }),
      );
    });
  }, skip: !gerar); // defina GERAR_IDENTIDADE=1 para gerar os arquivos
}
