import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/format/brl.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/j_palette.dart';
import '../../data/dados.dart';
import '../../data/financeiro.dart';
import '../../data/torre.dart';

/// Uma linha que acompanha uma série (requisições por minuto, pedidos por
/// hora). O texto de acessibilidade diz o total e o último valor: o desenho é
/// só um reforço.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.valores,
    required this.cor,
    required this.rotulo,
  });

  final List<double> valores;
  final Color cor;
  final String rotulo;

  @override
  Widget build(BuildContext context) {
    final soma = SeriesDaTorre.soma(valores);
    return Semantics(
      label:
          '$rotulo. Total ${numeroBr(soma)}'
          '${valores.isEmpty ? '' : ', último valor ${numeroBr(valores.last)}'}.',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 44,
        width: double.infinity,
        child: CustomPaint(
          painter: _SparklinePainter(valores, cor, context.j.fill),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.valores, this.cor, this.base);

  final List<double> valores;
  final Color cor;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final linhaBase = Paint()
      ..color = base
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      linhaBase,
    );
    if (valores.length < 2) return;
    final maximo = math.max(valores.reduce(math.max), 1.0);
    final passo = size.width / (valores.length - 1);
    const folga = 4.0;
    final util = size.height - folga * 2;
    Offset ponto(int i) =>
        Offset(i * passo, folga + util - (valores[i] / maximo) * util);
    final caminho = Path()..moveTo(ponto(0).dx, ponto(0).dy);
    for (var i = 1; i < valores.length; i++) {
      caminho.lineTo(ponto(i).dx, ponto(i).dy);
    }
    final area = Path.from(caminho)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = cor.withValues(alpha: 0.14));
    canvas.drawPath(
      caminho,
      Paint()
        ..color = cor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.valores != valores || old.cor != cor || old.base != base;
}

/// As últimas 24 horas em colunas; a parte vermelha de cada coluna é o que deu
/// erro (ou falha de segurança). O último ponto é a hora corrente, ainda
/// incompleta, e fica mais claro.
class HistogramaPorHora extends StatelessWidget {
  const HistogramaPorHora({
    super.key,
    required this.total,
    required this.destaque,
    required this.horas,
    required this.cor,
    required this.rotulo,
  });

  final List<double> total;
  final List<double> destaque;
  final List<DateTime> horas;
  final Color cor;
  final String rotulo;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final soma = SeriesDaTorre.soma(total);
    final somaDestaque = SeriesDaTorre.soma(destaque);
    return Semantics(
      label:
          '$rotulo. ${numeroBr(soma)} no total, ${numeroBr(somaDestaque)} '
          'em destaque.',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 104,
        width: double.infinity,
        child: CustomPaint(
          painter: _HistogramaPainter(
            total: total,
            destaque: destaque,
            horas: horas,
            cor: cor,
            corDestaque: p.bad,
            eixo: p.sep,
            texto: p.fg2,
          ),
        ),
      ),
    );
  }
}

class _HistogramaPainter extends CustomPainter {
  _HistogramaPainter({
    required this.total,
    required this.destaque,
    required this.horas,
    required this.cor,
    required this.corDestaque,
    required this.eixo,
    required this.texto,
  });

  final List<double> total;
  final List<double> destaque;
  final List<DateTime> horas;
  final Color cor;
  final Color corDestaque;
  final Color eixo;
  final Color texto;

