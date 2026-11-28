import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../tema.dart';
import 'celebracion.dart';
import 'comunes.dart';

/// Momentos de pantalla completa (como el boleto de la reserva) para los hitos de un torneo.

Future<T?> _abrir<T>(BuildContext context, Widget hijo) {
  HapticFeedback.mediumImpact();
  return Navigator.of(context).push<T>(PageRouteBuilder(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, a, _) => FadeTransition(opacity: a, child: hijo),
  ));
}

// =====================================================================
// EQUIPO CREADO / TE UNISTE
// =====================================================================

/// El escudo cae, rebota, sale un anillo lima y se "escribe" el código letra por letra.
/// Devuelve 'invitar' si se tocó "Invitar a mis amigos".
/// Con [pagar] el botón principal lleva a pagar la inscripción (devuelve 'pagar').
Future<String?> mostrarEquipoListo(BuildContext context, {required String nombre, required Color color, String? codigo, bool unido = false, String? torneo, double? pagar}) =>
    _abrir<String>(context, _EquipoListo(nombre: nombre, color: color, codigo: codigo, unido: unido, torneo: torneo, pagar: pagar));

class _EquipoListo extends StatefulWidget {
  const _EquipoListo({required this.nombre, required this.color, this.codigo, required this.unido, this.torneo, this.pagar});
  final double? pagar;
  final String nombre;
  final Color color;
  final String? codigo;
  final bool unido;
  final String? torneo;
  @override
  State<_EquipoListo> createState() => _EquipoListoState();
}

class _EquipoListoState extends State<_EquipoListo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
  bool _golpe = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_golpe && _c.value > .3) {
        _golpe = true;
        HapticFeedback.heavyImpact();
        celebrar(context, colores: [widget.color, Cy.lima, Colors.white]);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward());
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  double _t(double a, double b, [Curve c = Curves.linear]) => c.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final codigo = widget.codigo ?? '';
    return Scaffold(
      backgroundColor: Cy.noche,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final caida = _t(0, .32, Curves.bounceOut);
            final anillo = _t(.28, .62, Cy.salida);
            final textos = _t(.38, .62, Cy.salida);
            final pie = _t(.85, 1, Cy.salida);
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(children: [
                    const Spacer(flex: 2),
                    SizedBox(
                      width: 220, height: 220,
                      child: Stack(alignment: Alignment.center, children: [
                        // Anillo que se expande al aterrizar el escudo
                        Opacity(
                          opacity: anillo == 0 ? 0 : (1 - anillo) * .8,
                          child: Container(
                            width: 120 + 100 * anillo, height: 120 + 100 * anillo,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Cy.lima, width: 3 * (1 - anillo) + .5)),
                          ),
                        ),
                        // Brillo detrás
                        Container(
                          width: 150, height: 150,
                          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: widget.color.withValues(alpha: .45 * anillo), blurRadius: 60, spreadRadius: 6)]),
                        ),
                        Transform.translate(
                          offset: Offset(0, -320 * (1 - caida)),
                          child: Transform.rotate(angle: (1 - caida) * -.6, child: Escudo(nombre: widget.nombre, color: widget.color, tam: 120)),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 22),
                    Opacity(
                      opacity: textos,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - textos)),
                        child: Column(children: [
                          Text(widget.unido ? '¡YA ERES PARTE DEL EQUIPO!' : '¡EQUIPO INSCRITO!',
                              style: const TextStyle(color: Cy.lima, fontWeight: FontWeight.w800, letterSpacing: 1.4, fontSize: 12.5)),
                          const SizedBox(height: 6),
                          Text(widget.nombre, textAlign: TextAlign.center, style: titulo(32, color: Colors.white)),
                          if (widget.torneo != null) ...[
                            const SizedBox(height: 4),
                            Text(widget.torneo!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF9DB0A3))),
                          ],
                        ]),
                      ),
                    ),
                    if (!widget.unido && codigo.isNotEmpty) ...[
                      const SizedBox(height: 26),
                      Opacity(opacity: textos, child: const Text('CÓDIGO DEL EQUIPO', style: TextStyle(color: Color(0xFF9DB0A3), fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800))),
                      const SizedBox(height: 10),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (var i = 0; i < codigo.length; i++)
                          _LetraVolteo(letra: codigo[i], t: _t(.55 + i * .045, .70 + i * .045, Curves.easeOutBack)),
                      ]),
                      const SizedBox(height: 12),
                      Opacity(
                        opacity: pie,
                        child: Text(widget.pagar != null ? 'Ahora paga la inscripción para asegurar tu cupo. Tienes 24 horas.' : 'Tus amigos lo usan para unirse, o invítalos directo.',
                            textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB9CEC0))),
                      ),
                    ],
                    const Spacer(flex: 3),
                    Opacity(
                      opacity: pie,
                      child: Column(children: [
                        if (widget.pagar != null && !widget.unido)
                          _BotonLima(texto: 'Pagar inscripción · ${bs(widget.pagar!)}', icono: Icons.qr_code_2_rounded, onTap: () => Navigator.pop(context, 'pagar'))
                        else
                          _BotonLima(texto: widget.unido ? 'Ver el torneo' : 'Invitar a mis amigos', icono: widget.unido ? Icons.arrow_forward_rounded : Icons.person_add_alt_1_rounded,
                              onTap: () => Navigator.pop(context, widget.unido ? null : 'invitar')),
                        if (!widget.unido)
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Después', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                          ),
                        const SizedBox(height: 8),
                      ]),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Una letra del código que gira sobre sí misma y queda de frente.
class _LetraVolteo extends StatelessWidget {
  const _LetraVolteo({required this.letra, required this.t});
  final String letra;
  final double t;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..setEntry(3, 2, .002)..rotateX((1 - t) * math.pi / 2),
          child: Container(
            width: 44, height: 56, margin: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFF13241A), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF26402F))),
            child: Text(letra, style: titulo(28, color: Cy.lima)),
          ),
        ),
      );
}

