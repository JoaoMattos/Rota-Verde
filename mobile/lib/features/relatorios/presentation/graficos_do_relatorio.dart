import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/j_palette.dart';
import '../data/resumo.dart';

/// Os quilos recolhidos por semana (ou por mês), em colunas (tela 9.1).
///
/// A coluna mais alta leva a cor cheia; as outras, a cor suave. Cada coluna com
/// peso diz o valor em cima, e o texto de acessibilidade lista todas, porque
/// um gráfico desenhado não é lido por quem usa leitor de tela.
class ColunasDeQuilos extends StatelessWidget {
  const ColunasDeQuilos({
    super.key,
    required this.barras,
    required this.rotulo,
  });

  final List<BarraDoGrafico> barras;
  final String rotulo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final lista = barras.map((b) => '${b.rotulo} ${pesoBr(b.kg)}').join(', ');
    return Semantics(
      label: '$rotulo: $lista',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 150,
        width: double.infinity,
        child: CustomPaint(
          painter: _ColunasPainter(
            barras: barras,
            cheia: p.tint,
            suave: p.tint.withValues(alpha: 0.38),
            grade: p.sep,
            texto: p.fg2,
            valor: p.fg,
          ),
        ),
      ),
    );
  }
}

/// O teto do eixo: 1, 2 ou 5 vezes uma potência de dez, o primeiro que cobre.
double tetoDoEixo(double maior) {
  if (maior <= 0) return 1;
  var base = 1.0;
  while (base * 10 < maior) {
    base *= 10;
  }
  for (final passo in const [1, 2, 5, 10]) {
    if (base * passo >= maior) return base * passo;
  }
  return base * 10;
}

String _rotuloDoEixo(double kg) {
  if (kg == 0) return '0';
  return pesoBr(kg).replaceFirst(',0 t', ' t');
}

class _ColunasPainter extends CustomPainter {
  _ColunasPainter({
    required this.barras,
    required this.cheia,
    required this.suave,
    required this.grade,
    required this.texto,
    required this.valor,
  });

  final List<BarraDoGrafico> barras;
  final Color cheia;
  final Color suave;
  final Color grade;
  final Color texto;
  final Color valor;

  TextPainter _texto(
    String t,
    Color cor, {
    double tamanho = 11,
    int peso = 500,
  }) {
    return TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontFamily: AppTypography.family,
          fontSize: tamanho,
          color: cor,
          fontVariations: [FontVariation('wght', peso.toDouble())],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (barras.isEmpty) return;
    const rodape = 20.0;
    const topo = 22.0;
    const esquerda = 40.0;
    final base = size.height - rodape;
    final area = base - topo;
    final maior = barras
        .map((b) => b.kg)
        .fold<double>(0, (a, b) => b > a ? b : a);
    final teto = tetoDoEixo(maior);

    final linha = Paint()
      ..color = grade
      ..strokeWidth = 1;
    for (final fracao in const [0.0, 0.5, 1.0]) {
      final y = base - area * fracao;
      canvas.drawLine(Offset(esquerda, y), Offset(size.width, y), linha);
      final t = _texto(_rotuloDoEixo(teto * fracao), texto);
      t.paint(canvas, Offset(esquerda - 6 - t.width, y - t.height / 2));
    }

    final largura = (size.width - esquerda) / barras.length;
    final colunaLargura = (largura * 0.5).clamp(12.0, 34.0);
    for (var i = 0; i < barras.length; i++) {
      final b = barras[i];
      final centro = esquerda + largura * i + largura / 2;
      final altura = teto <= 0 ? 0.0 : area * (b.kg / teto);
      if (b.kg > 0) {
        final topoDaColuna = base - altura.clamp(2.0, area);
        final r = RRect.fromRectAndCorners(
          Rect.fromLTRB(
            centro - colunaLargura / 2,
            topoDaColuna,
            centro + colunaLargura / 2,
            base,
          ),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        canvas.drawRRect(r, Paint()..color = b.kg == maior ? cheia : suave);
        final v = _texto(pesoBr(b.kg), valor, peso: 600);
        v.paint(
          canvas,
          Offset(centro - v.width / 2, topoDaColuna - v.height - 3),
        );
      }
      final r = _texto(b.rotulo, texto);
      r.paint(canvas, Offset(centro - r.width / 2, base + 5));
    }
  }

  @override
  bool shouldRepaint(_ColunasPainter old) =>
      old.barras != barras ||
      old.cheia != cheia ||
      old.grade != grade ||
      old.texto != texto;
}

/// O volume por material, em barras na horizontal (tela 9.1).
class BarrasPorMaterial extends StatelessWidget {
  const BarrasPorMaterial({super.key, required this.materiais});

  final List<VolumePorMaterial> materiais;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final maior = materiais.fold<double>(0, (a, m) => m.kg > a ? m.kg : a);
    return Column(
      children: [
        for (var i = 0; i < materiais.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
            child: Semantics(
              label:
                  '${materiais[i].nome}: ${pesoBr(materiais[i].kg, casas: 2)}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          materiais[i].nome,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyMedium.copyWith(color: p.fg),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        pesoBr(materiais[i].kg, casas: 2),
                        style: AppTypography.bodyMedium.copyWith(
                          color: p.fg2,
                          fontVariations: const [FontVariation('wght', 600)],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 8,
                      color: p.fill,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: maior <= 0
                            ? 0
                            : (materiais[i].kg / maior).clamp(0.02, 1.0),
                        child: Container(color: p.tint),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
