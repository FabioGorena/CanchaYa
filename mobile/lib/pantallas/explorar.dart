import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../api.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'complejo.dart';

/// "Cerca" = a esta distancia o menos (en una ciudad como Cochabamba es una vuelta de 10 minutos en auto).
const _radioCerca = 3.0;

typedef _Filtros = ({double? precio, double? radio, int? hora, double? nota});

/// Mapa de complejos: buscador, filtros, "cerca de mí" y la lista debajo.
class Explorar extends StatefulWidget {
  const Explorar({super.key, required this.onReservado});
  final VoidCallback onReservado;
  @override
  State<Explorar> createState() => _ExplorarState();
}

class _ExplorarState extends State<Explorar> {
  final _mapa = MapController();
  final _buscar = TextEditingController();
  final _foco = FocusNode();
  List<Deporte> _deportes = [];
  List<ComplejoResumen> _complejos = [];
  int? _deporte;
  int? _resaltado;
  String? _error;
  bool _cargando = true;
  bool _cerca = false;           // modo "cerca de mí"
  // Filtros
  double? _precioMax;            // Bs por hora
  double? _radio;                // km, necesita la ubicación
  int? _horaLibre;               // hoy a esa hora con una cancha libre
  double? _notaMin;              // calificación mínima
  LatLng? _yo;

  int get _filtros => [_precioMax, _radio, _horaLibre, _notaMin].where((x) => x != null).length;

  /// Lo que se ve: lo que trajo la API, filtrado por el buscador y la calificación.
  List<ComplejoResumen> get _visibles {
    final q = _buscar.text.trim().toLowerCase();
    return _complejos.where((c) =>
        (q.isEmpty || '${c.nombre} ${c.direccion}'.toLowerCase().contains(q)) &&
        (_notaMin == null || (c.calificacion ?? 0) >= _notaMin!)).toList();
  }

  List<ComplejoResumen> get _cercanos => _visibles.where((c) => (c.distanciaKm ?? 99) <= _radioCerca).toList();

  @override
  void initState() {
    super.initState();
    Api.i.get('/api/deportes').then((d) => setState(() => _deportes = (d as List).map((x) => Deporte.json(x)).toList())).catchError((_) {});
    _buscar.addListener(() => setState(() {}));
    _cargar();
  }

  @override
  void dispose() { _buscar.dispose(); _foco.dispose(); super.dispose(); }

