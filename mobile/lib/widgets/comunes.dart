import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import 'marca.dart';

/// Logo de la marca (ver marca.dart).
class Logo extends StatelessWidget {
  const Logo({super.key, this.tam = 36});
  final double tam;
  @override
  Widget build(BuildContext context) => LogoMarca(tam: tam);
}

/// Etiqueta de estado de una reserva con su color.
class EstadoChip extends StatelessWidget {
  const EstadoChip(this.estado, {super.key});
  final String estado;
  @override
  Widget build(BuildContext context) {
    final (fondo, texto, nombre) = switch (estado) {
      'Pendiente' => (Cy.ambarClaro, Cy.ambar, 'Pendiente de pago'),
      'Confirmada' => (Cy.verdeClaro, Cy.verdeOsc, 'Confirmada'),
      'Completada' => (const Color(0xFFDBEAFE), const Color(0xFF1E40AF), 'Jugada'),
      'Llegó' => (const Color(0xFFDBEAFE), const Color(0xFF1E40AF), 'Llegó'),
      'NoAsistio' => (Cy.rojoClaro, Cy.rojo, 'No asististe'),
      'Expirada' => (const Color(0xFFF3F4F6), Cy.suave, 'Expirada'),
      _ => (const Color(0xFFF3F4F6), Cy.suave, estado),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
      child: Text(nombre, style: TextStyle(color: texto, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class Aviso extends StatelessWidget {
  const Aviso(this.texto, {super.key, this.tipo = 'error', this.icono});
  final String texto;
  final String tipo;
  final IconData? icono;
  @override
  Widget build(BuildContext context) {
    final (fondo, color) = switch (tipo) {
      'ok' => (Cy.verdeClaro, Cy.verdeOsc),
      'ambar' => (Cy.ambarClaro, const Color(0xFF7C2D12)),
      'gris' => (const Color(0xFFF3F4F6), const Color(0xFF1F2937)),
      _ => (Cy.rojoClaro, const Color(0xFF7F1D1D)),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (icono != null) ...[Icon(icono, color: color, size: 20), const SizedBox(width: 10)],
        Expanded(child: Text(texto, style: TextStyle(color: color, fontSize: 14, height: 1.35))),
      ]),
    );
  }
}

/// Aparición suave al montar: fundido + subida corta. Escalonable con [retraso].
class Aparecer extends StatefulWidget {
  const Aparecer({super.key, required this.child, this.retraso = Duration.zero});
  final Widget child;
  final Duration retraso;
  @override
  State<Aparecer> createState() => _AparecerState();
}

class _AparecerState extends State<Aparecer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Cy.salida);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.retraso, () { if (mounted) _c.forward(); });
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    return FadeTransition(
      opacity: _a,
      child: SlideTransition(position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(_a), child: widget.child),
    );
  }
}

/// Botón que se encoge un poco al presionar (respuesta táctil).
class Presionable extends StatefulWidget {
  const Presionable({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<Presionable> createState() => _PresionableState();
}

class _PresionableState extends State<Presionable> {
  bool _abajo = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => _abajo = true),
        onTapUp: (_) => setState(() => _abajo = false),
        onTapCancel: () => setState(() => _abajo = false),
        onTap: widget.onTap,
        child: AnimatedScale(scale: _abajo ? .97 : 1, duration: const Duration(milliseconds: 120), curve: Cy.salida, child: widget.child),
      );
}

void avisar(BuildContext context, String texto, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto), backgroundColor: error ? Cy.rojo : Cy.tinta));
}

/// Limita el ancho del contenido en tablets y web para que se lea como en el teléfono.
class Ancho extends StatelessWidget {
  const Ancho({super.key, required this.child, this.max = 640});
  final Widget child;
  final double max;
  @override
  Widget build(BuildContext context) => Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child));
}

