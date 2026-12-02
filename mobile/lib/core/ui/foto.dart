import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_typography.dart';

/// Foto de um anúncio. O servidor guarda a foto como texto: pode vir como
/// `data:image/...;base64,...` (o que a web grava) ou como endereço `https`
/// (a rota da foto inteira, desde 02/12/2026). Qualquer outra coisa, ou imagem
/// quebrada, cai na [miniatura] e, sem ela, no placeholder (o degradê verde
/// com listras do desenho), nunca num erro vermelho.
class FotoDaOferta extends StatelessWidget {
  const FotoDaOferta({
    super.key,
    this.fonte,
    this.miniatura,
    this.altura = 138,
    this.indice,
    this.total,
    this.raio = 18,
  });

  /// Texto da foto como veio do servidor; `null` mostra o placeholder.
  final String? fonte;

  /// A capa leve (uns 30 KB, já embutida): aparece enquanto a foto inteira
  /// vem pela rede, e fica no lugar dela se a foto não vier.
  final String? miniatura;
  final double altura;

  /// Posição da foto ("1 / 3"); só aparece com [total].
  final int? indice;
  final int? total;
  final double raio;

  static Uint8List? _bytesDe(String fonte) {
    if (!fonte.startsWith('data:image')) return null;
    final virgula = fonte.indexOf(',');
    if (virgula < 0) return null;
    try {
      return base64Decode(fonte.substring(virgula + 1));
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = fonte;
    final bytes = f == null ? null : _bytesDe(f);
    final rede = f != null && f.startsWith('http');
    final m = miniatura;
    final bytesDaMiniatura = m == null ? null : _bytesDe(m);
    // O que fica no lugar da foto: a miniatura, se houver; senão o desenho.
    Widget reserva() => bytesDaMiniatura == null
        ? const _Placeholder()
        : Image.memory(
            bytesDaMiniatura,
            fit: BoxFit.cover,
            width: double.infinity,
            height: altura,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const _Placeholder(),
          );
    final imagem = bytes != null
        ? Image.memory(
            bytes,
            fit: BoxFit.cover,
            width: double.infinity,
            height: altura,
            errorBuilder: (_, _, _) => reserva(),
          )
        : rede
        ? Image.network(
            f,
            fit: BoxFit.cover,
            width: double.infinity,
            height: altura,
            // Até o primeiro quadro chegar, a miniatura segura o lugar.
            frameBuilder: (_, filho, quadro, jaEstava) =>
                quadro == null && !jaEstava ? reserva() : filho,
            errorBuilder: (_, _, _) => reserva(),
          )
        : reserva();
    return ClipRRect(
      borderRadius: BorderRadius.circular(raio),
      child: SizedBox(
        height: altura,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            imagem,
            const Positioned(
              left: 12,
              bottom: 10,
              child: Icon(
                Icons.photo_camera_rounded,
                size: 22,
                color: Colors.white,
                shadows: [Shadow(color: Color(0x66000000), blurRadius: 3)],
              ),
            ),
            if (indice != null && total != null)
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x80000000),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$indice / $total',
                    style: AppTypography.pill.copyWith(color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Uma foto da galeria: o endereço da foto inteira e a capa leve, se houver.
typedef FotoDaGaleria = ({String inteira, String? miniatura});

/// As fotos de um anúncio, uma por página, de deslizar para o lado.
///
/// Cada página carrega a foto INTEIRA pela rede só quando aparece (o
/// `PageView` não monta a página que ninguém vê), com a miniatura por baixo
/// enquanto ela chega — é o que permite à lista do mapa trazer só a miniatura.
class GaleriaDaOferta extends StatelessWidget {
  const GaleriaDaOferta({
    super.key,
    required this.fotos,
    this.altura = 138,
    this.raio = 18,
  });

  final List<FotoDaGaleria> fotos;
  final double altura;
  final double raio;

  // O leitor de tela diz a frase inteira, no lugar do "1 / 3" desenhado.
  Widget _pagina(int i) => Semantics(
    container: true,
    label: 'Foto ${i + 1} de ${fotos.length} do resíduo',
    image: true,
    excludeSemantics: true,
    child: FotoDaOferta(
      fonte: fotos[i].inteira,
      miniatura: fotos[i].miniatura,
      indice: i + 1,
      total: fotos.length,
      altura: altura,
      raio: raio,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (fotos.isEmpty) return FotoDaOferta(altura: altura, raio: raio);
    if (fotos.length == 1) return _pagina(0);
    return SizedBox(
      height: altura,
      child: PageView.builder(
        itemCount: fotos.length,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: _pagina(i),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFB9C4B4), Color(0xFF8D9C89), Color(0xFF66766A)],
      ),
    ),
    child: SizedBox.expand(),
  );
}