  Future<void> _cargar({bool encuadrar = true}) async {
    setState(() { _cargando = true; _error = null; });
    try {
      final q = <String, String>{
        if (_deporte != null) 'deporteId': '$_deporte',
        if (_yo != null) ...{'lat': '${_yo!.latitude}', 'lng': '${_yo!.longitude}'},
        if (_radio != null && _yo != null) 'radioKm': '$_radio',
        if (_precioMax != null) 'precioMax': '${_precioMax!.round()}',
        if (_horaLibre != null) ...{'fecha': hoyBolivia().toIso8601String().substring(0, 10), 'hora': '${_horaLibre.toString().padLeft(2, '0')}:00'},
      };
      final r = await Api.i.get('/api/complejos${q.isEmpty ? '' : '?${Uri(queryParameters: q).query}'}') as List;
      setState(() => _complejos = r.map((x) => ComplejoResumen.json(x)).toList());
      if (encuadrar) _cerca ? _irACercanos() : _encuadrar(_visibles.map((c) => LatLng(c.lat, c.lng)).toList());
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Centra el mapa en esos puntos (reintenta si el mapa aún no se dibujó).
  void _encuadrar(List<LatLng> puntos, [int intento = 0]) {
    if (puntos.isEmpty) return;
    try {
      if (puntos.length == 1) {
        _mapa.move(puntos.first, 15.5);
      } else {
        _mapa.fitCamera(CameraFit.coordinates(coordinates: puntos, padding: EdgeInsets.fromLTRB(60, _cerca ? 230 : 170, 60, 300), maxZoom: 16));
      }
    } catch (_) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && intento < 5) _encuadrar(puntos, intento + 1); });
    }
  }

  /// "Cerca de mí": te ubica, marca el más cercano y encuadra los que están a menos de 3 km.
  Future<void> _cercaDeMi() async {
    if (_cerca) { setState(() => _cerca = false); _encuadrar(_visibles.map((c) => LatLng(c.lat, c.lng)).toList()); return; }
    if (!await _ubicarme()) return;
    setState(() => _cerca = true);
    await _cargar();
  }

  void _irACercanos() {
    final yo = _yo;
    if (yo == null) return;
    final lista = _visibles..sort((a, b) => (a.distanciaKm ?? 99).compareTo(b.distanciaKm ?? 99));
    if (lista.isEmpty) { _mapa.move(yo, 14); return; }
    final cerca = _cercanos;
    // Si no hay nada a 3 km, igual se muestra el más cercano
    final mostrar = cerca.isEmpty ? [lista.first] : cerca;
    setState(() => _resaltado = lista.first.id);
    _encuadrar([yo, ...mostrar.map((c) => LatLng(c.lat, c.lng))]);
    HapticFeedback.lightImpact();
  }

  /// Pide la ubicación del teléfono (para ordenar por cercanía y filtrar por distancia).
  Future<bool> _ubicarme() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        if (mounted) avisar(context, 'Activa la ubicación para ver qué está cerca.', error: true);
        return false;
      }
      final pos = await Geolocator.getCurrentPosition();
      setState(() => _yo = LatLng(pos.latitude, pos.longitude));
      return true;
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo obtener tu ubicación.', error: true);
      return false;
    }
  }

  Future<void> _abrirFiltros() async {
    _foco.unfocus();
    final r = await showModalBottomSheet<_Filtros>(
      context: context, isScrollControlled: true,
      builder: (_) => _HojaFiltros(inicial: (precio: _precioMax, radio: _radio, hora: _horaLibre, nota: _notaMin)),
    );
    if (r == null) return;
    if (r.radio != null && _yo == null && !await _ubicarme()) return;
    setState(() { _precioMax = r.precio; _radio = r.radio; _horaLibre = r.hora; _notaMin = r.nota; });
    _cargar();
  }

  void _abrir(ComplejoResumen c) async {
    _foco.unfocus();
    setState(() => _resaltado = c.id);
    final reservo = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PantallaComplejo(id: c.id, nombre: c.nombre)));
    if (reservo == true) widget.onReservado();
  }

  @override
  Widget build(BuildContext context) {
    final visibles = _visibles;
    final masCercano = _cerca && visibles.isNotEmpty
        ? (visibles.toList()..sort((a, b) => (a.distanciaKm ?? 99).compareTo(b.distanciaKm ?? 99))).first
        : null;
    return Stack(children: [
      FlutterMap(
        mapController: _mapa,
        options: MapOptions(
          initialCenter: const LatLng(-17.3895, -66.1568), initialZoom: 13, // Cochabamba
          // Solo mover y hacer zoom: girar el mapa confunde más de lo que ayuda
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          onTap: (_, _) => _foco.unfocus(),
        ),
        children: [
          ...capasMapa(),
          // Radio de 3 km alrededor tuyo
          if (_cerca && _yo != null)
            CircleLayer(circles: [
              CircleMarker(point: _yo!, radius: _radioCerca * 1000, useRadiusInMeter: true,
                  color: Cy.lima.withValues(alpha: .12), borderColor: Cy.verde.withValues(alpha: .5), borderStrokeWidth: 1.5),
            ]),
          MarkerLayer(markers: [
            if (_yo != null)
              Marker(point: _yo!, width: 26, height: 26, child: const _PuntoYo()),
            for (final c in visibles)
              Marker(
                point: LatLng(c.lat, c.lng), width: 64, height: 80, alignment: Alignment.topCenter,
                child: GestureDetector(onTap: () => _abrir(c), child: _Pin(complejo: c, resaltado: _resaltado == c.id)),
              ),
          ]),
          const RichAttributionWidget(attributions: [TextSourceAttribution(creditoMapa)]),
        ],
      ),
      // Buscador + filtros arriba
      SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: _Buscador(controller: _buscar, foco: _foco, filtros: _filtros, onFiltros: _abrirFiltros),
          ),
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              children: [
                _Ficha(
                  texto: 'Cerca de mí', icono: _cerca ? Icons.near_me_rounded : Icons.near_me_outlined, elegida: _cerca, onTap: _cercaDeMi),
                _Ficha(texto: 'Todos', elegida: _deporte == null, onTap: () { setState(() => _deporte = null); _cargar(); }),
                for (final d in _deportes)
                  _Ficha(texto: d.nombre, deporte: d.nombre, elegida: _deporte == d.id, onTap: () { setState(() => _deporte = d.id); _cargar(); }),
              ],
            ),
          ),
          // El más cercano, con acceso directo
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Cy.salida,
            transitionBuilder: (h, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, -.2), end: Offset.zero).animate(a), child: h)),
            child: masCercano == null
                ? const SizedBox.shrink()
                : Padding(
                    key: ValueKey(masCercano.id),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: _MasCercano(c: masCercano, cuantos: _cercanos.length, onTap: () => _abrir(masCercano)),
                  ),
          ),
        ]),
      ),
      // Lista de complejos
      DraggableScrollableSheet(
        initialChildSize: .34, minChildSize: .14, maxChildSize: .88, snap: true,
        builder: (context, scroll) => Container(
          decoration: const BoxDecoration(color: Cy.fondo, borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [BoxShadow(color: Color(0x260E1A13), blurRadius: 24, offset: Offset(0, -4))]),
          child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
            Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: const Color(0xFFCFCCC1), borderRadius: BorderRadius.circular(9)))),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              AnimatedSwitcher(
                duration: Cy.rapido,
                child: Text(_cargando ? '…' : '${_cerca ? _cercanos.length : visibles.length}', key: ValueKey('$_cargando${visibles.length}$_cerca'), style: titulo(34)),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(_cerca ? 'a menos de ${_radioCerca.round()} km de ti' : visibles.length == 1 ? 'complejo para jugar' : 'complejos para jugar',
                    style: const TextStyle(color: Cy.suave, fontWeight: FontWeight.w600)),
              ),
            ]),
            const SizedBox(height: 12),
            if (_filtros > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  if (_precioMax != null) _Quitar('Hasta ${bs(_precioMax!)}/h', () { setState(() => _precioMax = null); _cargar(); }),
                  if (_notaMin != null) _Quitar('★ ${_notaMin!.toStringAsFixed(1)} o más', () => setState(() => _notaMin = null)),
                  if (_radio != null) _Quitar('A ${_radio!.round()} km', () { setState(() => _radio = null); _cargar(); }),
                  if (_horaLibre != null) _Quitar('Libre hoy ${_horaLibre.toString().padLeft(2, '0')}:00', () { setState(() => _horaLibre = null); _cargar(); }),
                ]),
              ),
            if (_error != null) ...[Aviso(_error!, icono: Icons.wifi_off), const SizedBox(height: 8), OutlinedButton(onPressed: _cargar, child: const Text('Reintentar'))],
            if (!_cargando && _error == null && visibles.isEmpty)
              Aviso(_buscar.text.isNotEmpty ? 'Ningún complejo se llama así.' : _filtros > 0 ? 'Ningún complejo cumple esos filtros. Prueba con otro horario o más distancia.' : 'No hay complejos con ese deporte todavía.', tipo: 'gris'),
            for (final (i, c) in (_cerca ? (visibles..sort((a, b) => (a.distanciaKm ?? 99).compareTo(b.distanciaKm ?? 99))) : visibles).indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Aparecer(retraso: Duration(milliseconds: 40 * i.clamp(0, 5)), child: _TarjetaComplejo(complejo: c, cercano: masCercano?.id == c.id, onTap: () => _abrir(c))),
              ),
          ]),
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ piezas