/// Estrellas de calificación (solo lectura). [valor] de 0 a 5, admite medias.
class Estrellas extends StatelessWidget {
  const Estrellas(this.valor, {super.key, this.tam = 14, this.color = const Color(0xFFF5A524)});
  final double valor;
  final double tam;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(valor >= i ? Icons.star_rounded : valor >= i - .5 ? Icons.star_half_rounded : Icons.star_outline_rounded, size: tam, color: color),
      ]);
}

/// Foto de perfil redonda con iniciales si no hay foto.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.nombre, this.url, this.tam = 40});
  final String nombre;
  final String? url;
  final double tam;
  @override
  Widget build(BuildContext context) {
    final ini = nombre.trim().split(RegExp(r'\s+')).take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
    return Container(
      width: tam, height: tam,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF22A355), Cy.verdeOsc])),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: url == null
          ? Text(ini, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: tam * .38))
          : Image.network(url!, width: tam, height: tam, fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Text(ini, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: tam * .38))),
    );
  }
}

/// Tiembla un poco cuando cambia [clave] (para errores de formulario).
class Temblor extends StatefulWidget {
  const Temblor({super.key, required this.clave, required this.child});
  final Object? clave;
  final Widget child;
  @override
  State<Temblor> createState() => _TemblorState();
}

class _TemblorState extends State<Temblor> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
  @override
  void didUpdateWidget(Temblor old) {
    super.didUpdateWidget(old);
    if (widget.clave != null && widget.clave != old.clave && !MediaQuery.of(context).disableAnimations) _c.forward(from: 0);
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, hijo) {
          final t = _c.value;
          final dx = t == 0 || t == 1 ? 0.0 : 8 * (1 - t) * math.sin(t * math.pi * 6);
          return Transform.translate(offset: Offset(dx, 0), child: hijo);
        },
        child: widget.child,
      );
}

/// Ilustración del deporte, para complejos que aún no subieron foto.
String fotoDeporte(String? deporte) {
  final d = (deporte ?? '').toLowerCase();
  if (d.contains('futsal')) return 'assets/fotos/futsal.jpg';
  if (d.contains('fut')) return 'assets/fotos/futbol.jpg';
  if (d.contains('basq')) return 'assets/fotos/basquet.jpg';
  if (d.contains('vol')) return 'assets/fotos/voley.jpg';
  if (d.contains('tenis')) return 'assets/fotos/tenis.jpg';
  return 'assets/fotos/padel.jpg';
}

/// Foto del complejo (subida por el dueño) o la ilustración de su deporte.
class FotoComplejo extends StatelessWidget {
  const FotoComplejo({super.key, this.url, this.deporte, this.fit = BoxFit.cover});
  final String? url, deporte;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) => url == null
      ? Image.asset(fotoDeporte(deporte), fit: fit)
      : Image.network(url!, fit: fit, errorBuilder: (_, _, _) => Image.asset(fotoDeporte(deporte), fit: fit));
}

/// Botón principal de la marca: píldora tinta con la "pelota" lima a la derecha. La flecha avanza al presionar.
class BotonPrincipal extends StatefulWidget {
  const BotonPrincipal({super.key, required this.texto, required this.onTap, this.icono = Icons.arrow_forward_rounded, this.cargando = false, this.detalle});
  final String texto;
  final String? detalle;          // texto chico a la izquierda (ej. el total)
  final VoidCallback? onTap;
  final IconData icono;
  final bool cargando;
  @override
  State<BotonPrincipal> createState() => _BotonPrincipalState();
}

