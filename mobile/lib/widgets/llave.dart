import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api.dart';
import '../modelos_torneo.dart';
import '../tema.dart';
import 'celebracion.dart';

const _alto = 74.0;       // alto de la tarjeta de un partido
const _ancho = 196.0;
const _hueco = 18.0;      // espacio vertical entre partidos de la primera ronda
const _entre = 46.0;      // espacio horizontal entre rondas (donde van las líneas)

/// Llave de eliminación: rondas en columnas unidas por líneas; el ganador avanza en lima.
/// Se desliza en horizontal y cada columna se va revelando de izquierda a derecha.
class Llave extends StatefulWidget {
  const Llave({super.key, required this.partidos, this.campeon, this.miEquipoId, this.onPartido});
  final List<PartidoT> partidos;   // solo los de la fase eliminatoria
  final String? campeon;
  final int? miEquipoId;
  final void Function(PartidoT)? onPartido;
  @override
  State<Llave> createState() => _LlaveState();
}

class _LlaveState extends State<Llave> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final rondas = <int, List<PartidoT>>{};
    for (final p in widget.partidos) { rondas.putIfAbsent(p.ronda, () => []).add(p); }
    final numeros = rondas.keys.toList()..sort();
    for (final r in numeros) { rondas[r]!.sort((a, b) => a.orden.compareTo(b.orden)); }
    if (numeros.isEmpty) return const SizedBox.shrink();
    final total = numeros.last;
    final primera = rondas[numeros.first]!.length;
    final altoTotal = primera * (_alto + _hueco) + 34;
    final columnas = numeros.length + 1;   // + la del campeón
    final anchoTotal = columnas * (_ancho + _entre);

    // Centro vertical de cada partido: en cada ronda los partidos quedan a la mitad de los dos que lo alimentan
    double centroY(int indiceRonda, int i) => 34 + (i + .5) * (_alto + _hueco) * math.pow(2, indiceRonda);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => SizedBox(
          width: anchoTotal, height: math.max(altoTotal, 200),
          child: Stack(children: [
            // Líneas que unen cada partido con el siguiente
            Positioned.fill(child: CustomPaint(painter: _Lineas(
              rondas: [for (final r in numeros) rondas[r]!], centroY: centroY, progreso: _c.value,
            ))),
            for (final (ir, r) in numeros.indexed) ...[
              Positioned(
                left: ir * (_ancho + _entre), top: 0, width: _ancho,
                child: Opacity(
                  opacity: _aparece(ir, columnas),
                  child: Text(nombreRonda(r, total).toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .9, color: Cy.suave)),
                ),
              ),
              for (final (i, p) in rondas[r]!.indexed)
                Positioned(
                  left: ir * (_ancho + _entre), top: centroY(ir, i) - _alto / 2, width: _ancho, height: _alto,
                  child: Opacity(
                    opacity: _aparece(ir, columnas),
                    child: Transform.translate(
                      offset: Offset(-16 * (1 - _aparece(ir, columnas)), 0),
                      child: _TarjetaPartido(p: p, mio: widget.miEquipoId, onTap: widget.onPartido == null ? null : () => widget.onPartido!(p)),
                    ),
                  ),
                ),
            ],
            // Campeón
            Positioned(
              left: numeros.length * (_ancho + _entre), top: centroY(numeros.length - 1, 0) - 60, width: _ancho,
              child: Opacity(opacity: _aparece(numeros.length, columnas), child: _Campeon(nombre: widget.campeon)),
            ),
          ]),
        ),
      ),
    );
  }

  double _aparece(int columna, int columnas) {
    final ini = columna / (columnas + 1);
    return Cy.salida.transform(((_c.value - ini) / (1.6 / (columnas + 1))).clamp(0.0, 1.0));
  }
}

