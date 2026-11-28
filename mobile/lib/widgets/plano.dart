import 'package:flutter/material.dart';

import '../modelos.dart';
import '../tema.dart';

const iconosElemento = {
  'entrada': Icons.login_rounded, 'parqueo': Icons.local_parking_rounded, 'banos': Icons.wc_rounded,
  'cafeteria': Icons.local_cafe_rounded, 'graderia': Icons.stadium_rounded, 'vestuario': Icons.checkroom_rounded,
  'recepcion': Icons.support_agent_rounded, 'area_verde': Icons.park_rounded, 'juegos': Icons.toys_rounded, 'otro': Icons.place_rounded,
};

/// Plano del complejo. [estados] trae el estado de cada cancha (libre, parcial, ocupada) a la hora elegida.
/// El plano es libre (en metros): se encuadra solo lo dibujado, se puede pellizcar para hacer zoom y abrir en pantalla completa.
class PlanoComplejo extends StatelessWidget {
  const PlanoComplejo({super.key, required this.complejo, required this.estados, this.seleccion, required this.onCancha, this.ampliable = true});
  final ComplejoDetalle complejo;
  final Map<int, String> estados;
  final int? seleccion;
  final void Function(Cancha) onCancha;
  final bool ampliable;

  @override
  Widget build(BuildContext context) {
    final b = limitesPlano([...complejo.canchas, ...complejo.elementos]);
    final proporcion = ((b.w + 4) / (b.h + 4)).clamp(1.15, 2.2);   // nunca más alto que ancho: se encuadra dentro
    return AspectRatio(
      aspectRatio: proporcion,
      child: Container(
        decoration: BoxDecoration(color: const Color(0xFFFBFCFA), borderRadius: BorderRadius.circular(16), border: Border.all(color: Cy.borde)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1, maxScale: 5,
              child: _Dibujo(complejo: complejo, estados: estados, seleccion: seleccion, onCancha: onCancha),
            ),
          ),
          if (ampliable)
            Positioned(
              right: 8, top: 8,
              child: Material(
                color: Colors.white.withValues(alpha: .92), shape: const CircleBorder(), elevation: 1,
                child: IconButton(
                  tooltip: 'Ver en pantalla completa', visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.open_in_full_rounded, size: 18),
                  onPressed: () => Navigator.of(context).push(PageRouteBuilder(
                    opaque: false,
                    transitionDuration: const Duration(milliseconds: 280), reverseTransitionDuration: const Duration(milliseconds: 200),
                    pageBuilder: (_, _, _) => _PlanoCompleto(complejo: complejo, estados: estados, seleccion: seleccion, onCancha: onCancha),
                    transitionsBuilder: (_, a, _, hijo) {
                      final c = CurvedAnimation(parent: a, curve: Cy.salida);
                      return FadeTransition(opacity: c, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(c), child: hijo));
                    },
                  )),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Las piezas del plano encuadradas en el espacio disponible.
class _Dibujo extends StatelessWidget {
  const _Dibujo({required this.complejo, required this.estados, this.seleccion, required this.onCancha});
  final ComplejoDetalle complejo;
  final Map<int, String> estados;
  final int? seleccion;
  final void Function(Cancha) onCancha;

  @override
  Widget build(BuildContext context) {
    // Las canchas grandes primero, para que sus divisiones queden encima y se puedan tocar
    final canchas = [...complejo.canchas]..sort((a, b) => (a.padreId == null ? 0 : 1) - (b.padreId == null ? 0 : 1));
    final b = limitesPlano([...complejo.canchas, ...complejo.elementos]);
    return LayoutBuilder(builder: (context, c) {
      const margen = 10.0;
      final esc = ((c.maxWidth - margen * 2) / b.w).clamp(0.0, (c.maxHeight - margen * 2) / b.h);
      final ox = (c.maxWidth - b.w * esc) / 2 - b.x * esc;
      final oy = (c.maxHeight - b.h * esc) / 2 - b.y * esc;
      Positioned ubicar(Caja k, Widget hijo) =>
          Positioned(left: k.x * esc + ox, top: k.y * esc + oy, width: k.ancho * esc, height: k.alto * esc, child: hijo);
      return Stack(children: [
        for (final e in complejo.elementos) ubicar(e, _Elemento(e)),
        for (final k in canchas)
          ubicar(k, _CanchaPieza(
            cancha: k,
            estado: estados[k.id] ?? 'libre',
            elegida: seleccion == k.id,
            esMadre: complejo.canchas.any((h) => h.padreId == k.id),
            onTap: () => onCancha(k),
          )),
        // Las canchas grandes quedan tapadas por sus divisiones: su etiqueta va encima y se puede tocar
        for (final k in canchas.where((x) => complejo.canchas.any((h) => h.padreId == x.id)))
          Positioned(
            right: c.maxWidth - ((k.x + k.ancho) * esc + ox) + 8, bottom: c.maxHeight - ((k.y + k.alto) * esc + oy) + 8,
            child: _EtiquetaMadre(cancha: k, estado: estados[k.id] ?? 'libre', elegida: seleccion == k.id, onTap: () => onCancha(k)),
          ),
      ]);
    });
  }
}

/// El plano a pantalla completa, con zoom hasta 6x.
class _PlanoCompleto extends StatelessWidget {
  const _PlanoCompleto({required this.complejo, required this.estados, this.seleccion, required this.onCancha});
  final ComplejoDetalle complejo;
  final Map<int, String> estados;
  final int? seleccion;
  final void Function(Cancha) onCancha;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF7F9F6),
        appBar: AppBar(backgroundColor: const Color(0xFFF7F9F6), title: Text(complejo.nombre), leading: const CloseButton()),
        body: Column(children: [
          Expanded(
            child: InteractiveViewer(
              minScale: .8, maxScale: 6, boundaryMargin: const EdgeInsets.all(120),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _Dibujo(complejo: complejo, estados: estados, seleccion: seleccion, onCancha: (k) { Navigator.of(context).pop(); onCancha(k); }),
              ),
            ),
          ),
          const SafeArea(top: false, child: Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 12), child: Column(children: [
            LeyendaPlano(),
            SizedBox(height: 6),
            Text('Pellizca para acercar · toca una cancha para elegirla', style: TextStyle(fontSize: 12, color: Cy.suave)),
          ]))),
        ]),
      );
}