class _BotonPrincipalState extends State<BotonPrincipal> {
  bool _abajo = false;
  @override
  Widget build(BuildContext context) {
    final activo = widget.onTap != null && !widget.cargando;
    return Semantics(
      button: true, enabled: activo, label: widget.texto,
      child: GestureDetector(
        onTapDown: activo ? (_) => setState(() => _abajo = true) : null,
        onTapUp: activo ? (_) => setState(() => _abajo = false) : null,
        onTapCancel: () => setState(() => _abajo = false),
        onTap: activo ? () { HapticFeedback.selectionClick(); widget.onTap!(); } : null,
        child: AnimatedScale(
          scale: _abajo ? .975 : 1, duration: const Duration(milliseconds: 120), curve: Cy.salida,
          child: AnimatedContainer(
            duration: Cy.rapido, curve: Cy.salida,
            height: 58,
            padding: const EdgeInsets.only(left: 22, right: 7),
            decoration: BoxDecoration(
              color: activo || widget.cargando ? Cy.tinta : const Color(0xFFDDDBD2),
              borderRadius: BorderRadius.circular(20),
              boxShadow: activo ? const [BoxShadow(color: Color(0x330E1A13), blurRadius: 18, offset: Offset(0, 8))] : null,
            ),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.texto, style: titulo(17, color: activo || widget.cargando ? Colors.white : const Color(0xFF8E978F))),
                  if (widget.detalle != null)
                    Text(widget.detalle!, style: const TextStyle(color: Color(0xFF9DB0A3), fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
              ),
              AnimatedContainer(
                duration: Cy.rapido, curve: Cy.salida,
                width: 44, height: 44,
                decoration: BoxDecoration(shape: BoxShape.circle, color: activo || widget.cargando ? Cy.lima : const Color(0xFFCAC8BE)),
                child: widget.cargando
                    ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2.4, color: Cy.tinta))
                    : AnimatedSlide(
                        offset: _abajo ? const Offset(.18, 0) : Offset.zero, duration: const Duration(milliseconds: 160), curve: Cy.salida,
                        child: Icon(widget.icono, color: Cy.tinta, size: 22),
                      ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Selector de opciones con una "ficha" tinta que se desliza a la elegida.
class Segmentado<T> extends StatelessWidget {
  const Segmentado({super.key, required this.opciones, required this.valor, required this.onCambio, this.habilitada});
  final List<(T, String)> opciones;
  final T valor;
  final ValueChanged<T> onCambio;
  final bool Function(T)? habilitada;
  @override
  Widget build(BuildContext context) {
    final i = opciones.indexWhere((o) => o.$1 == valor).clamp(0, opciones.length - 1);
    return Container(
      height: 46, padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFEAE8E0), borderRadius: BorderRadius.circular(15)),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / opciones.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 260), curve: Cy.salida,
            left: w * i, top: 0, bottom: 0, width: w,
            child: Container(decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(11),
                boxShadow: const [BoxShadow(color: Color(0x260E1A13), blurRadius: 8, offset: Offset(0, 3))])),
          ),
          Row(children: [
            for (final (j, o) in opciones.indexed)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: (habilitada?.call(o.$1) ?? true) ? () { HapticFeedback.selectionClick(); onCambio(o.$1); } : null,
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: Cy.rapido,
                      style: TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14,
                        color: j == i ? Colors.white : (habilitada?.call(o.$1) ?? true) ? Cy.tinta : const Color(0xFFB4B8B0),
                      ),
                      child: Text(o.$2),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Barra de navegación flotante: píldora tinta; la pestaña elegida se vuelve una cápsula lima con su nombre.
class NavFlotante extends StatelessWidget {
  const NavFlotante({super.key, required this.items, required this.indice, required this.onCambio});
  final List<({IconData icono, IconData activo, String texto, int aviso})> items;
  final int indice;
  final ValueChanged<int> onCambio;
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                height: 66, padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(26),
                    boxShadow: const [BoxShadow(color: Color(0x400E1A13), blurRadius: 24, offset: Offset(0, 10))]),
                child: LayoutBuilder(builder: (context, c) {
                  // La elegida ocupa el doble que las demás; el ancho cambia con animación
                  final u = c.maxWidth / (items.length + 1);
                  return Row(children: [
                  for (final (i, it) in items.indexed)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 280), curve: Cy.salida,
                      width: i == indice ? u * 2 : u,
                      child: Semantics(
                        selected: i == indice, button: true, label: it.texto,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () { HapticFeedback.selectionClick(); onCambio(i); },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 280), curve: Cy.salida,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(color: i == indice ? Cy.lima : Colors.transparent, borderRadius: BorderRadius.circular(19)),
                            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Badge(
                                isLabelVisible: it.aviso > 0, label: Text('${it.aviso}'), backgroundColor: const Color(0xFFFF5A3C),
                                child: Icon(i == indice ? it.activo : it.icono, size: 22, color: i == indice ? Cy.tinta : const Color(0xB3FFFFFF)),
                              ),
                              Flexible(
                                child: AnimatedSize(
                                  duration: const Duration(milliseconds: 280), curve: Cy.salida,
                                  child: i == indice
                                      ? Padding(padding: const EdgeInsets.only(left: 8),
                                          child: Text(it.texto, maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                                              style: const TextStyle(color: Cy.tinta, fontWeight: FontWeight.w800, fontSize: 13)))
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]);
                }),
              ),
            ),
          ),
        ),
      );
}