class _Buscador extends StatelessWidget {
  const _Buscador({required this.controller, required this.foco, required this.filtros, required this.onFiltros});
  final TextEditingController controller;
  final FocusNode foco;
  final int filtros;
  final VoidCallback onFiltros;
  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x220E1A13), blurRadius: 20, offset: Offset(0, 6))]),
        child: Row(children: [
          const SizedBox(width: 16),
          const Icon(Icons.search_rounded, color: Cy.tinta),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller, focusNode: foco, textInputAction: TextInputAction.search,
              style: const TextStyle(fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                hintText: 'Busca un complejo o zona', filled: false, isDense: true, contentPadding: EdgeInsets.zero,
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (_, _) => AnimatedSwitcher(
              duration: Cy.rapido,
              child: controller.text.isEmpty
                  ? const SizedBox(width: 4)
                  : IconButton(key: const ValueKey('x'), onPressed: controller.clear, icon: const Icon(Icons.close_rounded, size: 20), tooltip: 'Borrar'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Presionable(
              onTap: onFiltros,
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(15)),
                child: Badge(
                  isLabelVisible: filtros > 0, label: Text('$filtros', style: const TextStyle(color: Cy.tinta, fontWeight: FontWeight.w800)),
                  backgroundColor: Cy.lima, offset: const Offset(4, -4),
                  child: const Center(child: Icon(Icons.tune_rounded, color: Colors.white, size: 20)),
                ),
              ),
            ),
          ),
        ]),
      );
}

