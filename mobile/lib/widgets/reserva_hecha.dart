import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../modelos.dart';
import '../tema.dart';
import 'celebracion.dart';
import 'comunes.dart';

/// Momento "reserva hecha": la pelota cae y rebota, se imprime el boleto desde arriba,
/// se estampa el sello RESERVADO y salen los papelitos. Se cierra con el botón o solo a los pocos segundos.
Future<void> mostrarReservaHecha(BuildContext context, Reserva r) {
  HapticFeedback.mediumImpact();
  return Navigator.of(context).push(PageRouteBuilder(
    opaque: false, barrierDismissible: false,
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, a, _) => FadeTransition(opacity: a, child: _ReservaHecha(r: r)),
  ));
}

class _ReservaHecha extends StatefulWidget {
  const _ReservaHecha({required this.r});
  final Reserva r;
  @override
  State<_ReservaHecha> createState() => _ReservaHechaState();
}

class _ReservaHechaState extends State<_ReservaHecha> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  bool _festejado = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      // Al caer el sello: golpe háptico y papelitos
      if (!_festejado && _c.value >= .74) {
        _festejado = true;
        HapticFeedback.heavyImpact();
        celebrar(context);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (MediaQuery.of(context).disableAnimations) { _c.value = 1; } else { _c.forward(); }
    });
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  double _tramo(double a, double b, [Curve curva = Curves.linear]) => curva.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    return Scaffold(
      backgroundColor: Cy.noche,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            // 0.00–0.30 la pelota cae y rebota · 0.22–0.62 se imprime el boleto · 0.62–0.80 sello · 0.78–1 textos y botón
            final caida = _tramo(0, .30, Curves.bounceOut);
            final boleto = _tramo(.22, .62, Cy.salida);
            final sello = _tramo(.62, .80, Curves.easeOutBack);
            final textos = _tramo(.78, 1, Cy.salida);
            return Column(children: [
              const Spacer(),
              // Pelota lima que cae y queda sobre la "ranura" de la impresora
              SizedBox(
                height: 70,
                child: Transform.translate(
                  offset: Offset(0, -260 * (1 - caida)),
                  child: Transform.rotate(
                    angle: caida * math.pi * 2,
                    child: Container(
                      width: 46, height: 46,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Cy.lima, boxShadow: [BoxShadow(color: Color(0x66B8F04A), blurRadius: 24)]),
                      child: Icon(iconoDeporte(r.deporte), color: Cy.tinta, size: 28),
                    ),
                  ),
                ),
              ),
              // Ranura
              Container(width: 300, height: 10, decoration: BoxDecoration(color: const Color(0xFF1C2B22), borderRadius: BorderRadius.circular(9))),
              // El boleto sale de la ranura (crece hacia abajo con un clip)
              ClipRect(
                child: Align(
                  alignment: Alignment.topCenter, heightFactor: boleto,
                  child: Transform.translate(
                    offset: Offset(0, -18 * (1 - boleto)),
                    child: Stack(clipBehavior: Clip.none, children: [
                      _Boleto(r: r),
                      Positioned(
                        right: 18, top: 92,
                        child: Opacity(
                          opacity: sello.clamp(0, 1),
                          child: Transform.scale(
                            scale: 2.4 - 1.4 * sello,
                            child: Transform.rotate(angle: -.22, child: const _Sello()),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              Opacity(
                opacity: textos,
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - textos)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(children: [
                      Text(r.estado == 'Confirmada' ? '¡Cancha reservada!' : '¡Cancha apartada!', style: titulo(30, color: Colors.white)),
                      const SizedBox(height: 6),
                      Text(
                        r.adelanto > 0 && r.estado != 'Confirmada'
                            ? 'Paga el adelanto de ${bs(r.adelanto)} para confirmarla. Te la guardamos un rato.'
                            : 'Muestra el código al llegar al complejo.',
                        textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB9CEC0), height: 1.35),
                      ),
                    ]),
                  ),
                ),
              ),
              const Spacer(),
              Opacity(
                opacity: textos,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: _BotonLima(texto: r.adelanto > 0 && r.estado != 'Confirmada' ? 'Pagar el adelanto' : 'Ver mi reserva', onTap: () => Navigator.pop(context))),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _BotonLima extends StatelessWidget {
  const _BotonLima({required this.texto, required this.onTap});
  final String texto;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          height: 58, width: double.infinity,
          decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(20)),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(texto, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Cy.tinta)),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded, color: Cy.tinta),
          ]),
        ),
      );
}

/// Boleto de papel con borde de corte en zigzag abajo.
class _Boleto extends StatelessWidget {
  const _Boleto({required this.r});
  final Reserva r;
  @override
  Widget build(BuildContext context) {
    final i = aBolivia(r.inicio), f = aBolivia(r.fin);
    Widget dato(String k, String v) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: const TextStyle(fontSize: 10, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
          const SizedBox(height: 2),
          Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(17)),
        ]));
    return ClipPath(
      clipper: _Zigzag(),
      child: Container(
        width: 280, padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
        color: Cy.papel,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('CANCHAYA', style: TextStyle(fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
            const Spacer(),
            Text('#${r.codigo}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Cy.suave)),
          ]),
          const SizedBox(height: 12),
          Text(r.complejo, maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(22)),
          Text('${r.cancha} · ${r.deporte}', style: const TextStyle(color: Cy.suave, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          const _Punteado(),
          const SizedBox(height: 14),
          Row(children: [
            dato('DÍA', '${dias[i.weekday % 7]} ${i.day} ${meses[i.month - 1]}'),
            dato('HORA', '${hhmm(r.inicio)}–${hhmm(r.fin)}'),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            dato('TOTAL', bs(r.total)),
            dato('DURACIÓN', '${f.difference(i).inMinutes ~/ 60} h'),
          ]),
        ]),
      ),
    );
  }
}

class _Punteado extends StatelessWidget {
  const _Punteado();
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) => Row(children: [
        for (var k = 0; k < c.maxWidth ~/ 9; k++) Container(width: 5, height: 1.5, margin: const EdgeInsets.only(right: 4), color: Cy.borde),
      ]));
}

class _Zigzag extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    const d = 10.0;
    final p = Path()..lineTo(s.width, 0)..lineTo(s.width, s.height - d);
    var x = s.width;
    var arriba = false;
    while (x > 0) {
      x -= d;
      p.lineTo(math.max(0, x), arriba ? s.height - d : s.height);
      arriba = !arriba;
    }
    p..lineTo(0, s.height - d)..close();
    return p;
  }

  @override
  bool shouldReclip(_) => false;
}

/// Sello de goma "RESERVADO".
class _Sello extends StatelessWidget {
  const _Sello();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(border: Border.all(color: Cy.verde, width: 2.5), borderRadius: BorderRadius.circular(8)),
        child: const Column(mainAxisSize: MainAxisSize.min, children: [
          Text('RESERVADO', style: TextStyle(color: Cy.verde, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1.6)),
          Text('✓ CANCHAYA ✓', style: TextStyle(color: Cy.verde, fontWeight: FontWeight.w800, fontSize: 8, letterSpacing: 1.5)),
        ]),
      );
}
