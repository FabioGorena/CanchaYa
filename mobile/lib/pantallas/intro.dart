import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import '../widgets/marca.dart';

/// Entrada de la app: una pelota cruza la pantalla, pica en el centro, de ese pique se trazan
/// las líneas de una cancha y la pelota termina dentro del logo. Se salta tocando la pantalla.
class Intro extends StatefulWidget {
  const Intro({super.key, required this.alTerminar});
  final VoidCallback alTerminar;
  @override
  State<Intro> createState() => _IntroState();
}

class _IntroState extends State<Intro> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  bool _vibro = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      // Un toque háptico justo cuando la pelota pica
      if (!_vibro && _c.value >= _Fases.pique) { _vibro = true; HapticFeedback.lightImpact(); }
    });
    _c.addStatusListener((s) { if (s == AnimationStatus.completed) widget.alTerminar(); });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        widget.alTerminar();
      } else {
        _c.forward();
      }
    });
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.alTerminar,
      child: Material(
        color: Cy.noche,
        child: LayoutBuilder(builder: (context, caja) {
          final tam = Size(caja.maxWidth, caja.maxHeight);
          const logo = 92.0;
          final centro = Offset(tam.width / 2, tam.height * .42);
          return AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = _c.value;
              final aparece = Curves.easeOutBack.transform(_Fases.tramo(t, .5, .74));
              final texto = _Fases.tramo(t, .66, .9);
              return Stack(children: [
                // Pelota, estela, onda del pique y líneas de la cancha
                Positioned.fill(child: CustomPaint(painter: _EscenaPainter(t, centro))),
                // El logo crece alrededor de la pelota
                Positioned(
                  left: centro.dx - logo / 2, top: centro.dy - logo / 2,
                  child: Opacity(
                    opacity: _Fases.tramo(t, .5, .6),
                    child: Transform.scale(scale: lerpDouble(.4, 1, aparece)!, alignment: const Alignment(0, -.15),
                        child: LogoMarca(tam: logo, progreso: _Fases.tramo(t, .5, .86), pelota: t > .58)),
                  ),
                ),
                // Nombre y frase, letra por letra
                Positioned(
                  left: 0, right: 0, top: centro.dy + logo * .82,
                  child: Column(children: [
                    _Letras(texto: 'CanchaYa', progreso: texto),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: _Fases.tramo(t, .8, .95),
                      child: Transform.translate(
                        offset: Offset(0, 8 * (1 - Cy.salida.transform(_Fases.tramo(t, .8, .95)))),
                        child: const Text('Tu cancha, aquí y ya.', style: TextStyle(color: Color(0xFF9DB8A6), fontSize: 15, letterSpacing: .2)),
                      ),
                    ),
                  ]),
                ),
                Positioned(
                  bottom: 28, left: 0, right: 0,
                  child: Opacity(opacity: _Fases.tramo(t, .2, .4) * .6,
                      child: const Text('Toca para saltar', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF6E8A78), fontSize: 12))),
                ),
              ]);
            },
          );
        }),
      ),
    );
  }
}

class _Fases {
  static const pique = .36;
  static double tramo(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
}

class _EscenaPainter extends CustomPainter {
  _EscenaPainter(this.t, this.centro);
  final double t;
  final Offset centro;

  // Vuelo de la pelota: entra por abajo a la izquierda, sube en arco y cae en el centro
  Offset _vuelo(double u, Size s) {
    final p0 = Offset(-40, s.height * .92);
    final p1 = Offset(s.width * .3, -s.height * .25);
    final p2 = centro;
    final a = 1 - u;
    return p0 * (a * a) + p1 * (2 * a * u) + p2 * (u * u);
  }