class _Ficha extends StatelessWidget {
  const _Ficha({required this.texto, required this.elegida, required this.onTap, this.icono, this.deporte});
  final String texto;
  final bool elegida;
  final VoidCallback onTap;
  final IconData? icono;
  final String? deporte;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Presionable(
          onTap: () { HapticFeedback.selectionClick(); onTap(); },
          child: AnimatedContainer(
            duration: Cy.rapido, curve: Cy.salida,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: elegida ? Cy.tinta : Colors.white,
              borderRadius: BorderRadius.circular(99),
              boxShadow: const [BoxShadow(color: Color(0x180E1A13), blurRadius: 10, offset: Offset(0, 3))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icono != null) ...[Icon(icono, size: 16, color: elegida ? Cy.lima : Cy.azul), const SizedBox(width: 6)],
              if (deporte != null) ...[PelotaDeporte(deporte!, tam: 17, color: elegida ? Cy.lima : Cy.tinta), const SizedBox(width: 6)],
              Text(texto, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: elegida ? Colors.white : Cy.tinta)),
            ]),
          ),
        ),
      );
}

class _Quitar extends StatelessWidget {
  const _Quitar(this.texto, this.onTap);
  final String texto;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
          decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(texto, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
            const SizedBox(width: 4),
            const Icon(Icons.close_rounded, size: 15, color: Cy.lima),
          ]),
        ),
      );
}

/// Tu posición: punto azul que late suave.
class _PuntoYo extends StatefulWidget {
  const _PuntoYo();
  @override
  State<_PuntoYo> createState() => _PuntoYoState();
}

class _PuntoYoState extends State<_PuntoYo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(alignment: Alignment.center, children: [
          Transform.scale(
            scale: 1 + _c.value * 1.4,
            child: Container(decoration: BoxDecoration(shape: BoxShape.circle, color: Cy.azul.withValues(alpha: .28 * (1 - _c.value)))),
          ),
          Container(width: 18, height: 18, decoration: BoxDecoration(color: Cy.azul, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3))),
        ]),
      );
}

/// Pin del mapa: la foto del complejo en un cuadrito con el precio debajo.
class _Pin extends StatelessWidget {
  const _Pin({required this.complejo, required this.resaltado});
  final ComplejoResumen complejo;
  final bool resaltado;
  @override
  Widget build(BuildContext context) {
    final c = complejo;
    final fondo = resaltado ? Cy.tinta : Colors.white;
    return AnimatedScale(
      scale: resaltado ? 1.1 : 1, duration: const Duration(milliseconds: 240), curve: Curves.easeOutBack, alignment: Alignment.bottomCenter,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedContainer(
          duration: Cy.rapido, curve: Cy.salida,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(13),
              boxShadow: const [BoxShadow(color: Color(0x400E1A13), blurRadius: 12, offset: Offset(0, 4))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 42, height: 38, child: FotoComplejo(url: c.fotoUrl, deporte: c.deportes.firstOrNull?.nombre)),
            ),
            const SizedBox(height: 2),
            Text(c.precioDesde == null ? 'Ver' : bs(c.precioDesde!),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10.5, color: resaltado ? Cy.lima : Cy.tinta)),
          ]),
        ),
        // Puntita del pin
        CustomPaint(size: const Size(10, 6), painter: _Puntita(fondo)),
      ]),
    );
  }
}

