import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema.dart';

/// Marca de CanchaYa: un pin de ubicación con una cancha dentro y la pelota en el círculo central.
/// "Tu cancha, aquí y ya". [progreso] (0..1) dibuja la marca: el pin aparece, las líneas se trazan y cae la pelota.
class LogoMarca extends StatelessWidget {
  const LogoMarca({super.key, this.tam = 40, this.progreso = 1, this.pelota = true, this.claro = false});
  final double tam;
  final double progreso;
  final bool pelota;

  /// Versión clara (pin blanco y líneas verdes) para fondos verdes.
  final bool claro;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tam, height: tam * 1.18,
        child: CustomPaint(painter: _PinPainter(progreso.clamp(0, 1), pelota, claro)),
      );
}

class _PinPainter extends CustomPainter {
  _PinPainter(this.t, this.pelota, this.claro);
  final double t;
  final bool pelota, claro;

  static double _tramo(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final centro = Offset(w / 2, w / 2);
    final r = w * .46;

    // 1) El pin crece desde la punta (0 → .45)
    final pop = Curves.easeOutBack.transform(_tramo(t, 0, .45));
    if (pop <= 0) return;
    c.save();
    final punta = Offset(w / 2, s.height);
    c.translate(punta.dx, punta.dy);
    c.scale(pop);
    c.translate(-punta.dx, -punta.dy);

    final pin = _pin(centro, r, punta);
    final sombra = Paint()..color = Colors.black.withValues(alpha: .18)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    c.drawPath(pin.shift(Offset(0, w * .03)), sombra);
    c.drawPath(
      pin,
      Paint()
        ..shader = (claro
                ? const LinearGradient(colors: [Colors.white, Color(0xFFE9F5EC)])
                : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF22A355), Cy.verdeOsc]))
            .createShader(Offset.zero & s),
    );

    // 2) Las líneas de la cancha se trazan (.3 → .85)
    final lineas = Paint()
      ..color = claro ? Cy.verde : Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * .045)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final campo = Rect.fromCenter(center: centro, width: w * .5, height: w * .34);
    final trazo = Path()
      ..addRRect(RRect.fromRectAndRadius(campo, Radius.circular(w * .04)))
      ..moveTo(centro.dx, campo.top)
      ..lineTo(centro.dx, campo.bottom)
      ..addOval(Rect.fromCircle(center: centro, radius: w * .085));
    final avance = Curves.easeInOutCubic.transform(_tramo(t, .3, .85));
    for (final m in trazo.computeMetrics()) {
      c.drawPath(m.extractPath(0, m.length * avance), lineas);
    }

    // 3) La pelota cae en el centro (.7 → 1)
    if (pelota) {
      final b = Curves.elasticOut.transform(_tramo(t, .7, 1));
      if (b > 0) {
        c.drawCircle(centro, w * .055 * b, Paint()..color = Cy.lima);
      }
    }
    c.restore();
  }

  /// Gota del pin: círculo + dos tangentes hasta la punta.
  static Path _pin(Offset centro, double r, Offset punta) {
    final d = (punta - centro).distance;
    final alfa = math.acos(r / d);
    final fi = math.atan2(punta.dy - centro.dy, punta.dx - centro.dx); // hacia abajo
    final rect = Rect.fromCircle(center: centro, radius: r);
    return Path()
      ..moveTo(punta.dx, punta.dy)
      ..lineTo(centro.dx + r * math.cos(fi + alfa), centro.dy + r * math.sin(fi + alfa))
      ..arcTo(rect, fi + alfa, 2 * math.pi - 2 * alfa, false)
      ..close();
  }

  @override
  bool shouldRepaint(_PinPainter o) => o.t != t || o.claro != claro || o.pelota != pelota;
}

/// "Cancha" + "Ya" con el acento de la marca.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.tam = 26, this.claro = true});
  final double tam;
  final bool claro;
  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: 'Cancha', style: titulo(tam, color: claro ? Colors.white : Cy.tinta)),
          TextSpan(text: 'Ya', style: titulo(tam, color: claro ? Cy.lima : Cy.verde)),
        ]),
      );
}

/// Logo + nombre, para encabezados.
class MarcaHorizontal extends StatelessWidget {
  const MarcaHorizontal({super.key, this.tam = 30, this.claro = true});
  final double tam;
  final bool claro;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        LogoMarca(tam: tam * 1.05),
        SizedBox(width: tam * .35),
        Wordmark(tam: tam, claro: claro),
      ]);
}

/// La marca se dibuja sola al aparecer (pin, líneas y pelota).
class LogoAnimado extends StatefulWidget {
  const LogoAnimado({super.key, this.tam = 48, this.retraso = Duration.zero});
  final double tam;
  final Duration retraso;
  @override
  State<LogoAnimado> createState() => _LogoAnimadoState();
}

class _LogoAnimadoState extends State<LogoAnimado> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.retraso, () { if (mounted) _c.forward(); });
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return LogoMarca(tam: widget.tam);
    return AnimatedBuilder(animation: _c, builder: (_, _) => LogoMarca(tam: widget.tam, progreso: _c.value));
  }
}
