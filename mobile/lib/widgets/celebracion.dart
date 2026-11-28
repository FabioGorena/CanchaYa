import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';

/// Lluvia de papelitos sobre toda la pantalla (para una reserva hecha, un equipo inscrito o un campeón).
/// Se dibuja en el Overlay, no bloquea toques y se quita sola.
void celebrar(BuildContext context, {Offset? desde, List<Color>? colores}) {
  if (MediaQuery.of(context).disableAnimations) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  HapticFeedback.mediumImpact();
  late OverlayEntry entrada;
  entrada = OverlayEntry(builder: (_) => IgnorePointer(
        child: _Papelitos(desde: desde, colores: colores ?? const [Cy.lima, Cy.verde, Colors.white, Color(0xFFF5A524), Color(0xFF2563EB)],
            alTerminar: () => entrada.remove()),
      ));
  overlay.insert(entrada);
}

class _Papelitos extends StatefulWidget {
  const _Papelitos({this.desde, required this.colores, required this.alTerminar});
  final Offset? desde;
  final List<Color> colores;
  final VoidCallback alTerminar;
  @override
  State<_Papelitos> createState() => _PapelitosState();
}

class _Particula {
  _Particula(math.Random r, this.color)
      : angulo = -math.pi / 2 + (r.nextDouble() - .5) * math.pi * 1.1,
        velocidad = 520 + r.nextDouble() * 620,
        giro = (r.nextDouble() - .5) * 14,
        ancho = 6 + r.nextDouble() * 7,
        alto = 4 + r.nextDouble() * 9,
        bamboleo = r.nextDouble() * math.pi * 2,
        redondo = r.nextDouble() < .25;
  final double angulo, velocidad, giro, ancho, alto, bamboleo;
  final bool redondo;
  final Color color;
}

class _PapelitosState extends State<_Papelitos> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
    ..addStatusListener((s) { if (s == AnimationStatus.completed) widget.alTerminar(); })
    ..forward();
  late final List<_Particula> _p = () {
    final r = math.Random();
    return List.generate(110, (i) => _Particula(r, widget.colores[i % widget.colores.length]));
  }();

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(size: Size.infinite, painter: _PintorPapelitos(_p, _c.value, widget.desde)),
      );
}

class _PintorPapelitos extends CustomPainter {
  _PintorPapelitos(this.p, this.t, this.desde);
  final List<_Particula> p;
  final double t;
  final Offset? desde;
  @override
  void paint(Canvas c, Size s) {
    final origen = desde ?? Offset(s.width / 2, s.height * .62);
    final seg = t * 2.4;
    const gravedad = 1150.0;
    final opacidad = t < .75 ? 1.0 : (1 - (t - .75) / .25);
    for (final q in p) {
      // Tiro parabólico con rozamiento: salen rápido hacia arriba y caen bamboleándose
      final freno = 1 - math.exp(-seg * 2.2);
      final x = origen.dx + math.cos(q.angulo) * q.velocidad * freno / 2.2 + math.sin(seg * 5 + q.bamboleo) * 18;
      final y = origen.dy + math.sin(q.angulo) * q.velocidad * freno / 2.2 + .5 * gravedad * seg * seg * .55;
      c.save();
      c.translate(x, y);
      c.rotate(q.giro * seg);
      final paint = Paint()..color = q.color.withValues(alpha: opacidad);
      if (q.redondo) {
        c.drawCircle(Offset.zero, q.ancho / 2.4, paint);
      } else {
        // Se "voltea" en 3D aplastando un eje
        c.scale(1, math.cos(seg * 9 + q.bamboleo).abs() * .8 + .2);
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: q.ancho, height: q.alto), const Radius.circular(1.5)), paint);
      }
      c.restore();
    }
  }
  @override
  bool shouldRepaint(_PintorPapelitos o) => o.t != t;
}

/// Escudo del equipo: forma de escudo en el color del equipo con sus iniciales.
class Escudo extends StatelessWidget {
  const Escudo({super.key, required this.nombre, required this.color, this.tam = 40, this.campeon = false});
  final String nombre;
  final Color color;
  final double tam;
  final bool campeon;
  @override
  Widget build(BuildContext context) {
    final palabras = nombre.replaceAll(RegExp(r'\b(los|las|el|la|de|del|fc|club)\b', caseSensitive: false), ' ').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final ini = (palabras.length >= 2 ? palabras.take(2).map((p) => p[0]).join() : (palabras.isEmpty ? nombre : palabras.first).characters.take(2).toString()).toUpperCase();
    return SizedBox(
      width: tam, height: tam * 1.12,
      child: CustomPaint(
        painter: _PintorEscudo(color, campeon),
        child: Padding(
          padding: EdgeInsets.only(bottom: tam * .16),
          child: Center(child: Text(ini, style: titulo(tam * .36, color: Colors.white))),
        ),
      ),
    );
  }
}

class _PintorEscudo extends CustomPainter {
  _PintorEscudo(this.color, this.campeon);
  final Color color;
  final bool campeon;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final forma = Path()
      ..moveTo(w * .5, 0)
      ..cubicTo(w * .7, h * .08, w * .88, h * .08, w, h * .06)
      ..lineTo(w, h * .45)
      ..cubicTo(w, h * .75, w * .72, h * .9, w * .5, h)
      ..cubicTo(w * .28, h * .9, 0, h * .75, 0, h * .45)
      ..lineTo(0, h * .06)
      ..cubicTo(w * .12, h * .08, w * .3, h * .08, w * .5, 0)
      ..close();
    c.drawShadow(forma, Colors.black, 3, false);
    c.drawPath(forma, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color.lerp(color, Colors.white, .18)!, Color.lerp(color, Colors.black, .22)!]).createShader(Offset.zero & s));
    // Franja diagonal y borde: que parezca escudo y no un círculo cualquiera
    c.save();
    c.clipPath(forma);
    c.drawPath(Path()..moveTo(w * .62, 0)..lineTo(w, 0)..lineTo(w, h * .32)..close(), Paint()..color = Colors.white.withValues(alpha: .14));
    c.restore();
    c.drawPath(forma, Paint()..style = PaintingStyle.stroke..strokeWidth = w * .05..color = campeon ? Cy.lima : Colors.white.withValues(alpha: .55));
  }
  @override
  bool shouldRepaint(_PintorEscudo o) => o.color != color || o.campeon != campeon;
}
