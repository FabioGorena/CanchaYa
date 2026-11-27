import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';

typedef _Resultado = ({bool ok, String titulo, String detalle});

/// Check-in: escanea el QR del ticket del cliente (o escribe el código).
/// Lee un solo código por vez: al detectar uno pausa la cámara, muestra el resultado y luego sigue.
class Escanear extends StatefulWidget {
  const Escanear({super.key, required this.complejo, required this.onCheckin});
  final ComplejoPersonal complejo;
  final VoidCallback onCheckin;
  @override
  State<Escanear> createState() => _EscanearState();
}

class _EscanearState extends State<Escanear> {
  final _camara = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [BarcodeFormat.qrCode]);
  final _codigo = TextEditingController();
  bool _ocupado = false;            // procesando o mostrando un resultado: se ignoran nuevas lecturas
  bool _camaraLista = true;
  String? _ultimo;                  // último código leído y cuándo, para no repetir
  DateTime _cuando = DateTime(2000);
  _Resultado? _resultado;
  Timer? _seguir;

  @override
  void dispose() { _seguir?.cancel(); _camara.dispose(); _codigo.dispose(); super.dispose(); }

  void _detectado(BarcodeCapture c) {
    final v = c.barcodes.firstOrNull?.rawValue;
    if (v != null) _checkin(v);
  }

  Future<void> _checkin(String texto) async {
    final codigo = texto.trim().toUpperCase();
    if (codigo.length < 4 || _ocupado) return;
    if (codigo == _ultimo && DateTime.now().difference(_cuando) < const Duration(seconds: 8)) return;
    _ultimo = codigo;
    _cuando = DateTime.now();
    setState(() { _ocupado = true; _resultado = null; });
    unawaited(_camara.stop().catchError((_) {}));
    try {
      final r = await Api.i.post('/api/admin/checkin', {'codigo': codigo});
      HapticFeedback.mediumImpact();
      _mostrar((ok: true, titulo: '¡Bienvenido, ${r['cliente']}!', detalle: '${r['cancha']} · ${hhmm(DateTime.parse(r['inicio']))} a ${hhmm(DateTime.parse(r['fin']))}'));
      _codigo.clear();
      widget.onCheckin();
    } on ApiError catch (e) {
      HapticFeedback.heavyImpact();
      _mostrar((ok: false, titulo: 'No se pudo registrar', detalle: e.mensaje));
    }
  }

  void _mostrar(_Resultado r) {
    if (!mounted) return;
    setState(() => _resultado = r);
    _seguir?.cancel();
    // Un ingreso correcto se cierra solo; un error espera a que lo leas
    if (r.ok) _seguir = Timer(const Duration(seconds: 4), _siguiente);
  }

  void _siguiente() {
    _seguir?.cancel();
    if (!mounted) return;
    setState(() { _resultado = null; _ocupado = false; });
    if (_camaraLista) _camara.start().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final res = _resultado;
    return Scaffold(
      appBar: AppBar(title: Text('Check-in', style: titulo(22))),
      body: Ancho(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          const Text('Apunta la cámara al QR del ticket del cliente.', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(fit: StackFit.expand, children: [
                if (_camaraLista)
                  MobileScanner(
                    controller: _camara,
                    onDetect: _detectado,
                    errorBuilder: (context, error) {
                      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _camaraLista = false); });
                      return const SizedBox();
                    },
                  )
                else
                  Container(
                    color: Cy.tinta,
                    padding: const EdgeInsets.all(24),
                    child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.no_photography_outlined, color: Colors.white70, size: 48),
                      SizedBox(height: 10),
                      Text('No se pudo abrir la cámara.\nDa permiso a la app o escribe el código abajo.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                    ]),
                  ),
                if (_camaraLista && res == null)
                  Center(child: _Marco(activo: !_ocupado)),
                if (_ocupado && res == null)
                  Container(color: Colors.black45, child: const Center(child: CircularProgressIndicator(color: Colors.white))),
                // Resultado encima de la cámara: imposible no verlo
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Cy.salida,
                  transitionBuilder: (w, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: w)),
                  child: res == null ? const SizedBox.shrink(key: ValueKey('nada')) : _Tarjeta(key: ValueKey(res), r: res, onSiguiente: _siguiente),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _codigo, textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'O escribe el código', hintText: 'CY-7F3K9Q'),
                onSubmitted: (v) { _ultimo = null; _checkin(v); },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(height: 56, child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(90, 56)), onPressed: _ocupado ? null : () { _ultimo = null; _checkin(_codigo.text); }, child: const Text('Listo'))),
          ]),
        ]),
      ),
    );
  }
}

/// Marco guía que respira suave mientras espera un código.
class _Marco extends StatefulWidget {
  const _Marco({required this.activo});
  final bool activo;
  @override
  State<_Marco> createState() => _MarcoState();
}

class _MarcoState extends State<_Marco> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  @override
  void dispose() { _a.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final quieto = MediaQuery.of(context).disableAnimations;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, _) => Transform.scale(
        scale: quieto ? 1 : 1 + .025 * Curves.easeInOut.transform(_a.value),
        child: Container(width: 220, height: 220, decoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: widget.activo ? .95 : .4), width: 3), borderRadius: BorderRadius.circular(28))),
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({super.key, required this.r, required this.onSiguiente});
  final _Resultado r;
  final VoidCallback onSiguiente;
  @override
  Widget build(BuildContext context) {
    return Container(
      color: (r.ok ? Cy.verde : Cy.rojo).withValues(alpha: .94),
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(r.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: Colors.white, size: 72),
        const SizedBox(height: 12),
        Text(r.titulo, textAlign: TextAlign.center, style: titulo(24, color: Colors.white)),
        const SizedBox(height: 6),
        Text(r.detalle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35)),
        const SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: r.ok ? Cy.verde : Cy.rojo, minimumSize: const Size(200, 48)),
          onPressed: onSiguiente,
          child: const Text('Escanear otro'),
        ),
      ]),
    );
  }
}
