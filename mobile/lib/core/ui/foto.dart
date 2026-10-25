import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_typography.dart';

/// Foto de um anúncio. O servidor guarda a foto como texto: pode vir como
/// `data:image/...;base64,...` (o que a web grava) ou como endereço `https`.
/// Qualquer outra coisa, ou imagem quebrada, cai no placeholder (o degradê
/// verde com listras do desenho), nunca num erro vermelho.
class FotoDaOferta extends StatelessWidget {
  const FotoDaOferta({
    super.key,
    this.fonte,
    this.altura = 138,
    this.indice,
    this.total,
    this.raio = 18,
  });

  /// Texto da foto como veio do servidor; `null` mostra o placeholder.
  final String? fonte;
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
    Widget placeholder() => const _Placeholder();
    final imagem = bytes != null
        ? Image.memory(
            bytes,
            fit: BoxFit.cover,
            width: double.infinity,
            height: altura,
            errorBuilder: (_, _, _) => placeholder(),
          )
        : rede
        ? Image.network(
            f,
            fit: BoxFit.cover,
            width: double.infinity,
            height: altura,
            errorBuilder: (_, _, _) => placeholder(),
          )
        : placeholder();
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
