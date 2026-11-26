import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../tema.dart';
import 'comunes.dart';
import 'marca.dart';


/// Resultado de elegir la ubicación: el punto y, si se pudo, una dirección sugerida.
typedef Ubicacion = ({LatLng punto, String? direccion});

/// Vista previa del mapa con el pin; al tocarla se abre el selector a pantalla completa.
class VistaUbicacion extends StatelessWidget {
  const VistaUbicacion({super.key, required this.punto, required this.onCambio});
  final LatLng punto;
  final ValueChanged<Ubicacion> onCambio;

  @override
  Widget build(BuildContext context) => Presionable(
        onTap: () async {
          final r = await Navigator.of(context).push<Ubicacion>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => SelectorUbicacion(inicial: punto)));
          if (r != null) onCambio(r);
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 170,
            child: Stack(children: [
              IgnorePointer(
                child: FlutterMap(
                  key: ValueKey(punto),
                  options: MapOptions(initialCenter: punto, initialZoom: 16, interactionOptions: const InteractionOptions(flags: InteractiveFlag.none)),
                  children: [
                    ...capasMapa(),
                    MarkerLayer(markers: [Marker(point: punto, width: 34, height: 40, alignment: Alignment.topCenter, child: const LogoMarca(tam: 34))]),
                  ],
                ),
              ),
              Positioned(
                left: 10, right: 10, bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10)]),
                  child: const Row(children: [
                    Icon(Icons.edit_location_alt_rounded, color: Cy.verde, size: 20),
                    SizedBox(width: 8),
                    Expanded(child: Text('Cambiar ubicación en el mapa', style: TextStyle(fontWeight: FontWeight.w700))),
                    Icon(Icons.chevron_right, color: Cy.suave),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// Selector a pantalla completa: el pin queda fijo en el centro y se mueve el mapa por debajo.
class SelectorUbicacion extends StatefulWidget {
  const SelectorUbicacion({super.key, required this.inicial});
  final LatLng inicial;
  @override
  State<SelectorUbicacion> createState() => _SelectorUbicacionState();
}

class _SelectorUbicacionState extends State<SelectorUbicacion> {
  final _mapa = MapController();
  final _buscar = TextEditingController();
  late LatLng _centro = widget.inicial;
  bool _moviendo = false;
  String? _direccion;
  List<Map<String, dynamic>> _resultados = [];
  Timer? _espera;

  @override
  void initState() { super.initState(); _inversa(); }

  @override
  void dispose() { _espera?.cancel(); _buscar.dispose(); super.dispose(); }

  /// Dirección del punto del centro (OpenStreetMap / Nominatim).
  void _inversa() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 500), () async {
      try {
        final r = await http.get(Uri.parse('https://nominatim.openstreetmap.org/reverse?format=json&zoom=18&accept-language=es&lat=${_centro.latitude}&lon=${_centro.longitude}'));
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        final a = (j['address'] as Map?) ?? {};
        final partes = [a['road'], a['house_number'], a['suburb'] ?? a['neighbourhood']].whereType<String>().toList();
        if (mounted) setState(() => _direccion = partes.isEmpty ? (j['display_name'] as String?)?.split(',').take(2).join(',') : partes.join(' '));
      } catch (_) {}
    });
  }

  Future<void> _buscarLugar(String q) async {
    if (q.trim().length < 3) { setState(() => _resultados = []); return; }
    try {
      final r = await http.get(Uri.parse('https://nominatim.openstreetmap.org/search?format=json&limit=5&countrycodes=bo&accept-language=es&q=${Uri.encodeQueryComponent(q)}'));
      setState(() => _resultados = (jsonDecode(r.body) as List).cast<Map<String, dynamic>>());
    } catch (_) {}
  }

  void _ir(LatLng p, {double zoom = 17}) {
    _mapa.move(p, zoom);
    setState(() { _centro = p; _resultados = []; });
    _inversa();
  }

  Future<void> _miUbicacion() async {
    try {
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) permiso = await Geolocator.requestPermission();
      if (permiso == LocationPermission.denied || permiso == LocationPermission.deniedForever) {
        if (mounted) avisar(context, 'Activa el permiso de ubicación para usar esto.', error: true);
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      _ir(LatLng(p.latitude, p.longitude));
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo obtener tu ubicación.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _mapa,
          options: MapOptions(
            initialCenter: widget.inicial, initialZoom: 17,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onPositionChanged: (pos, gesto) {
              _centro = pos.center;
              if (gesto && !_moviendo) setState(() => _moviendo = true);
            },
            onMapEvent: (e) {
              if (e is MapEventMoveEnd || e is MapEventFlingAnimationEnd || e is MapEventDoubleTapZoomEnd) {
                if (_moviendo) { setState(() => _moviendo = false); HapticFeedback.selectionClick(); }
                _inversa();
              }
            },
          ),
          children: [
            ...capasMapa(),
            const RichAttributionWidget(attributions: [TextSourceAttribution(creditoMapa)]),
          ],
        ),
        // Pin fijo en el centro: se levanta mientras arrastras y baja al soltar
        IgnorePointer(
          child: Center(
            child: Transform.translate(
              offset: const Offset(0, -24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedSlide(
                  offset: _moviendo ? const Offset(0, -.25) : Offset.zero,
                  duration: const Duration(milliseconds: 220), curve: Cy.salida,
                  child: AnimatedScale(scale: _moviendo ? 1.08 : 1, duration: const Duration(milliseconds: 220), curve: Cy.salida, child: const LogoMarca(tam: 46)),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220), curve: Cy.salida,
                  width: _moviendo ? 18 : 10, height: 5,
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: _moviendo ? .15 : .3), borderRadius: BorderRadius.circular(9)),
                ),
              ]),
            ),
          ),
        ),
        // Buscador
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Material(
                elevation: 3, borderRadius: BorderRadius.circular(16), shadowColor: Colors.black26,
                child: Row(children: [
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded), tooltip: 'Cerrar'),
                  Expanded(
                    child: TextField(
                      controller: _buscar,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(hintText: 'Buscar calle, zona o lugar', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
                      onChanged: (v) { _espera?.cancel(); _espera = Timer(const Duration(milliseconds: 450), () => _buscarLugar(v)); },
                      onSubmitted: _buscarLugar,
                    ),
                  ),
                  const SizedBox(width: 8),
                ]),
              ),
              AnimatedSize(
                duration: Cy.rapido, curve: Cy.salida,
                child: _resultados.isEmpty ? const SizedBox(width: double.infinity) : Container(
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12)]),
                  child: Column(children: [
                    for (final r in _resultados)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.place_outlined),
                        title: Text((r['display_name'] as String).split(',').take(3).join(','), maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () { FocusScope.of(context).unfocus(); _ir(LatLng(double.parse(r['lat']), double.parse(r['lon']))); },
                      ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        // Confirmar
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24)), boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 20)]),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Icon(Icons.place_rounded, color: Cy.verde),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: Cy.rapido,
                      layoutBuilder: (actual, previos) => Stack(alignment: Alignment.centerLeft, children: [...previos, ?actual]),
                      child: Text(_moviendo ? 'Suelta en la puerta del complejo…' : _direccion ?? 'Mueve el mapa hasta tu complejo',
                          key: ValueKey('$_moviendo$_direccion'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                  ),
                  IconButton.filledTonal(onPressed: _miUbicacion, icon: const Icon(Icons.my_location_rounded), tooltip: 'Mi ubicación'),
                ]),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _moviendo ? null : () => Navigator.pop<Ubicacion>(context, (punto: _centro, direccion: _direccion)),
                  child: const Text('Confirmar ubicación'),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