class _BotonLima extends StatelessWidget {
  const _BotonLima({required this.texto, required this.icono, required this.onTap});
  final String texto;
  final IconData icono;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          height: 58, width: double.infinity, alignment: Alignment.center,
          decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, color: Cy.tinta),
            const SizedBox(width: 10),
            Text(texto, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Cy.tinta)),
          ]),
        ),
      );
}

// =====================================================================
// SORTEO
// =====================================================================

/// Los escudos giran en un remolino cada vez más rápido y caen ordenados en los cruces de la primera fecha.
Future<void> mostrarSorteo(BuildContext context, {required List<(String nombre, Color color)> equipos, required List<(int?, int?)> cruces, required String titulo}) =>
    _abrir<void>(context, _Sorteo(equipos: equipos, cruces: cruces, titulo: titulo));

class _Sorteo extends StatefulWidget {
  const _Sorteo({required this.equipos, required this.cruces, required this.titulo});
  final List<(String, Color)> equipos;
  final List<(int?, int?)> cruces; // índices en [equipos]; null = pasa directo
  final String titulo;
  @override
  State<_Sorteo> createState() => _SorteoState();
}

class _SorteoState extends State<_Sorteo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400));
  bool _listo = false;
  int _tic = -1;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      // "Clics" del bolillero mientras gira
      final tic = (_c.value * 22).floor();
      if (_c.value < .5 && tic != _tic) { _tic = tic; HapticFeedback.selectionClick(); }
      if (!_listo && _c.value > .86) { _listo = true; HapticFeedback.heavyImpact(); celebrar(context); }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward());
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  double _t(double a, double b, [Curve c = Curves.linear]) => c.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final n = widget.equipos.length;
    // A qué casilla del resultado va cada equipo: fila = cruce, lado 0/1
    final destino = <int, (int, int)>{};
    for (final (fila, (a, b)) in widget.cruces.indexed) {
      if (a != null) destino[a] = (fila, 0);
      if (b != null) destino[b] = (fila, 1);
    }
    final filas = widget.cruces.length;
    return Scaffold(
      backgroundColor: Cy.noche,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final ancho = math.min(c.maxWidth, 460.0);
          final x0 = (c.maxWidth - ancho) / 2;
          final alto = c.maxHeight;
          const tam = 38.0;
          final altoFila = math.min(52.0, (alto - 260) / math.max(filas, 1));
          final arriba = 150.0;
          return AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final giro = _c.value;
              final vuelo = _t(.48, .78, Cy.salida);
              final vs = _t(.74, .9, Curves.easeOutBack);
              final textos = _t(.84, 1, Cy.salida);
              final centro = Offset(c.maxWidth / 2, alto * .42);
              return Stack(children: [
                Positioned(
                  left: 0, right: 0, top: 36,
                  child: Column(children: [
                    Text(_c.value < .5 ? 'SORTEANDO…' : 'PRIMERA FECHA', style: const TextStyle(color: Cy.lima, fontWeight: FontWeight.w800, letterSpacing: 1.6, fontSize: 12.5)),
                    const SizedBox(height: 6),
                    Text(widget.titulo, textAlign: TextAlign.center, style: titulo(24, color: Colors.white)),
                  ]),
                ),
                // Filas de cruces (aparecen detrás de los escudos)
                for (var f = 0; f < filas; f++)
                  Positioned(
                    left: x0 + 20, width: ancho - 40, top: arriba + f * altoFila,
                    height: altoFila - 8,
                    child: Opacity(
                      opacity: vuelo,
                      child: Container(
                        decoration: BoxDecoration(color: const Color(0xFF12221A), borderRadius: BorderRadius.circular(14)),
                        child: Row(children: [
                          const SizedBox(width: 56),
                          Expanded(child: Text(widget.cruces[f].$1 == null ? '' : widget.equipos[widget.cruces[f].$1!].$1, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
                          Transform.scale(
                            scale: vs,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(8)),
                              child: const Text('VS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Cy.tinta)),
                            ),
                          ),
                          Expanded(child: Text(widget.cruces[f].$2 == null ? 'pasa directo' : widget.equipos[widget.cruces[f].$2!].$1, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: widget.cruces[f].$2 == null ? const Color(0xFF7E9486) : Colors.white, fontWeight: FontWeight.w700, fontSize: 13,
                                  fontStyle: widget.cruces[f].$2 == null ? FontStyle.italic : FontStyle.normal))),
                          const SizedBox(width: 56),
                        ]),
                      ),
                    ),
                  ),
                // Escudos: remolino → su casilla
                for (var i = 0; i < n; i++)
                  Builder(builder: (_) {
                    // El ángulo acelera con el tiempo (giro², no lineal)
                    final ang = i / n * 2 * math.pi + giro * giro * 26;
                    final radio = 70 + 30 * math.sin(giro * 9 + i);
                    final enGiro = centro + Offset(math.cos(ang) * radio, math.sin(ang) * radio * .8);
                    final d = destino[i];
                    final fin = d == null ? enGiro : Offset(x0 + 20 + (d.$2 == 0 ? 28 : ancho - 68), arriba + d.$1 * altoFila + (altoFila - 8) / 2);
                    final p = Offset.lerp(enGiro, fin, vuelo)!;
                    final entra = _t(i * .02, .12 + i * .02, Cy.salida);
                    return Positioned(
                      left: p.dx - tam / 2, top: p.dy - tam * .56,
                      child: Opacity(
                        opacity: d == null ? 1 - vuelo : entra,
                        child: Transform.scale(scale: (.4 + .6 * entra) * (1 + .15 * math.sin(giro * 20 + i) * (1 - vuelo)),
                            child: Escudo(nombre: widget.equipos[i].$1, color: widget.equipos[i].$2, tam: tam)),
                      ),
                    );
                  }),
                Positioned(
                  left: x0 + 24, width: ancho - 48, bottom: 16,
                  child: Opacity(
                    opacity: textos,
                    child: Column(children: [
                      const Text('Ya están los cruces. Les avisamos a todos los equipos.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB9CEC0))),
                      const SizedBox(height: 14),
                      _BotonLima(texto: '¡A jugar!', icono: Icons.sports_rounded, onTap: () => Navigator.pop(context)),
                    ]),
                  ),
                ),
              ]);
            },
          );
        }),
      ),
    );
  }
}