  @override
  void paint(Canvas canvas, Size size) {
    const alturaDoRotulo = 16.0;
    final base = size.height - alturaDoRotulo;
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = eixo
        ..strokeWidth = 1,
    );
    if (total.isEmpty) return;
    final maximo = math.max(total.reduce(math.max), 1.0);
    final passo = size.width / total.length;
    final largura = passo * 0.68;
    final utilAltura = base - 4;
    for (var i = 0; i < total.length; i++) {
      final x = i * passo + (passo - largura) / 2;
      final h = total[i] / maximo * utilAltura;
      final ultimo = i == total.length - 1;
      if (h > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, base - h, largura, h),
            const Radius.circular(2),
          ),
          Paint()..color = ultimo ? cor.withValues(alpha: 0.55) : cor,
        );
      }
      final d = i < destaque.length ? destaque[i] : 0.0;
      if (d > 0) {
        final hd = math.min(h, d / maximo * utilAltura);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, base - h, largura, math.max(hd, 3)),
            const Radius.circular(2),
          ),
          Paint()..color = corDestaque,
        );
      }
      final precisaRotulo = i % 6 == 0 || ultimo;
      if (precisaRotulo && i < horas.length) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${horas[i].toLocal().hour.toString().padLeft(2, '0')}h',
            style: AppTypography.bodySmall.copyWith(
              color: texto,
              fontSize: 10,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final cx = x + largura / 2;
        final dx = (cx - tp.width / 2).clamp(0.0, size.width - tp.width);
        tp.paint(canvas, Offset(dx, base + 4));
      }
    }
  }

  @override
  bool shouldRepaint(_HistogramaPainter old) =>
      old.total != total ||
      old.destaque != destaque ||
      old.cor != cor ||
      old.corDestaque != corDestaque ||
      old.eixo != eixo ||
      old.texto != texto;
}

/// A receita da plataforma por faixa do período, empilhada por origem da
/// comissão (comprador, vendedor, transporte).
class ReceitaEmpilhada extends StatelessWidget {
  const ReceitaEmpilhada({
    super.key,
    required this.serie,
    required this.periodo,
    required this.maior,
  });

  final List<FaixaDeReceita> serie;
  final PeriodoDoDinheiro periodo;
  final double maior;

  /// As três cores, na ordem comprador, vendedor, transporte.
  static List<Color> coresDe(JPalette p) => [p.tint, p.blue, p.warn];

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    final total = serie.fold<double>(0, (s, f) => s + f.total);
    return Semantics(
      label:
          'Receita da plataforma por faixa do período, empilhada por origem '
          'da comissão. Total ${reais(total)}.',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 190,
        width: double.infinity,
        child: CustomPaint(
          painter: _ReceitaPainter(
            serie: serie,
            periodo: periodo,
            maior: maior,
            cores: coresDe(p),
            eixo: p.sep,
            texto: p.fg2,
            valor: p.fg,
          ),
        ),
      ),
    );
  }
}

class _ReceitaPainter extends CustomPainter {
  _ReceitaPainter({
    required this.serie,
    required this.periodo,
    required this.maior,
    required this.cores,
    required this.eixo,
    required this.texto,
    required this.valor,
  });

  final List<FaixaDeReceita> serie;
  final PeriodoDoDinheiro periodo;
  final double maior;
  final List<Color> cores;
  final Color eixo;
  final Color texto;
  final Color valor;