  @override
  void paint(Canvas c, Size s) {
    const radio = 13.0;
    final vuelo = _Fases.tramo(t, 0, _Fases.pique);
    final u = Curves.easeIn.transform(vuelo);

    // 1) Líneas de la cancha que salen del pique (gran cancha tenue a toda la pantalla)
    final lineas = _Fases.tramo(t, _Fases.pique + .02, .78);
    if (lineas > 0) {
      final campo = Rect.fromCenter(center: centro, width: s.width * .86, height: math.min(s.height * .62, s.width * 1.25));
      final p = Paint()
        ..color = Cy.lima.withValues(alpha: .16 * (1 - _Fases.tramo(t, .85, 1) * .5))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      final trazo = Path()
        ..moveTo(campo.left, centro.dy)..lineTo(campo.right, centro.dy)        // línea media
        ..addOval(Rect.fromCircle(center: centro, radius: campo.width * .2))   // círculo central
        ..addRRect(RRect.fromRectAndRadius(campo, const Radius.circular(6)))
        ..addRect(Rect.fromLTWH(campo.center.dx - campo.width * .22, campo.top, campo.width * .44, campo.height * .12))
        ..addRect(Rect.fromLTWH(campo.center.dx - campo.width * .22, campo.bottom - campo.height * .12, campo.width * .44, campo.height * .12));
      final avance = Curves.easeOutCubic.transform(lineas);
      for (final m in trazo.computeMetrics()) {
        c.drawPath(m.extractPath(0, m.length * avance), p);
      }
    }

    // 2) Onda del pique
    final onda = _Fases.tramo(t, _Fases.pique, .66);
    if (onda > 0 && onda < 1) {
      final e = Curves.easeOutCubic.transform(onda);
      c.drawCircle(centro, 14 + e * s.longestSide * .55,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 2 + 6 * (1 - e)..color = Cy.verde.withValues(alpha: .55 * (1 - e)));
      c.drawCircle(centro, 14 + e * 70, Paint()..color = Cy.lima.withValues(alpha: .18 * (1 - e)));
    }

    // 3) Pelota con estela mientras vuela; aplasta al picar y se encoge hacia el logo
    if (t < .62) {
      if (vuelo < 1) {
        for (var k = 6; k >= 1; k--) {
          final uu = Curves.easeIn.transform((vuelo - k * .028).clamp(0.0, 1.0));
          c.drawCircle(_vuelo(uu, s), radio * (1 - k * .1), Paint()..color = Colors.white.withValues(alpha: .07 * (7 - k)));
        }
      }
      final pos = vuelo < 1 ? _vuelo(u, s) : centro;
      final golpe = _Fases.tramo(t, _Fases.pique, _Fases.pique + .07);
      final aplaste = math.sin(golpe * math.pi) * .35;             // se aplasta y vuelve
      final achica = Curves.easeInCubic.transform(_Fases.tramo(t, .5, .62));
      final r = radio * (1 - achica * .6);
      c.save();
      c.translate(pos.dx, pos.dy + aplaste * r * .6);
      c.scale(1 + aplaste, 1 - aplaste);
      c.rotate(u * math.pi * 3);
      _pelota(c, r);
      c.restore();
    }
  }

  /// Pelota con costuras simples (no un círculo plano).
  void _pelota(Canvas c, double r) {
    c.drawCircle(Offset.zero, r, Paint()..color = Colors.white);
    final costura = Paint()..color = const Color(0xFF0E1A13)..style = PaintingStyle.stroke..strokeWidth = r * .14;
    final pent = Path();
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 5;
      final p = Offset(math.cos(a), math.sin(a)) * r * .38;
      i == 0 ? pent.moveTo(p.dx, p.dy) : pent.lineTo(p.dx, p.dy);
    }
    pent.close();
    c.drawPath(pent, Paint()..color = const Color(0xFF0E1A13));
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 5;
      c.drawLine(Offset(math.cos(a), math.sin(a)) * r * .38, Offset(math.cos(a), math.sin(a)) * r * .95, costura);
    }
  }

  @override
  bool shouldRepaint(_EscenaPainter o) => o.t != t || o.centro != centro;
}

/// Texto que entra letra por letra (subida corta + fundido).
class _Letras extends StatelessWidget {
  const _Letras({required this.texto, required this.progreso});
  final String texto;
  final double progreso;
  @override
  Widget build(BuildContext context) {
    final n = texto.length;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < n; i++)
        Builder(builder: (_) {
          final p = Cy.salida.transform(((progreso * (n + 3) - i) / 4).clamp(0.0, 1.0));
          final esYa = i >= n - 2;
          return Opacity(
            opacity: p,
            child: Transform.translate(
              offset: Offset(0, 18 * (1 - p)),
              child: Text(texto[i], style: titulo(38, color: esYa ? Cy.lima : Colors.white)),
            ),
          );
        }),
    ]);
  }
}