// =====================================================================
// PAGO CONFIRMADO
// =====================================================================

/// El complejo confirmó el pago: aparece la credencial del equipo y cae el sello PAGADO.
Future<void> mostrarPagoConfirmado(BuildContext context, {required String equipo, required Color color, required String torneo, required double monto}) =>
    _abrir<void>(context, _PagoConfirmado(equipo: equipo, color: color, torneo: torneo, monto: monto));

class _PagoConfirmado extends StatefulWidget {
  const _PagoConfirmado({required this.equipo, required this.color, required this.torneo, required this.monto});
  final String equipo, torneo;
  final Color color;
  final double monto;
  @override
  State<_PagoConfirmado> createState() => _PagoConfirmadoState();
}

class _PagoConfirmadoState extends State<_PagoConfirmado> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  bool _golpe = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_golpe && _c.value > .62) { _golpe = true; HapticFeedback.heavyImpact(); celebrar(context, colores: [widget.color, Cy.lima, Colors.white]); }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward());
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  double _t(double a, double b, [Curve c = Curves.linear]) => c.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Cy.noche,
        body: SafeArea(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final tarjeta = _t(0, .4, Curves.easeOutBack);
              final sello = _t(.5, .7, Curves.easeOutBack);
              final pie = _t(.75, 1, Cy.salida);
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(children: [
                      const Spacer(),
                      // Credencial que gira hasta quedar de frente
                      Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()..setEntry(3, 2, .0015)..rotateY((1 - tarjeta) * 1.2)..scaleByDouble(.8 + .2 * tarjeta, .8 + .2 * tarjeta, 1, 1),
                        child: Opacity(
                          opacity: tarjeta.clamp(0, 1),
                          child: Stack(clipBehavior: Clip.none, children: [
                            Container(
                              width: 300, padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [widget.color, Color.lerp(widget.color, Colors.black, .45)!]),
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [BoxShadow(color: widget.color.withValues(alpha: .4), blurRadius: 40, offset: const Offset(0, 12))],
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  const Text('CANCHAYA · TORNEO', style: TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                                  const Spacer(),
                                  Icon(Icons.verified_rounded, color: Colors.white.withValues(alpha: .9), size: 18),
                                ]),
                                const SizedBox(height: 18),
                                Row(children: [
                                  Escudo(nombre: widget.equipo, color: Color.lerp(widget.color, Colors.white, .15)!, tam: 54),
                                  const SizedBox(width: 14),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(widget.equipo, maxLines: 2, overflow: TextOverflow.ellipsis, style: titulo(22, color: Colors.white)),
                                    Text(widget.torneo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                                  ])),
                                ]),
                                const SizedBox(height: 18),
                                Text('INSCRIPCIÓN · ${bs(widget.monto)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1, fontSize: 12)),
                              ]),
                            ),
                            Positioned(
                              right: -14, bottom: -18,
                              child: Opacity(
                                opacity: sello.clamp(0, 1),
                                child: Transform.scale(
                                  scale: 2.2 - 1.2 * sello,
                                  child: Transform.rotate(
                                    angle: -.25,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(10), border: Border.all(color: Cy.tinta, width: 2.5)),
                                      child: const Text('PAGADO ✓', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5, color: Cy.tinta, fontSize: 18)),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 40),
                      Opacity(
                        opacity: pie,
                        child: Column(children: [
                          Text('¡Están dentro!', style: titulo(30, color: Colors.white)),
                          const SizedBox(height: 6),
                          const Text('El complejo confirmó el pago. Ahora a esperar el sorteo.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB9CEC0))),
                        ]),
                      ),
                      const Spacer(),
                      Opacity(opacity: pie, child: _BotonLima(texto: 'Genial', icono: Icons.sports_soccer_rounded, onTap: () => Navigator.pop(context))),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      );
}