  TextPainter _texto(String t, Color cor, double tamanho) => TextPainter(
    text: TextSpan(
      text: t,
      style: AppTypography.bodySmall.copyWith(
        color: cor,
        fontSize: tamanho,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const rotulo = 18.0;
    const topo = 16.0;
    final base = size.height - rotulo;
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = eixo
        ..strokeWidth = 1,
    );
    if (serie.isEmpty) return;
    final passo = size.width / serie.length;
    final largura = math.min(40.0, passo * 0.66);
    final util = base - topo;
    final comNumero = serie.length <= 12;
    final cadaRotulo = (serie.length / 6).ceil();
    for (var i = 0; i < serie.length; i++) {
      final f = serie[i];
      final x = i * passo + (passo - largura) / 2;
      var y = base;
      final partes = [f.comprador, f.vendedor, f.transporte];
      for (var k = 0; k < partes.length; k++) {
        final h = partes[k] / maior * util;
        if (h <= 0) continue;
        canvas.drawRect(
          Rect.fromLTWH(x, y - h, largura, h),
          Paint()..color = cores[k],
        );
        y -= h;
      }
      if (comNumero && f.total > 0) {
        final tp = _texto(inteiroBr(f.total.round()), valor, 10.5);
        tp.paint(
          canvas,
          Offset(
            (x + largura / 2 - tp.width / 2).clamp(0.0, size.width - tp.width),
            math.max(y - tp.height - 3, 0),
          ),
        );
      }
      if (i % cadaRotulo == 0 || i == serie.length - 1) {
        final inicio = f.inicio;
        final tp = _texto(
          inicio == null ? '' : periodo.rotuloDaFaixa(inicio),
          texto,
          10,
        );
        tp.paint(
          canvas,
          Offset(
            (x + largura / 2 - tp.width / 2).clamp(0.0, size.width - tp.width),
            base + 5,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ReceitaPainter old) =>
      old.serie != serie ||
      old.maior != maior ||
      old.periodo != periodo ||
      old.cores != cores ||
      old.eixo != eixo ||
      old.texto != texto ||
      old.valor != valor;
}

/// As coletas vivas como pontos, na posição relativa em que estão. Não há mapa
/// de fundo (isso depende da chave de mapas, pendência #91): o desenho mostra a
/// distribuição, e a legenda e o texto de acessibilidade dão os números.
class DispersaoDoMapa extends StatelessWidget {
  const DispersaoDoMapa({
    super.key,
    required this.pontos,
    required this.cores,
    this.altura = 230,
  });

  final List<PontoDoMapa> pontos;

  /// A cor de cada status.
  final Map<String, Color> cores;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final p = context.j;
    return Semantics(
      label: pontos.isEmpty
          ? 'Nenhuma coleta viva com coordenada no momento.'
          : 'Mapa esquemático com ${pontos.length} coletas vivas.',
      image: true,
      excludeSemantics: true,
      child: Container(
        height: altura,
        width: double.infinity,
        decoration: BoxDecoration(
          color: p.fill,
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: _DispersaoPainter(
            pontos: pontos,
            cores: cores,
            grade: p.sep,
            contorno: p.card,
          ),
          child: pontos.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Nenhuma coleta viva com coordenada no momento.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodySmall.copyWith(color: p.fg2),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _DispersaoPainter extends CustomPainter {
  _DispersaoPainter({
    required this.pontos,
    required this.cores,
    required this.grade,
    required this.contorno,
  });

  final List<PontoDoMapa> pontos;
  final Map<String, Color> cores;
  final Color grade;
  final Color contorno;

  @override
  void paint(Canvas canvas, Size size) {
    final linha = Paint()
      ..color = grade
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      final y = size.height * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linha);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linha);
    }
    if (pontos.isEmpty) return;
    var minLat = pontos.first.lat!;
    var maxLat = minLat;
    var minLng = pontos.first.lng!;
    var maxLng = minLng;
    for (final p in pontos) {
      minLat = math.min(minLat, p.lat!);
      maxLat = math.max(maxLat, p.lat!);
      minLng = math.min(minLng, p.lng!);
      maxLng = math.max(maxLng, p.lng!);
    }
    // Um grau de longitude é mais curto longe da linha do Equador.
    final escalaLng = math.cos((minLat + maxLat) / 2 * math.pi / 180).abs();
    final largura = math.max((maxLng - minLng) * escalaLng, 0.02);
    final altura = math.max(maxLat - minLat, 0.02);
    const folga = 22.0;
    final util = Size(size.width - folga * 2, size.height - folga * 2);
    final escala = math.min(util.width / largura, util.height / altura);
    final deslocX = (util.width - largura * escala) / 2;
    final deslocY = (util.height - altura * escala) / 2;
    // Os que estão em trânsito por último, para ficarem por cima.
    final ordem = [...pontos]
      ..sort(
        (a, b) => (a.status == 'em_transito' ? 1 : 0).compareTo(
          b.status == 'em_transito' ? 1 : 0,
        ),
      );
    for (final p in ordem) {
      final x = folga + deslocX + (p.lng! - minLng) * escalaLng * escala;
      final y = folga + deslocY + (maxLat - p.lat!) * escala;
      final raio = p.status == 'em_transito' ? 7.0 : 5.0;
      canvas.drawCircle(Offset(x, y), raio + 1.5, Paint()..color = contorno);
      canvas.drawCircle(
        Offset(x, y),
        raio,
        Paint()..color = cores[p.status] ?? Colors.grey,
      );
    }
  }

  @override
  bool shouldRepaint(_DispersaoPainter old) =>
      old.pontos != pontos ||
      old.cores != cores ||
      old.grade != grade ||
      old.contorno != contorno;
}
