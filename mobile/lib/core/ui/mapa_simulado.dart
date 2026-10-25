import 'package:flutter/material.dart';

/// Um mapa desenhado à mão (ruas, parques, rio), nos dois temas.
///
/// Serve de fundo da boas-vindas e do mapa de ofertas **enquanto não há chave
/// do Google Maps** (decisão #91: o João cria a conta de faturamento), e nos
/// testes, que não podem abrir mapa de verdade. Os pinos que o mapa mostra
/// ficam em coordenadas de tela, como no desenho; quando o Google Maps entrar,
/// este widget fica só como reserva sem chave.
///
/// Desenha numa área de 390 × 844 e escala para o tamanho recebido, como o
/// símbolo `#mapios` da página de protótipo.
class MapaSimulado extends StatelessWidget {
  const MapaSimulado({super.key});

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _MapaPainter(escuro),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _MapaPainter extends CustomPainter {
  _MapaPainter(this.escuro);

  final bool escuro;

  static const double _w = 390;
  static const double _h = 844;

  Color get _terra =>
      escuro ? const Color(0xFF26262A) : const Color(0xFFF0EDE6);
  Color get _parque =>
      escuro ? const Color(0xFF23392A) : const Color(0xFFCFE6C5);
  Color get _agua => escuro ? const Color(0xFF1D3850) : const Color(0xFFAFD3EE);
  Color get _contorno =>
      escuro ? const Color(0xFF141416) : const Color(0xFFD9D4C9);
  Color get _rua => escuro ? const Color(0xFF3E3E44) : const Color(0xFFFFFFFF);
  Color get _viaContorno =>
      escuro ? const Color(0xFF53431B) : const Color(0xFFE0B54A);
  Color get _via => escuro ? const Color(0xFF7C6531) : const Color(0xFFF8D77C);
  Color get _rotulo => escuro
      ? const Color.fromRGBO(235, 235, 245, 0.45)
      : const Color.fromRGBO(60, 60, 67, 0.5);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Cobre a área toda mantendo a proporção do desenho (corte nas bordas).
    final escala = size.width / _w > size.height / _h
        ? size.width / _w
        : size.height / _h;
    canvas.translate(
      (size.width - _w * escala) / 2,
      (size.height - _h * escala) / 2,
    );
    canvas.scale(escala);
    canvas.clipRect(const Rect.fromLTWH(0, 0, _w, _h));

    canvas.drawRect(const Rect.fromLTWH(0, 0, _w, _h), Paint()..color = _terra);

    // Parques.
    final parque = Paint()..color = _parque;
    for (final r in const [
      Rect.fromLTWH(24, 70, 120, 90),
      Rect.fromLTWH(250, 330, 150, 110),
      Rect.fromLTWH(-20, 520, 130, 100),
      Rect.fromLTWH(280, 640, 120, 120),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(16)),
        parque,
      );
    }

    // Rio.
    final rio = Path()
      ..moveTo(-10, 360)
      ..cubicTo(80, 330, 120, 420, 210, 400)
      ..cubicTo(300, 380, 330, 300, 410, 320);
    canvas.drawPath(
      rio,
      Paint()
        ..color = _agua
        ..style = PaintingStyle.stroke
        ..strokeWidth = 34
        ..strokeCap = StrokeCap.round,
    );

    // Ruas: grade irregular, com contorno por baixo.
    final ruas = <List<Offset>>[
      for (var x = 20.0; x < _w; x += 62)
        [Offset(x, -10), Offset(x + 14, _h + 10)],
      for (var y = 40.0; y < _h; y += 70)
        [Offset(-10, y), Offset(_w + 10, y - 12)],
      [const Offset(-10, 100), const Offset(_w + 10, 210)],
      [const Offset(60, _h + 10), const Offset(330, -10)],
    ];
    final contornoRua = Paint()
      ..color = _contorno
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final miolo = Paint()
      ..color = _rua
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    for (final r in ruas) {
      canvas.drawLine(r.first, r.last, contornoRua);
    }
    for (final r in ruas) {
      canvas.drawLine(r.first, r.last, miolo);
    }

    // Via expressa.
    final via = Path()
      ..moveTo(-10, 560)
      ..cubicTo(120, 520, 220, 600, 410, 500);
    canvas.drawPath(
      via,
      Paint()
        ..color = _viaContorno
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      via,
      Paint()
        ..color = _via
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );

    // Rótulos de bairros.
    void rotulo(String texto, double x, double y) {
      final tp = TextPainter(
        text: TextSpan(
          text: texto,
          style: TextStyle(
            fontFamily: 'Inter',
            color: _rotulo,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x, y));
    }

    rotulo('CENTRO', 150, 250);
    rotulo('CAMBUÍ', 40, 440);
    rotulo('TAQUARAL', 270, 590);
    rotulo('BOSQUE', 130, 700);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MapaPainter old) => old.escuro != escuro;
}