class _Lineas extends CustomPainter {
  _Lineas({required this.rondas, required this.centroY, required this.progreso});
  final List<List<PartidoT>> rondas;
  final double Function(int, int) centroY;
  final double progreso;
  @override
  void paint(Canvas c, Size s) {
    final gris = Paint()..color = const Color(0xFFD8D5CB)..strokeWidth = 2..style = PaintingStyle.stroke;
    final lima = Paint()..color = Cy.verde..strokeWidth = 2.6..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    for (var ir = 0; ir < rondas.length; ir++) {
      for (var i = 0; i < rondas[ir].length; i++) {
        final p = rondas[ir][i];
        final x1 = ir * (_ancho + _entre) + _ancho;
        final y1 = centroY(ir, i);
        final xm = x1 + _entre / 2;
        final x2 = (ir + 1) * (_ancho + _entre);
        // Último: a la columna del campeón
        final y2 = ir + 1 < rondas.length ? centroY(ir + 1, i ~/ 2) : y1;
        final camino = Path()..moveTo(x1, y1)..lineTo(xm, y1)..lineTo(xm, y2)..lineTo(x2, y2);
        // Se dibuja de izquierda a derecha con la animación de entrada
        final hasta = ((progreso * (rondas.length + 1)) - ir).clamp(0.0, 1.0);
        for (final m in camino.computeMetrics()) {
          c.drawPath(m.extractPath(0, m.length * hasta), p.ganadorId != null ? lima : gris);
        }
      }
    }
  }
  @override
  bool shouldRepaint(_Lineas o) => o.progreso != progreso || o.rondas != rondas;
}

class _TarjetaPartido extends StatelessWidget {
  const _TarjetaPartido({required this.p, this.mio, this.onTap});
  final PartidoT p;
  final int? mio;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final juegoYo = mio != null && (p.localId == mio || p.visitaId == mio);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: juegoYo ? Cy.tinta : Cy.borde, width: juegoYo ? 1.6 : 1),
          boxShadow: const [BoxShadow(color: Color(0x0F0E1A13), blurRadius: 8, offset: Offset(0, 3))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Expanded(child: _Fila(nombre: p.local, color: p.colorLocal, goles: p.golesLocal, penales: p.penalesLocal, gano: p.ganadorId != null && p.ganadorId == p.localId, perdio: p.ganadorId != null && p.ganadorId != p.localId, bye: p.bye)),
          Container(height: 1, color: Cy.borde),
          Expanded(child: _Fila(nombre: p.visita, color: p.colorVisita, goles: p.golesVisita, penales: p.penalesVisita, gano: p.ganadorId != null && p.ganadorId == p.visitaId, perdio: p.ganadorId != null && p.ganadorId != p.visitaId, bye: p.bye)),
        ]),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({this.nombre, this.color, this.goles, this.penales, required this.gano, required this.perdio, required this.bye});
  final String? nombre, color;
  final int? goles, penales;
  final bool gano, perdio, bye;
  @override
  Widget build(BuildContext context) {
    final vacio = nombre == null;
    return Container(
      color: gano ? Cy.lima.withValues(alpha: .22) : null,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        Container(width: 4, height: 18, decoration: BoxDecoration(color: vacio ? Cy.borde : Cy.hex(color ?? '#15803D'), borderRadius: BorderRadius.circular(9))),
        const SizedBox(width: 8),
        Expanded(
          child: Text(vacio ? (bye ? 'Pasa directo' : 'Por definir') : nombre!, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: gano ? FontWeight.w800 : FontWeight.w600,
                  color: vacio ? const Color(0xFFA3A89F) : perdio ? Cy.suave : Cy.tinta, fontStyle: vacio ? FontStyle.italic : null)),
        ),
        if (penales != null) Text('($penales) ', style: const TextStyle(fontSize: 11, color: Cy.suave, fontWeight: FontWeight.w700)),
        if (goles != null && !bye) Text('$goles', style: titulo(15, color: perdio ? Cy.suave : Cy.tinta)),
      ]),
    );
  }
}

/// Columna final: trofeo y nombre del campeón (o "¿Quién será?").
class _Campeon extends StatelessWidget {
  const _Campeon({this.nombre});
  final String? nombre;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: nombre == null ? Colors.white : Cy.tinta, borderRadius: BorderRadius.circular(20),
          border: Border.all(color: nombre == null ? Cy.borde : Cy.tinta),
        ),
        child: Column(children: [
          Icon(Icons.emoji_events_rounded, size: 40, color: nombre == null ? const Color(0xFFCFCCC1) : const Color(0xFFF5C451)),
          const SizedBox(height: 6),
          Text(nombre == null ? '¿Quién será?' : 'CAMPEÓN', style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: nombre == null ? Cy.suave : Cy.lima)),
          if (nombre != null) Text(nombre!, textAlign: TextAlign.center, style: titulo(17, color: Colors.white)),
        ]),
      );
}