class _Puntita extends CustomPainter {
  _Puntita(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) => c.drawPath(Path()..moveTo(0, 0)..lineTo(s.width, 0)..lineTo(s.width / 2, s.height)..close(), Paint()..color = color);
  @override
  bool shouldRepaint(_Puntita o) => o.color != color;
}

/// Aviso flotante con el complejo más cercano.
class _MasCercano extends StatelessWidget {
  const _MasCercano({required this.c, required this.cuantos, required this.onTap});
  final ComplejoResumen c;
  final int cuantos;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Color(0x400E1A13), blurRadius: 18, offset: Offset(0, 6))]),
          child: Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 48, height: 48, child: FotoComplejo(url: c.fotoUrl, deporte: c.deportes.firstOrNull?.nombre))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('EL MÁS CERCANO · ${_distancia(c.distanciaKm)}', style: const TextStyle(color: Cy.lima, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
              Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(16, color: Colors.white)),
              Text(cuantos <= 1 ? 'No hay otro a menos de ${_radioCerca.round()} km' : '$cuantos complejos a menos de ${_radioCerca.round()} km',
                  style: const TextStyle(color: Color(0xFF9DB0A3), fontSize: 12)),
            ])),
            Container(width: 40, height: 40, decoration: const BoxDecoration(color: Cy.lima, shape: BoxShape.circle),
                child: const Icon(Icons.arrow_forward_rounded, color: Cy.tinta, size: 20)),
            const SizedBox(width: 4),
          ]),
        ),
      );
}

String _distancia(double? km) => km == null ? '' : km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

class _TarjetaComplejo extends StatelessWidget {
  const _TarjetaComplejo({required this.complejo, required this.onTap, this.cercano = false});
  final ComplejoResumen complejo;
  final VoidCallback onTap;
  final bool cercano;
  @override
  Widget build(BuildContext context) {
    final c = complejo;
    return Presionable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(24),
          border: Border.all(color: cercano ? Cy.tinta : Colors.transparent, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x0F0E1A13), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(width: 84, height: 84, child: FotoComplejo(url: c.fotoUrl, deporte: c.deportes.firstOrNull?.nombre)),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Hero(tag: 'complejo-${c.id}', child: Material(type: MaterialType.transparency,
                child: Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(17)))),
            const SizedBox(height: 3),
            Row(children: [
              if (c.calificacion != null) ...[
                const Icon(Icons.star_rounded, size: 15, color: Color(0xFFF5A524)),
                Text(' ${c.calificacion!.toStringAsFixed(1)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                Text(' (${c.resenas})', style: const TextStyle(color: Cy.suave, fontSize: 12)),
              ] else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(99)),
                  child: const Text('Nuevo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                ),
              if (c.distanciaKm != null) Text('  ·  ${_distancia(c.distanciaKm)}', style: const TextStyle(color: Cy.suave, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 3),
            Text(c.direccion, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cy.suave, fontSize: 12.5)),
            const SizedBox(height: 7),
            Row(children: [
              for (final d in {for (final d in c.deportes) iconoDeporte(d.nombre): d.nombre}.values.take(4))
                Padding(padding: const EdgeInsets.only(right: 3), child: PelotaDeporte(d, tam: 15, color: Cy.suave)),
              const SizedBox(width: 3),
              Flexible(child: Text(c.deportes.map((d) => d.nombre).take(3).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Cy.suave, fontWeight: FontWeight.w600))),
            ]),
          ])),
          const SizedBox(width: 8),
          if (c.precioDesde != null)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text('desde', style: TextStyle(fontSize: 11, color: Cy.suave)),
              Text(c.precioDesde!.round().toString(), style: titulo(22)),
              const Text('Bs/h', style: TextStyle(fontSize: 11, color: Cy.suave, fontWeight: FontWeight.w700)),
            ]),
          const SizedBox(width: 6),
        ]),
      ),
    );
  }
}

