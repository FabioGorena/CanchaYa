import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../sesion.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';
import '../../tiempo_real.dart';
import 'escanear.dart';
import 'gestion.dart';
import 'hoy.dart';
import 'pagos.dart';

/// App para el dueño y el personal: reservas del día, pagos por validar, check-in con QR.
class InicioComplejo extends StatefulWidget {
  const InicioComplejo({super.key});
  @override
  State<InicioComplejo> createState() => _InicioComplejoState();
}

class _InicioComplejoState extends State<InicioComplejo> {
  int _i = 0;
  List<ComplejoPersonal> _complejos = [];
  ComplejoPersonal? _actual;
  int _pagos = 0;
  String? _error;
  final _hoy = GlobalKey<HoyState>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await Api.i.get('/api/admin/mis-complejos') as List;
      final lista = r.map((x) => ComplejoPersonal.json(x)).toList();
      setState(() { _complejos = lista; _actual = lista.isEmpty ? null : lista.first; });
      _contarPagos();
      _escuchar();
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  StreamSubscription<Cambio>? _vivo;

  // El número de pagos por revisar se actualiza solo cuando llega un comprobante
  void _escuchar() {
    _vivo?.cancel();
    if (_actual != null) _vivo = TiempoReal.i.escuchar(complejoId: _actual!.id, tipos: {'pagos', 'reservas'}, alCambiar: _contarPagos);
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  Future<void> _contarPagos() async {
    if (_actual == null) return;
    try {
      final p = await Api.i.get('/api/admin/complejos/${_actual!.id}/pagos/pendientes') as List;
      if (mounted) setState(() => _pagos = p.length);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Scaffold(body: SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Aviso(_error!))));
    if (_actual == null) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_complejos.isEmpty && _error == null) ...[
                const Icon(Icons.storefront_outlined, size: 56, color: Cy.borde),
                const SizedBox(height: 12),
                const Text('Aún no tienes un complejo', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('Regístralo desde el panel web. Mientras tanto puedes usar la app como cliente.', textAlign: TextAlign.center, style: TextStyle(color: Cy.suave)),
                const SizedBox(height: 20),
                FilledButton(onPressed: () => Sesion.i.cambiarModoCliente(true), child: const Text('Usar como cliente')),
                TextButton(onPressed: Sesion.i.salir, child: const Text('Cerrar sesión')),
              ],
            ]),
          ),
        ),
      );
    }
    final c = _actual!;
    final paginas = [
      Hoy(key: _hoy, complejo: c),
      PagosStaff(complejo: c, onCambio: _contarPagos),
      // La cámara solo se enciende mientras esta pestaña está abierta (privacidad y batería)
      _i == 2 ? Escanear(complejo: c, onCheckin: () => _hoy.currentState?.cargar()) : const SizedBox.shrink(),
      Gestion(complejo: c, complejos: _complejos, onCambiar: (x) { setState(() => _actual = x); _contarPagos(); _escuchar(); }),
    ];
    return Scaffold(
      body: IndexedStack(index: _i, children: paginas),
      bottomNavigationBar: NavFlotante(
        indice: _i,
        onCambio: (i) {
          setState(() => _i = i);
          if (i == 0) _hoy.currentState?.cargar();
          _contarPagos();
        },
        items: [
          (icono: Icons.calendar_today_outlined, activo: Icons.calendar_today_rounded, texto: 'Hoy', aviso: 0),
          (icono: Icons.receipt_long_outlined, activo: Icons.receipt_long_rounded, texto: 'Pagos', aviso: _pagos),
          (icono: Icons.qr_code_scanner_rounded, activo: Icons.qr_code_scanner_rounded, texto: 'Check-in', aviso: 0),
          (icono: Icons.tune_outlined, activo: Icons.tune_rounded, texto: 'Gestión', aviso: 0),
        ],
      ),
    );
  }
}