/// Partido en una lista (liga y fase de grupos).
class FilaPartido extends StatelessWidget {
  const FilaPartido({super.key, required this.p, this.mio, this.onTap});
  final PartidoT p;
  final int? mio;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final juegoYo = mio != null && (p.localId == mio || p.visitaId == mio);
    Widget equipo(String? n, String? c, bool derecha, bool gano) => Expanded(
          child: Row(mainAxisAlignment: derecha ? MainAxisAlignment.end : MainAxisAlignment.start, children: [
            if (!derecha && n != null) ...[Escudo(nombre: n, color: Cy.hex(c ?? '#15803D'), tam: 26), const SizedBox(width: 8)],
            Flexible(child: Text(n ?? 'Por definir', maxLines: 2, textAlign: derecha ? TextAlign.right : TextAlign.left,
                style: TextStyle(fontWeight: gano ? FontWeight.w800 : FontWeight.w600, fontSize: 13.5))),
            if (derecha && n != null) ...[const SizedBox(width: 8), Escudo(nombre: n, color: Cy.hex(c ?? '#15803D'), tam: 26)],
          ]),
        );
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
            border: Border.all(color: juegoYo ? Cy.tinta : Cy.borde, width: juegoYo ? 1.5 : 1)),
        child: Column(children: [
          Row(children: [
            equipo(p.local, p.colorLocal, false, p.ganadorId != null && p.ganadorId == p.localId),
            Container(
              width: 74, alignment: Alignment.center,
              child: p.jugado
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(10)),
                      child: Text('${p.golesLocal ?? 0} – ${p.golesVisita ?? 0}', style: titulo(16, color: Colors.white)),
                    )
                  : Text(p.inicio == null ? 'vs' : hhmm(p.inicio!), style: titulo(15, color: p.inicio == null ? Cy.suave : Cy.tinta)),
            ),
            equipo(p.visita, p.colorVisita, true, p.ganadorId != null && p.ganadorId == p.visitaId),
          ]),
          if (!p.jugado)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(p.inicio == null ? 'Sin horario todavía' : '${fechaLarga(p.inicio!)} · ${p.cancha ?? ''}',
                  style: const TextStyle(fontSize: 11.5, color: Cy.suave, fontWeight: FontWeight.w600)),
            )
          else if (p.estado == 'walkover')
            const Padding(padding: EdgeInsets.only(top: 6), child: Text('Ganó sin jugar (walkover)', style: TextStyle(fontSize: 11.5, color: Cy.suave))),
        ]),
      ),
    );
  }
}

/// Tabla de posiciones (liga o un grupo). Los que clasifican se marcan en lima.
class TablaPosiciones extends StatelessWidget {
  const TablaPosiciones({super.key, required this.filas, this.clasifican = 0, this.miEquipoId});
  final List<FilaTabla> filas;
  final int clasifican;
  final int? miEquipoId;
  @override
  Widget build(BuildContext context) {
    const estilo = TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Cy.suave, letterSpacing: .4);
    Widget celda(String t, {double w = 30, TextStyle? s}) => SizedBox(width: w, child: Text(t, textAlign: TextAlign.center, style: s));
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Cy.borde)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(children: [
            const SizedBox(width: 22, child: Text('#', style: estilo)),
            const Expanded(child: Text('EQUIPO', style: estilo)),
            for (final c in ['PJ', 'G', 'E', 'P', 'DG']) celda(c, s: estilo),
            celda('PTS', w: 38, s: estilo),
          ]),
        ),
        for (final (i, f) in filas.indexed)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1), duration: Duration(milliseconds: 300 + i * 70), curve: Cy.salida,
            builder: (_, v, hijo) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: hijo)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: f.equipoId == miEquipoId ? Cy.lima.withValues(alpha: .18) : null,
                border: const Border(top: BorderSide(color: Cy.borde)),
              ),
              child: Row(children: [
                SizedBox(
                  width: 22,
                  child: Container(
                    width: 20, height: 20, alignment: Alignment.center,
                    decoration: BoxDecoration(color: i < clasifican ? Cy.tinta : Colors.transparent, borderRadius: BorderRadius.circular(6)),
                    child: Text('${f.posicion}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: i < clasifican ? Cy.lima : Cy.suave)),
                  ),
                ),
                const SizedBox(width: 4),
                Escudo(nombre: f.equipo, color: Cy.hex(f.color), tam: 22),
                const SizedBox(width: 8),
                Expanded(child: Text(f.equipo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                for (final v in [f.pj, f.pg, f.pe, f.pp]) celda('$v', s: const TextStyle(fontSize: 13)),
                celda(f.dg > 0 ? '+${f.dg}' : '${f.dg}', s: const TextStyle(fontSize: 13, color: Cy.suave)),
                celda('${f.pts}', w: 38, s: titulo(15)),
              ]),
            ),
          ),
      ]),
    );
  }
}