/// Pelota del deporte (fútbol, básquet, vóley, tenis…) en vez de un punto de color.
IconData iconoDeporte(String nombre) {
  final d = nombre.toLowerCase();
  if (d.contains('basq') || d.contains('básq')) return Icons.sports_basketball_rounded;
  if (d.contains('vol') || d.contains('vól')) return Icons.sports_volleyball_rounded;
  if (d.contains('tenis') || d.contains('raquet') || d.contains('pádel') || d.contains('padel')) return Icons.sports_tennis_rounded;
  if (d.contains('hand')) return Icons.sports_handball_rounded;
  return Icons.sports_soccer_rounded;   // fútbol 5/7/11 y futsal
}

class PelotaDeporte extends StatelessWidget {
  const PelotaDeporte(this.deporte, {super.key, this.tam = 16, this.color = Cy.tinta});
  final String deporte;
  final double tam;
  final Color color;
  @override
  Widget build(BuildContext context) => Tooltip(message: deporte, child: Icon(iconoDeporte(deporte), size: tam, color: color));
}

/// Ficha elegible: blanca con texto tinta, o tinta con texto blanco cuando está elegida (siempre con contraste).
class FichaCy extends StatelessWidget {
  const FichaCy({super.key, required this.texto, required this.elegida, required this.onTap, this.deporte, this.icono});
  final String texto;
  final bool elegida;
  final VoidCallback onTap;
  final String? deporte;      // muestra la pelota de ese deporte
  final IconData? icono;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: () { HapticFeedback.selectionClick(); onTap(); },
        child: AnimatedContainer(
          duration: Cy.rapido, curve: Cy.salida,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: elegida ? Cy.tinta : Colors.white,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: elegida ? Cy.tinta : Cy.borde),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (deporte != null) ...[PelotaDeporte(deporte!, tam: 17, color: elegida ? Cy.lima : Cy.tinta), const SizedBox(width: 7)],
            if (icono != null) ...[Icon(icono, size: 16, color: elegida ? Cy.lima : Cy.tinta), const SizedBox(width: 6)],
            AnimatedDefaultTextStyle(
              duration: Cy.rapido,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: elegida ? Colors.white : Cy.tinta),
              child: Text(texto),
            ),
          ]),
        ),
      );
}


/// Mapa base limpio (Esri Light Gray): gris claro, sin ruido, para que resalten las canchas.
/// Va en dos capas: el fondo y encima los nombres de calles y zonas.
const teselasMapa = 'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}';
const teselasNombres = 'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Reference/MapServer/tile/{z}/{y}/{x}';
const creditoMapa = '© Esri · OpenStreetMap';

/// Las dos capas del mapa base, listas para poner en un FlutterMap.
List<Widget> capasMapa() => [
      TileLayer(urlTemplate: teselasMapa, maxNativeZoom: 16, userAgentPackageName: 'bo.canchaya.app'),
      TileLayer(urlTemplate: teselasNombres, maxNativeZoom: 16, userAgentPackageName: 'bo.canchaya.app'),
    ];