class _CanchaPieza extends StatelessWidget {
  const _CanchaPieza({required this.cancha, required this.estado, required this.elegida, required this.esMadre, required this.onTap});
  final Cancha cancha;
  final String estado;
  final bool elegida, esMadre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final base = Cy.superficie[cancha.superficie] ?? Cy.verde;
    final ocupada = estado == 'ocupada';
    final color = ocupada ? const Color(0xFF9CA3AF) : base;
    return Semantics(
      button: true,
      label: '${cancha.nombre}, ${ocupada ? 'ocupada' : estado == 'parcial' ? 'parcialmente ocupada' : 'libre'}',
      child: GestureDetector(
        onTap: onTap,
        // El color cambia con transición cuando cambias de hora: se entiende qué se liberó/ocupó
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Cy.salida,
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: elegida ? Cy.azul : Colors.white.withValues(alpha: .7), width: elegida ? 3 : 1.5),
            boxShadow: elegida ? [BoxShadow(color: Cy.azul.withValues(alpha: .35), blurRadius: 12)] : null,
          ),
          child: Stack(children: [
            if (estado == 'parcial') const Positioned.fill(child: CustomPaint(painter: _Rayas())),
            if (!esMadre) Positioned(
              left: 6, top: 6, right: 6,
              child: Align(
                alignment: esMadre ? Alignment.bottomRight : Alignment.topLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(color: Cy.tinta.withValues(alpha: .78), borderRadius: BorderRadius.circular(6)),
                  child: Text(cancha.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            if (ocupada) const Center(child: Icon(Icons.lock_rounded, color: Colors.white70, size: 18)),
          ]),
        ),
      ),
    );
  }
}

class _EtiquetaMadre extends StatelessWidget {
  const _EtiquetaMadre({required this.cancha, required this.estado, required this.elegida, required this.onTap});
  final Cancha cancha;
  final String estado;
  final bool elegida;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ocupada = estado != 'libre';
    return Semantics(
      button: true,
      label: '${cancha.nombre} completa, ${ocupada ? 'no disponible' : 'libre'}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Cy.salida,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: elegida ? Cy.azul : Cy.tinta.withValues(alpha: .88),
            borderRadius: BorderRadius.circular(99),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(ocupada ? Icons.lock_rounded : Icons.crop_free_rounded, color: Colors.white, size: 13),
            const SizedBox(width: 5),
            Text('${cancha.nombre} completa', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}

class _Elemento extends StatelessWidget {
  const _Elemento(this.e);
  final ElementoPlano e;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(color: const Color(0xFFEEF2EE), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFC5D0C8))),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(iconosElemento[e.tipo] ?? Icons.place_rounded, size: 16, color: Cy.suave),
              if (e.etiqueta != null) Text(e.etiqueta!, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Cy.suave)),
            ]),
          ),
        ),
      );
}

class _Rayas extends CustomPainter {
  const _Rayas();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: .22)..strokeWidth = 6;
    for (double x = -s.height; x < s.width; x += 16) {
      c.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Leyenda de colores del plano.
class LeyendaPlano extends StatelessWidget {
  const LeyendaPlano({super.key});
  @override
  Widget build(BuildContext context) {
    Widget item(Color c, String t, {bool rayas = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 14, height: 14, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
              child: rayas ? const CustomPaint(painter: _Rayas()) : null),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 12, color: Cy.suave)),
        ]);
    return Wrap(spacing: 14, runSpacing: 6, children: [
      item(Cy.verde, 'Libre'),
      item(Cy.verde, 'Una parte ocupada', rayas: true),
      item(const Color(0xFF9CA3AF), 'Ocupada'),
    ]);
  }
}

const nombresElemento = {
  'entrada': 'Entrada', 'parqueo': 'Parqueo', 'banos': 'Baños', 'cafeteria': 'Cafetería', 'graderia': 'Graderías',
  'vestuario': 'Vestuarios', 'recepcion': 'Recepción', 'area_verde': 'Área verde', 'juegos': 'Juegos', 'otro': 'Otro',
};