/// Hoja de filtros: precio máximo, calificación, distancia y una cancha libre a cierta hora de hoy.
class _HojaFiltros extends StatefulWidget {
  const _HojaFiltros({required this.inicial});
  final _Filtros inicial;
  @override
  State<_HojaFiltros> createState() => _HojaFiltrosState();
}

class _HojaFiltrosState extends State<_HojaFiltros> {
  // Una hora de cancha en Bolivia suele costar entre Bs 60 y 150; más de 200 es una cancha de fútbol 11 de noche
  static const _precioTope = 200.0;
  late double _precio = widget.inicial.precio ?? _precioTope;
  late double? _radio = widget.inicial.radio;
  late int? _hora = widget.inicial.hora;
  late double? _nota = widget.inicial.nota;
  // Las horas que ya empezaron no se pueden reservar: la primera opción es la próxima en punto
  final int _proxima = aBolivia(DateTime.now()).hour + 1;

  @override
  Widget build(BuildContext context) {
    final horas = [for (var h = _proxima; h <= 22; h++) h];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Filtros', style: titulo(26)),
          const SizedBox(height: 18),
          Row(children: [
            const _Rotulo('Precio por hora'),
            const Spacer(),
            AnimatedSwitcher(duration: const Duration(milliseconds: 120),
                child: Text(_precio >= _precioTope ? 'Cualquiera' : 'Hasta ${bs(_precio)}', key: ValueKey(_precio), style: titulo(17))),
          ]),
          Slider(value: _precio, min: 40, max: _precioTope, divisions: 16, onChanged: (v) => setState(() => _precio = v)),
          const SizedBox(height: 10),
          const _Rotulo('Calificación'),
          const SizedBox(height: 8),
          Segmentado<double?>(
            opciones: const [(null, 'Todas'), (3.5, '3.5+'), (4.0, '4+'), (4.5, '4.5+')],
            valor: _nota, onCambio: (v) => setState(() => _nota = v),
          ),
          const SizedBox(height: 16),
          const _Rotulo('Distancia'),
          const SizedBox(height: 8),
          Segmentado<double?>(
            opciones: const [(null, 'Todas'), (1.0, '1 km'), (3.0, '3 km'), (5.0, '5 km'), (10.0, '10 km')],
            valor: _radio, onCambio: (v) => setState(() => _radio = v),
          ),
          const SizedBox(height: 16),
          const _Rotulo('Con cancha libre hoy'),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              _Opcion('Cualquier hora', _hora == null, () => setState(() => _hora = null)),
              for (final h in horas) _Opcion(h == _proxima ? 'Próxima · $h:00' : '$h:00', _hora == h, () => setState(() => _hora = h)),
            ]),
          ),
          if (horas.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Por hoy ya no quedan horas para reservar.', style: TextStyle(color: Cy.suave, fontSize: 12))),
          const SizedBox(height: 22),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop<_Filtros>(context, (precio: null, radio: null, hora: null, nota: null)), child: const Text('Limpiar'))),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: BotonPrincipal(
              texto: 'Aplicar',
              onTap: () => Navigator.pop<_Filtros>(context, (precio: _precio >= _precioTope ? null : _precio, radio: _radio, hora: _hora, nota: _nota)),
            )),
          ]),
        ]),
      ),
    );
  }
}

class _Rotulo extends StatelessWidget {
  const _Rotulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Text(t.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: Cy.suave));
}

class _Opcion extends StatelessWidget {
  const _Opcion(this.texto, this.elegida, this.onTap);
  final String texto;
  final bool elegida;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Presionable(
          onTap: () { HapticFeedback.selectionClick(); onTap(); },
          child: AnimatedContainer(
            duration: Cy.rapido, curve: Cy.salida,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: elegida ? Cy.tinta : Colors.white, borderRadius: BorderRadius.circular(13),
              border: Border.all(color: elegida ? Cy.tinta : Cy.borde),
            ),
            child: Text(texto, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: elegida ? Colors.white : Cy.tinta)),
          ),
        ),
      );
}
