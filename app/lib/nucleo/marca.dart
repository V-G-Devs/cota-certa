import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Símbolo do Cota Certa (três peças: ouro, esmeralda e menta), desenhado a partir do SVG do
/// canvas (viewBox 512). [entrada] de 0 a 1 por peça anima a chegada na A01; 1 = parado.
class MarcaCotaCerta extends StatelessWidget {
  const MarcaCotaCerta({super.key, this.tamanho = 28, this.entrada = const (1, 1, 1), this.checagem = 0});

  final double tamanho;
  final (double, double, double) entrada;

  /// Traço do "certo" sobre o símbolo (0 = escondido, 1 = completo).
  final double checagem;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Cota Certa',
        image: true,
        child: SizedBox.square(
          dimension: tamanho,
          child: CustomPaint(painter: _PintorMarca(entrada, checagem)),
        ),
      );
}

class _PintorMarca extends CustomPainter {
  _PintorMarca(this.entrada, this.checagem);
  final (double, double, double) entrada;
  final double checagem;

  static Path _ouro() => Path()
    ..moveTo(42.33, 188.75)
    ..arcToPoint(const Offset(364.13, 59.83), radius: const Radius.circular(224))
    ..lineTo(194.80, 285.60)
    ..arcToPoint(const Offset(175.20, 288.40), radius: const Radius.circular(14))
    ..close();

  static Path _esmeralda() => Path()
    ..moveTo(270.68, 277.75)
    ..lineTo(368.00, 449.99)
    ..arcToPoint(const Offset(32.05, 251.04), radius: const Radius.circular(224))
    ..lineTo(175.20, 358.40)
    ..arcToPoint(const Offset(214.40, 352.80), radius: const Radius.circular(28), clockwise: false)
    ..close();

  static Path _menta() => Path()
    ..moveTo(409.41, 92.78)
    ..arcToPoint(const Offset(368.00, 449.99), radius: const Radius.circular(224))
    ..lineTo(269.48, 279.35)
    ..close();

  void _peca(Canvas canvas, Path path, Color cor, double t, Offset de, double giro) {
    if (t <= 0) return;
    final falta = 1 - t;
    canvas.save();
    canvas.translate(256 + de.dx * falta, 256 + de.dy * falta);
    canvas.rotate(giro * falta * math.pi / 180);
    final escala = 1 - .1 * falta;
    canvas.scale(escala);
    canvas.translate(-256, -256);
    final opacidade = (t / .55).clamp(0.0, 1.0);
    canvas.drawPath(path, Paint()..color = cor.withValues(alpha: opacidade));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 512);
    _peca(canvas, _ouro(), CoresCotaCerta.ouro, entrada.$1, const Offset(-120, -110), -18);
    _peca(canvas, _esmeralda(), CoresCotaCerta.esmeralda, entrada.$2, const Offset(-70, 140), 14);
    _peca(canvas, _menta(), CoresCotaCerta.menta, entrada.$3, const Offset(150, 30), 16);
    if (checagem > 0 && checagem < 1) {
      final traco = Path()
        ..moveTo(40, 222)
        ..lineTo(192, 322)
        ..lineTo(388, 74);
      final metrica = traco.computeMetrics().first;
      canvas.drawPath(
        metrica.extractPath(0, metrica.length * (checagem / .7).clamp(0.0, 1.0)),
        Paint()
          ..color = CoresCotaCerta.nuvem.withValues(alpha: checagem < .7 ? .95 : .95 * (1 - checagem) / .3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_PintorMarca old) => old.entrada != entrada || old.checagem != checagem;
}

/// "Cota Certa" com "Certa" em destaque (menta no fundo escuro, esmeralda no claro).
class PalavraMarca extends StatelessWidget {
  const PalavraMarca({super.key, this.tamanho = 17, this.escuro = false});
  final double tamanho;
  final bool escuro;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Cota '),
          TextSpan(
            text: 'Certa',
            style: TextStyle(color: escuro ? CoresCotaCerta.menta : CoresCotaCerta.esmeralda),
          ),
        ]),
        style: TextStyle(
          fontFamily: 'ClashDisplay',
          fontWeight: FontWeight.w600,
          fontSize: tamanho,
          height: 1,
          letterSpacing: -.02 * tamanho,
          color: escuro ? CoresCotaCerta.nuvem : CoresCotaCerta.tinta,
        ),
      );
}
