import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../sesion.dart';
import '../../tema.dart';
import '../../tiempo_real.dart';
import '../../widgets/comunes.dart';
import '../../widgets/selector_ubicacion.dart';
import '../torneos/torneos_complejo.dart';
import 'editor_plano.dart';

const _superficies = {
  'cesped_sintetico': 'Césped sintético', 'cesped_natural': 'Césped natural', 'parquet': 'Parquet',
  'cemento': 'Cemento', 'arcilla': 'Arcilla', 'arena': 'Arena', 'goma': 'Goma',
};
const _diasLargos = ['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
String _h(int h) => '${h.toString().padLeft(2, '0')}:00';

/// Pestaña "Gestión": todo lo del complejo desde el celular.
class Gestion extends StatefulWidget {
  const Gestion({super.key, required this.complejo, required this.complejos, required this.onCambiar});
  final ComplejoPersonal complejo;
  final List<ComplejoPersonal> complejos;
  final void Function(ComplejoPersonal) onCambiar;
  @override
  State<Gestion> createState() => _GestionState();
}

class _GestionState extends State<Gestion> {
  CuentaComplejo? _cuenta;
  StreamSubscription<Cambio>? _vivo;
  bool get _dueno => Sesion.i.usuario?.rol == 'admin' || Sesion.i.usuario?.rol == 'superadmin';

  @override
  void initState() { super.initState(); _cargar(); _escuchar(); }

  @override
  void didUpdateWidget(covariant Gestion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.complejo.id != widget.complejo.id) { _cargar(); _escuchar(); }
  }

  void _escuchar() {
    _vivo?.cancel();
    if (_dueno) _vivo = TiempoReal.i.escuchar(complejoId: widget.complejo.id, tipos: {'cuenta'}, alCambiar: _cargar);
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  Future<void> _cargar() async {
    if (Sesion.i.usuario?.rol != 'admin') return;
    try {
      final c = CuentaComplejo.json(await Api.i.get('/api/admin/complejos/${widget.complejo.id}/cuenta'));
      if (mounted) setState(() => _cuenta = c);
    } catch (_) {}
  }

  void _ir(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));

  @override
  Widget build(BuildContext context) {
    final u = Sesion.i.usuario!;
    final c = widget.complejo;
    final cuenta = _cuenta;
    final opciones = <(_Opcion, bool)>[
      (_Opcion(Icons.edit_calendar_rounded, 'Reserva manual', 'Para quien llama o viene en persona', () => _hoja(_ReservaManual(complejoId: c.id))), true),
      (_Opcion(Icons.block_rounded, 'Bloquear horario', 'Mantenimiento, lluvia, evento privado', () => _hoja(_Bloqueo(complejoId: c.id))), true),
      (_Opcion(Icons.sports_soccer_rounded, 'Canchas y precios', 'Deportes, precios y horario de atención', () => _ir(_Canchas(complejoId: c.id))), _dueno),
      (_Opcion(Icons.map_rounded, 'Plano del complejo', 'Ubica canchas, parqueo, baños… en una pizarra libre', () => _ir(EditorPlano(complejoId: c.id))), _dueno),
      (_Opcion(Icons.storefront_rounded, 'Datos del complejo', 'Foto, ubicación en el mapa, reglas y QR de cobro', () => _ir(_Datos(complejoId: c.id))), _dueno),
      (_Opcion(Icons.groups_rounded, 'Equipo', 'Recepcionistas que usan la app', () => _ir(_Equipo(complejoId: c.id))), _dueno),
      (_Opcion(Icons.emoji_events_rounded, 'Torneos', 'Organiza torneos y responde las propuestas', () => _ir(TorneosComplejo(complejoId: c.id))), true),
      (_Opcion(Icons.qr_code_2_rounded, 'QR para clientes', 'Que te encuentren y reserven directo', () => _ir(_QrClientes(complejo: c))), true),
      (_Opcion(Icons.account_balance_wallet_rounded, 'Cuenta con CanchaYa', 'Comisiones y pagos', () => _ir(_Cuenta(complejoId: c.id))), u.rol == 'admin'),
    ].where((x) => x.$2).map((x) => x.$1).toList();

    return Scaffold(
      appBar: AppBar(title: Text('Gestión', style: titulo(22))),
      body: Ancho(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          Aparecer(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [Cy.verdeOsc, Cy.verde], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(padding: const EdgeInsets.all(2), decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle), child: Avatar(nombre: u.nombre, url: u.fotoUrl, tam: 38)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(u.nombre, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    Text(u.rol == 'admin' ? 'Dueño' : u.rol == 'superadmin' ? 'Superadmin' : 'Personal', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ])),
                ]),
                const SizedBox(height: 14),
                if (widget.complejos.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                    child: DropdownButton<int>(
                      value: c.id, isExpanded: true, underline: const SizedBox(),
                      items: [for (final x in widget.complejos) DropdownMenuItem(value: x.id, child: Text(x.nombre))],
                      onChanged: (id) => widget.onCambiar(widget.complejos.firstWhere((x) => x.id == id)),
                    ),
                  )
                else
                  Text(c.nombre, style: titulo(22, color: Colors.white)),
                if (cuenta != null) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    _dato('Comisión acumulada', bs(cuenta.porLiquidar)),
                    _dato('Por pagar', bs(cuenta.adeudado)),
                  ]),
                  if (cuenta.tieneVencidas) ...[const SizedBox(height: 10), const Aviso('Tienes un pago de comisiones vencido.', icono: Icons.warning_amber_rounded)],
                ],
              ]),
            ),
          ),
          const SizedBox(height: 16),
          for (final (i, o) in opciones.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Aparecer(
                retraso: Duration(milliseconds: 40 + 35 * i),
                child: Presionable(
                  onTap: o.accion,
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      leading: Container(width: 42, height: 42, decoration: BoxDecoration(color: Cy.verdeClaro, borderRadius: BorderRadius.circular(12)), child: Icon(o.icono, color: Cy.verde)),
                      title: Text(o.titulo, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(o.detalle),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton.tonalIcon(onPressed: () => Sesion.i.cambiarModoCliente(true), icon: const Icon(Icons.sports_soccer), label: const Text('Reservar como cliente')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: Sesion.i.salir, icon: const Icon(Icons.logout), label: const Text('Cerrar sesión')),
        ]),
      ),
    );
  }

  Widget _dato(String t, String v) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        Text(v, style: titulo(22, color: Colors.white)),
      ]));

  Future<void> _hoja(Widget w) => showModalBottomSheet(context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true, backgroundColor: Colors.white, builder: (_) => w);
}

class _Opcion {
  _Opcion(this.icono, this.titulo, this.detalle, this.accion);
  final IconData icono;
  final String titulo, detalle;
  final VoidCallback accion;
}

// ------------------------------------------------------------------ formularios cortos

/// Carga las canchas del complejo una vez para los formularios.
mixin _ConCanchas<T extends StatefulWidget> on State<T> {
  List<Cancha> canchas = [];
  Future<void> cargarCanchas(int complejoId) async {
    final c = ComplejoDetalle.json(await Api.i.get('/api/complejos/$complejoId'));
    if (mounted) setState(() => canchas = c.canchas);
  }
}

class _ReservaManual extends StatefulWidget {
  const _ReservaManual({required this.complejoId});
  final int complejoId;
  @override
  State<_ReservaManual> createState() => _ReservaManualState();
}

class _ReservaManualState extends State<_ReservaManual> with _ConCanchas {
  int? _cancha, _deporte;
  DateTime _dia = hoyBolivia();
  int _hora = 19, _horas = 1;
  final _nombre = TextEditingController();
  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    cargarCanchas(widget.complejoId).then((_) { if (canchas.isNotEmpty) setState(() { _cancha = canchas.first.id; _deporte = canchas.first.deportes.first.deporteId; }); });
  }

  Future<void> _guardar() async {
    setState(() { _ocupado = true; _error = null; });
    try {
      await Api.i.post('/api/admin/reservas', {
        'canchaId': _cancha, 'deporteId': _deporte, 'inicio': isoBolivia(_dia, _hora), 'fin': isoBolivia(_dia, _hora + _horas),
        'nombreCliente': _nombre.text.trim().isEmpty ? null : _nombre.text.trim(),
      });
      if (mounted) { Navigator.pop(context); avisar(context, 'Reserva guardada y confirmada.'); }
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = canchas.where((x) => x.id == _cancha).firstOrNull;
    return _Formulario(
      encabezado: 'Reserva manual',
      sub: 'Queda confirmada y el adelanto se registra como pagado en efectivo.',
      error: _error,
      boton: 'Guardar reserva', ocupado: _ocupado || k == null, onGuardar: _guardar,
      hijos: [
        if (canchas.isEmpty) const LinearProgressIndicator(),
        if (canchas.isNotEmpty) ...[
          DropdownButtonFormField<int>(initialValue: _cancha, decoration: const InputDecoration(labelText: 'Cancha'),
              items: [for (final c in canchas) DropdownMenuItem(value: c.id, child: Text(c.nombre))],
              onChanged: (v) => setState(() { _cancha = v; _deporte = canchas.firstWhere((x) => x.id == v).deportes.first.deporteId; })),
          if (k != null && k.deportes.length > 1)
            DropdownButtonFormField<int>(initialValue: _deporte, decoration: const InputDecoration(labelText: 'Deporte'),
                items: [for (final d in k.deportes) DropdownMenuItem(value: d.deporteId, child: Text('${d.deporte} · ${bs(d.precioBase)}/h'))],
                onChanged: (v) => setState(() => _deporte = v)),
          _SelectorDia(dia: _dia, onCambio: (d) => setState(() => _dia = d)),
          Row(children: [
            Expanded(child: _horaDrop('Desde', _hora, List.generate(15, (i) => 8 + i), (v) => setState(() => _hora = v))),
            const SizedBox(width: 10),
            Expanded(child: _horaDrop('Horas', _horas, [1, 2, 3, 4], (v) => setState(() => _horas = v), etiqueta: (v) => '$v h')),
          ]),
          TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre del cliente', hintText: 'Ej.: Equipo Los Tigres')),
        ],
      ],
    );
  }
}

class _Bloqueo extends StatefulWidget {
  const _Bloqueo({required this.complejoId});
  final int complejoId;
  @override
  State<_Bloqueo> createState() => _BloqueoState();
}

class _BloqueoState extends State<_Bloqueo> with _ConCanchas {
  int? _cancha;
  DateTime _dia = hoyBolivia();
  int _desde = 17, _hasta = 19;
  final _motivo = TextEditingController();
  String? _error;
  bool _ocupado = false;

  @override
  void initState() { super.initState(); cargarCanchas(widget.complejoId).then((_) { if (canchas.isNotEmpty) setState(() => _cancha = canchas.first.id); }); }

  Future<void> _guardar() async {
    if (_hasta <= _desde) { setState(() => _error = 'La hora final debe ser mayor que la inicial.'); return; }
    if (_motivo.text.trim().length < 3) { setState(() => _error = 'Escribe el motivo.'); return; }
    setState(() { _ocupado = true; _error = null; });
    try {
      final r = await Api.i.post('/api/admin/bloqueos', {'canchaId': _cancha, 'inicio': isoBolivia(_dia, _desde), 'fin': isoBolivia(_dia, _hasta), 'motivo': _motivo.text.trim()});
      if (!mounted) return;
      Navigator.pop(context);
      final n = (r['reservasCanceladas'] as num?) ?? 0;
      avisar(context, n > 0 ? 'Bloqueado. Se cancelaron $n reservas y se avisó a los clientes.' : 'Horario bloqueado.');
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Formulario(
        encabezado: 'Bloquear horario',
        sub: 'Si hay reservas en ese horario, se cancelan y se avisa a los clientes.',
        error: _error, boton: 'Bloquear', ocupado: _ocupado || _cancha == null, onGuardar: _guardar,
        hijos: [
          if (canchas.isEmpty) const LinearProgressIndicator(),
          if (canchas.isNotEmpty) ...[
            DropdownButtonFormField<int>(initialValue: _cancha, decoration: const InputDecoration(labelText: 'Cancha'),
                items: [for (final c in canchas) DropdownMenuItem(value: c.id, child: Text(c.nombre))], onChanged: (v) => setState(() => _cancha = v)),
            _SelectorDia(dia: _dia, onCambio: (d) => setState(() => _dia = d)),
            Row(children: [
              Expanded(child: _horaDrop('Desde', _desde, List.generate(15, (i) => 8 + i), (v) => setState(() => _desde = v))),
              const SizedBox(width: 10),
              Expanded(child: _horaDrop('Hasta', _hasta, List.generate(15, (i) => 9 + i), (v) => setState(() => _hasta = v))),
            ]),
            TextField(controller: _motivo, decoration: const InputDecoration(labelText: 'Motivo', hintText: 'Mantenimiento, lluvia…')),
          ],
        ],
      );
}

Widget _horaDrop(String t, int v, List<int> ops, ValueChanged<int> f, {String Function(int)? etiqueta}) => DropdownButtonFormField<int>(
      initialValue: ops.contains(v) ? v : ops.first, decoration: InputDecoration(labelText: t),
      items: [for (final o in ops) DropdownMenuItem(value: o, child: Text(etiqueta?.call(o) ?? _h(o)))],
      onChanged: (x) { if (x != null) f(x); },
    );

class _SelectorDia extends StatelessWidget {
  const _SelectorDia({required this.dia, required this.onCambio});
  final DateTime dia;
  final ValueChanged<DateTime> onCambio;
  @override
  Widget build(BuildContext context) {
    final hoy = hoyBolivia();
    return SizedBox(
      height: 60,
      child: ListView.separated(
        scrollDirection: Axis.horizontal, itemCount: 14, separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final d = hoy.add(Duration(days: i));
          final sel = d == dia;
          return Presionable(
            onTap: () => onCambio(d),
            child: AnimatedContainer(
              duration: Cy.rapido, width: 52,
              decoration: BoxDecoration(color: sel ? Cy.verde : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: sel ? Cy.verde : Cy.borde)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(i == 0 ? 'Hoy' : dias[d.weekday % 7], style: TextStyle(fontSize: 11, color: sel ? Colors.white70 : Cy.suave)),
                Text('${d.day}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: sel ? Colors.white : Cy.tinta)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _Formulario extends StatelessWidget {
  const _Formulario({required this.encabezado, required this.sub, required this.hijos, required this.boton, required this.ocupado, required this.onGuardar, this.error});
  final String encabezado, sub, boton;
  final List<Widget> hijos;
  final bool ocupado;
  final VoidCallback onGuardar;
  final String? error;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(encabezado, style: titulo(24)),
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(color: Cy.suave)),
            const SizedBox(height: 16),
            for (final h in hijos) Padding(padding: const EdgeInsets.only(bottom: 12), child: h),
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Aviso(error!)),
            FilledButton(onPressed: ocupado ? null : onGuardar, child: Text(boton)),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ datos del complejo

class _Datos extends StatefulWidget {
  const _Datos({required this.complejoId});
  final int complejoId;
  @override
  State<_Datos> createState() => _DatosState();
}

class _DatosState extends State<_Datos> {
  final _f = <String, TextEditingController>{for (final k in ['nombre', 'descripcion', 'direccion', 'telefono', 'adelanto', 'horas']) k: TextEditingController()};
  ComplejoDetalle? _c;
  String? _qr, _foto, _error;
  LatLng? _punto;
  bool _ocupado = false, _subiendoFoto = false;

  @override
  void initState() {
    super.initState();
    Api.i.get('/api/complejos/${widget.complejoId}').then((j) {
      final c = ComplejoDetalle.json(j);
      setState(() {
        _c = c; _qr = c.qrPagoUrl; _foto = c.fotoUrl; _punto = LatLng(c.lat, c.lng);
        _f['nombre']!.text = c.nombre; _f['descripcion']!.text = c.descripcion ?? ''; _f['direccion']!.text = c.direccion;
        _f['telefono']!.text = c.telefono ?? ''; _f['adelanto']!.text = '${c.porcentajeAdelanto}'; _f['horas']!.text = '${c.horasLimiteCancelacion}';
      });
    });
  }

  Future<void> _subirQr() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200);
    if (f == null) return;
    try {
      final url = await Api.i.subirImagen(await f.readAsBytes(), f.name);
      setState(() => _qr = url);
    } on ApiError catch (e) { setState(() => _error = e.mensaje); }
  }

  Future<void> _subirFoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    setState(() => _subiendoFoto = true);
    try {
      final url = await Api.i.subirImagen(await f.readAsBytes(), f.name);
      setState(() => _foto = url);
    } on ApiError catch (e) { setState(() => _error = e.mensaje); } finally { if (mounted) setState(() => _subiendoFoto = false); }
  }

  Future<void> _guardar() async {
    final c = _c!;
    setState(() { _ocupado = true; _error = null; });
    try {
      await Api.i.put('/api/admin/complejos/${c.id}', {
        'nombre': _f['nombre']!.text.trim(), 'descripcion': _f['descripcion']!.text.trim(), 'direccion': _f['direccion']!.text.trim(),
        'latitud': double.parse(_punto!.latitude.toStringAsFixed(6)), 'longitud': double.parse(_punto!.longitude.toStringAsFixed(6)),
        'telefono': _f['telefono']!.text.trim(), 'fotoUrl': _foto,
        'porcentajeAdelanto': int.tryParse(_f['adelanto']!.text) ?? c.porcentajeAdelanto,
        'horasLimiteCancelacion': int.tryParse(_f['horas']!.text) ?? c.horasLimiteCancelacion,
        'qrPagoUrl': _qr,
      });
      if (mounted) { avisar(context, 'Datos guardados.'); Navigator.pop(context); }
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration d(String t, [String? h]) => InputDecoration(labelText: t, hintText: h);
    return Scaffold(
      appBar: AppBar(title: Text('Datos del complejo', style: titulo(20))),
      body: _c == null ? const Center(child: CircularProgressIndicator()) : Ancho(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          // Portada del complejo
          Presionable(
            onTap: _subirFoto,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: Cy.verdeClaro, borderRadius: BorderRadius.circular(18), border: Border.all(color: Cy.borde)),
                child: Stack(fit: StackFit.expand, children: [
                  if (_foto != null) Image.network(_foto!, fit: BoxFit.cover)
                  else const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_photo_alternate_rounded, color: Cy.verde, size: 40),
                    SizedBox(height: 6),
                    Text('Sube una foto o tu logo', style: TextStyle(color: Cy.verdeOsc, fontWeight: FontWeight.w700)),
                    Text('Es lo primero que ven tus clientes', style: TextStyle(color: Cy.suave, fontSize: 12)),
                  ]),
                  if (_subiendoFoto) const ColoredBox(color: Color(0x88FFFFFF), child: Center(child: CircularProgressIndicator())),
                  if (_foto != null) Positioned(right: 10, bottom: 10, child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Cy.tinta.withValues(alpha: .75), borderRadius: BorderRadius.circular(99)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.photo_camera_rounded, color: Colors.white, size: 14), SizedBox(width: 6), Text('Cambiar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12))]),
                  )),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(controller: _f['nombre'], decoration: d('Nombre')),
          const SizedBox(height: 12),
          TextField(controller: _f['descripcion'], maxLines: 3, decoration: d('Descripción', 'Qué ofreces, estacionamiento, cómo llegar…')),
          const SizedBox(height: 12),
          Text('Ubicación', style: titulo(18)),
          const Text('Mueve el mapa hasta la puerta: tus clientes llegan con "Cómo llegar".', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 10),
          VistaUbicacion(punto: _punto!, onCambio: (u) => setState(() {
            _punto = u.punto;
            if (u.direccion != null && _f['direccion']!.text.trim().isEmpty) _f['direccion']!.text = u.direccion!;
          })),
          const SizedBox(height: 12),
          TextField(controller: _f['direccion'], decoration: d('Dirección', 'Av. Siempre Viva #123')),
          const SizedBox(height: 12),
          TextField(controller: _f['telefono'], keyboardType: TextInputType.phone, decoration: d('Teléfono / WhatsApp')),
          const SizedBox(height: 20),
          Text('Reglas de reserva', style: titulo(18)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: _f['adelanto'], keyboardType: TextInputType.number, decoration: d('Adelanto (%)'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _f['horas'], keyboardType: TextInputType.number, decoration: d('Cancelar hasta (h antes)'))),
          ]),
          const SizedBox(height: 20),
          Text('QR de cobro', style: titulo(18)),
          const Text('Tus clientes lo ven en la app para pagar el adelanto.', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 10),
          Row(children: [
            Container(
              width: 110, height: 110, clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Cy.borde)),
              child: _qr == null ? const Icon(Icons.qr_code_2, color: Cy.borde, size: 48) : Image.network(_qr!, fit: BoxFit.contain),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              OutlinedButton.icon(onPressed: _subirQr, icon: const Icon(Icons.upload), label: Text(_qr == null ? 'Subir QR' : 'Cambiar QR')),
              if (_qr != null) TextButton(onPressed: () => setState(() => _qr = null), child: const Text('Quitar', style: TextStyle(color: Cy.rojo))),
            ])),
          ]),
          if (_error != null) ...[const SizedBox(height: 12), Aviso(_error!)],
          const SizedBox(height: 20),
          FilledButton(onPressed: _ocupado ? null : _guardar, child: const Text('Guardar cambios')),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ canchas, precios y horario

class _Canchas extends StatefulWidget {
  const _Canchas({required this.complejoId});
  final int complejoId;
  @override
  State<_Canchas> createState() => _CanchasState();
}

class _CanchasState extends State<_Canchas> with _ConCanchas {
  StreamSubscription<Cambio>? _vivo;
  @override
  void initState() {
    super.initState();
    cargarCanchas(widget.complejoId);
    _vivo = TiempoReal.i.escuchar(complejoId: widget.complejoId, tipos: {'catalogo'}, alCambiar: () => cargarCanchas(widget.complejoId));
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Canchas y precios', style: titulo(20))),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _EditarCancha(complejoId: widget.complejoId, canchaId: null, todas: canchas))),
          icon: const Icon(Icons.add), label: const Text('Nueva cancha'),
        ),
        body: Ancho(
          child: RefreshIndicator(
            onRefresh: () => cargarCanchas(widget.complejoId),
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
              if (canchas.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
              for (final (i, k) in canchas.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Aparecer(
                    retraso: Duration(milliseconds: 35 * i.clamp(0, 6)),
                    child: Presionable(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _EditarCancha(complejoId: widget.complejoId, canchaId: k.id, todas: canchas))),
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: Row(children: [
                          Container(width: 10, height: 86, color: Cy.superficie[k.superficie] ?? Cy.verde),
                          Expanded(child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(k.nombre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              const SizedBox(height: 2),
                              Text('${_superficies[k.superficie]}${k.techada ? ' · techada' : ''}${k.padreId != null ? ' · división' : ''}', style: const TextStyle(color: Cy.suave, fontSize: 13)),
                              const SizedBox(height: 6),
                              Wrap(spacing: 6, runSpacing: 4, children: [
                                for (final d in k.deportes) Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(border: Border.all(color: Cy.borde), borderRadius: BorderRadius.circular(99)),
                                  child: Text('${d.deporte} · ${bs(d.precioBase)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                ),
                              ]),
                            ]),
                          )),
                          const Padding(padding: EdgeInsets.only(right: 10), child: Icon(Icons.chevron_right)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}

class _EditarCancha extends StatefulWidget {
  const _EditarCancha({required this.complejoId, required this.canchaId, required this.todas});
  final int complejoId;
  final int? canchaId;
  final List<Cancha> todas;
  @override
  State<_EditarCancha> createState() => _EditarCanchaState();
}

class _EditarCanchaState extends State<_EditarCancha> {
  final _nombre = TextEditingController();
  String _sup = 'cesped_sintetico';
  bool _techada = false, _luz = true;
  int? _padre;
  List<Deporte> _catalogo = [];
  final Map<int, TextEditingController> _precios = {};
  List<Map<String, dynamic>> _horarios = [];
  bool _cargando = true, _ocupado = false;
  String? _error;
  bool get _nueva => widget.canchaId == null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final d = await Api.i.get('/api/deportes') as List;
    _catalogo = d.map((x) => Deporte.json(x)).toList();
    if (!_nueva) {
      final r = await Api.i.get('/api/admin/canchas/${widget.canchaId}') as Map<String, dynamic>;
      final c = Cancha.json(r['cancha']);
      _nombre.text = c.nombre; _sup = c.superficie; _techada = c.techada; _luz = c.iluminacion; _padre = c.padreId;
      for (final x in c.deportes) { _precios[x.deporteId] = TextEditingController(text: x.precioBase.toStringAsFixed(0)); }
      _horarios = (r['horarios'] as List).map((h) => Map<String, dynamic>.from(h)).toList();
    } else if (_catalogo.isNotEmpty) {
      _precios[_catalogo.first.id] = TextEditingController(text: '150');
    }
    if (mounted) setState(() => _cargando = false);
  }

  Map<String, dynamic>? _diaH(int d) => _horarios.where((h) => h['diaSemana'] == d).firstOrNull;
  int _horaDe(String s) => int.parse(s.substring(0, 2));

  Future<void> _guardar() async {
    if (_precios.isEmpty) { setState(() => _error = 'Agrega al menos un deporte.'); return; }
    setState(() { _ocupado = true; _error = null; });
    final cuerpo = {
      'nombre': _nombre.text.trim(), 'padreId': _padre, 'superficie': _sup, 'techada': _techada, 'iluminacion': _luz,
      'deportes': [for (final e in _precios.entries) {'deporteId': e.key, 'precioBase': double.tryParse(e.value.text) ?? 0}],
    };
    try {
      if (_nueva) {
        await Api.i.post('/api/admin/complejos/${widget.complejoId}/canchas', cuerpo);
      } else {
        await Api.i.put('/api/admin/canchas/${widget.canchaId}', cuerpo);
        await Api.i.put('/api/admin/canchas/${widget.canchaId}/horarios', [
          for (final h in _horarios) {'diaSemana': h['diaSemana'], 'apertura': (h['apertura'] as String).substring(0, 5), 'cierre': (h['cierre'] as String).substring(0, 5)},
        ]);
      }
      if (mounted) { avisar(context, _nueva ? 'Cancha creada. Acomódala en el plano desde el panel web.' : 'Cambios guardados.'); Navigator.pop(context); }
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _eliminar() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: Text('¿Eliminar ${_nombre.text}?'), content: const Text('El historial de reservas se conserva.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar', style: TextStyle(color: Cy.rojo)))],
    ));
    if (ok != true) return;
    try {
      await Api.i.delete('/api/admin/canchas/${widget.canchaId}');
      if (mounted) { avisar(context, 'Cancha eliminada.'); Navigator.pop(context); }
    } on ApiError catch (e) { setState(() => _error = e.mensaje); }
  }

  @override
  Widget build(BuildContext context) {
    final libres = _catalogo.where((d) => !_precios.containsKey(d.id)).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_nueva ? 'Nueva cancha' : 'Editar cancha', style: titulo(20)),
        actions: [if (!_nueva) IconButton(onPressed: _eliminar, icon: const Icon(Icons.delete_outline, color: Cy.rojo), tooltip: 'Eliminar')],
      ),
      body: _cargando ? const Center(child: CircularProgressIndicator()) : Ancho(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(initialValue: _sup, decoration: const InputDecoration(labelText: 'Superficie'),
              items: [for (final e in _superficies.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => setState(() => _sup = v!)),
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(initialValue: _padre, decoration: const InputDecoration(labelText: 'Es parte de'),
              items: [const DropdownMenuItem(value: null, child: Text('Ninguna (independiente)')),
                for (final c in widget.todas.where((x) => x.id != widget.canchaId)) DropdownMenuItem(value: c.id, child: Text(c.nombre))],
              onChanged: (v) => setState(() => _padre = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Techada'), value: _techada, onChanged: (v) => setState(() => _techada = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Iluminación para la noche'), value: _luz, onChanged: (v) => setState(() => _luz = v)),
          const SizedBox(height: 8),
          Text('Deportes y precio por hora', style: titulo(18)),
          const SizedBox(height: 8),
          for (final e in _precios.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Text(_catalogo.where((d) => d.id == e.key).firstOrNull?.nombre ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                SizedBox(width: 120, child: TextField(controller: e.value, keyboardType: TextInputType.number, decoration: const InputDecoration(prefixText: 'Bs ', isDense: true))),
                IconButton(onPressed: _precios.length == 1 ? null : () => setState(() => _precios.remove(e.key)), icon: const Icon(Icons.close), tooltip: 'Quitar'),
              ]),
            ),
          if (libres.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: PopupMenuButton<int>(
                onSelected: (id) => setState(() => _precios[id] = TextEditingController(text: _precios.values.firstOrNull?.text ?? '100')),
                itemBuilder: (_) => [for (final d in libres) PopupMenuItem(value: d.id, child: Text(d.nombre))],
                child: const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('+ Agregar deporte', style: TextStyle(color: Cy.verde, fontWeight: FontWeight.w800))),
              ),
            ),
          if (!_nueva) ...[
            const SizedBox(height: 16),
            Text('Horario de atención', style: titulo(18)),
            const SizedBox(height: 4),
            for (var d = 0; d < 7; d++) _filaHorario(d),
          ],
          if (_error != null) ...[const SizedBox(height: 12), Aviso(_error!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _ocupado ? null : _guardar, child: Text(_nueva ? 'Crear cancha' : 'Guardar')),
        ]),
      ),
    );
  }

  Widget _filaHorario(int d) {
    final h = _diaH(d);
    return Row(children: [
      SizedBox(width: 120, child: Row(children: [
        Switch(value: h != null, onChanged: (v) => setState(() { if (v) { _horarios.add({'diaSemana': d, 'apertura': '08:00', 'cierre': '23:00'}); } else { _horarios.removeWhere((x) => x['diaSemana'] == d); } })),
        Text(_diasLargos[d].substring(0, 3)),
      ])),
      if (h == null) const Text('Cerrado', style: TextStyle(color: Cy.suave)) else ...[
        Expanded(child: _horaDrop('Abre', _horaDe(h['apertura']), List.generate(24, (i) => i), (v) => setState(() => h['apertura'] = _h(v)))),
        const SizedBox(width: 8),
        Expanded(child: _horaDrop('Cierra', _horaDe(h['cierre']), List.generate(23, (i) => i + 1), (v) => setState(() => h['cierre'] = _h(v)))),
      ],
    ]);
  }
}

// ------------------------------------------------------------------ equipo

class _Equipo extends StatefulWidget {
  const _Equipo({required this.complejoId});
  final int complejoId;
  @override
  State<_Equipo> createState() => _EquipoState();
}

class _EquipoState extends State<_Equipo> {
  List<Map<String, dynamic>>? _lista;
  final _email = TextEditingController();
  String? _error;

  @override
  void initState() { super.initState(); _cargar(); }

  Future<void> _cargar() async {
    final r = await Api.i.get('/api/admin/complejos/${widget.complejoId}/empleados') as List;
    if (mounted) setState(() => _lista = r.cast<Map<String, dynamic>>());
  }

  Future<void> _agregar() async {
    setState(() => _error = null);
    try {
      await Api.i.post('/api/admin/complejos/${widget.complejoId}/empleados', {'email': _email.text.trim(), 'permiso': 'recepcion'});
      _email.clear();
      if (mounted) avisar(context, 'Listo: ya puede entrar con su cuenta.');
      _cargar();
    } on ApiError catch (e) { setState(() => _error = e.mensaje); }
  }

  Future<void> _quitar(Map<String, dynamic> p) async {
    try { await Api.i.delete('/api/admin/complejos/${widget.complejoId}/empleados/${p['usuarioId']}'); _cargar(); }
    on ApiError catch (e) { if (mounted) avisar(context, e.mensaje, error: true); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Equipo', style: titulo(20))),
        body: Ancho(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            const Text('El personal ve el calendario, valida pagos y hace check-in. No puede cambiar canchas ni precios.', style: TextStyle(color: Cy.suave)),
            const SizedBox(height: 14),
            if (_lista == null) const Center(child: CircularProgressIndicator()),
            if (_lista != null && _lista!.isEmpty) const Aviso('Todavía no agregaste personal.', tipo: 'gris'),
            for (final p in _lista ?? [])
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Card(child: ListTile(
                leading: const CircleAvatar(backgroundColor: Cy.verdeClaro, child: Icon(Icons.badge_outlined, color: Cy.verde)),
                title: Text(p['nombre'], style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(p['email']),
                trailing: IconButton(onPressed: () => _quitar(p), icon: const Icon(Icons.person_remove_outlined, color: Cy.rojo), tooltip: 'Quitar'),
              ))),
            const SizedBox(height: 14),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Correo de su cuenta en CanchaYa')),
            if (_error != null) ...[const SizedBox(height: 10), Aviso(_error!)],
            const SizedBox(height: 10),
            FilledButton(onPressed: _agregar, child: const Text('Agregar al equipo')),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ QR para clientes

class _QrClientes extends StatelessWidget {
  const _QrClientes({required this.complejo});
  final ComplejoPersonal complejo;
  @override
  Widget build(BuildContext context) {
    final enlace = '$baseApi/app/?complejo=${complejo.id}';
    return Scaffold(
      appBar: AppBar(title: Text('QR para clientes', style: titulo(20))),
      body: Ancho(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          Aparecer(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Text(complejo.nombre, textAlign: TextAlign.center, style: titulo(24)),
                  const SizedBox(height: 4),
                  const Text('Escanea y reserva tu cancha', style: TextStyle(color: Cy.suave)),
                  const SizedBox(height: 16),
                  QrImageView(data: enlace, size: 240, backgroundColor: Colors.white),
                  const SizedBox(height: 10),
                  Text('CanchaYa', style: titulo(18, color: Cy.verde)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text('Muéstralo en la recepción o compártelo por WhatsApp. Para imprimir un cartel usa Configuración en el panel web.', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () { Clipboard.setData(ClipboardData(text: enlace)); avisar(context, 'Enlace copiado.'); },
            icon: const Icon(Icons.link), label: const Text('Copiar enlace'),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ cuenta con CanchaYa

class _Cuenta extends StatefulWidget {
  const _Cuenta({required this.complejoId});
  final int complejoId;
  @override
  State<_Cuenta> createState() => _CuentaState();
}

class _CuentaState extends State<_Cuenta> {
  CuentaComplejo? _c;
  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() {
    super.initState();
    _cargar();
    _vivo = TiempoReal.i.escuchar(complejoId: widget.complejoId, tipos: {'cuenta'}, alCambiar: _cargar);
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  Future<void> _cargar() async {
    final c = CuentaComplejo.json(await Api.i.get('/api/admin/complejos/${widget.complejoId}/cuenta'));
    if (mounted) setState(() => _c = c);
  }

  Future<void> _pagar(Liquidacion l) async {
    await showModalBottomSheet(
      context: context, isScrollControlled: true, showDragHandle: true, backgroundColor: Colors.white, useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pagar ${bs(l.total)}', style: titulo(24)),
          const SizedBox(height: 6),
          const Text('Escanea el QR de CanchaYa con tu banco, paga y sube la captura.', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 14),
          if (_c?.qrPlataforma != null) ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(_c!.qrPlataforma!, height: 240, fit: BoxFit.contain))
          else const Aviso('CanchaYa todavía no publicó su QR. Escríbenos para coordinar el pago.', tipo: 'gris'),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: const Icon(Icons.upload), label: const Text('Subir comprobante'),
            onPressed: () async {
              final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
              if (f == null) return;
              try {
                final url = await Api.i.subirImagen(await f.readAsBytes(), f.name);
                await Api.i.post('/api/admin/liquidaciones/${l.id}/comprobante', {'comprobanteUrl': url});
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) avisar(context, 'Comprobante enviado. Te avisamos cuando se confirme.');
              } on ApiError catch (e) { if (mounted) avisar(context, e.mensaje, error: true); }
            },
          ),
        ]),
      ),
    );
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    String f(String d) => d.split('-').reversed.join('/');
    return Scaffold(
      appBar: AppBar(title: Text('Cuenta con CanchaYa', style: titulo(20))),
      body: c == null ? const Center(child: CircularProgressIndicator()) : Ancho(
        child: RefreshIndicator(
          onRefresh: _cargar,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            Text('Por cada reserva que llega desde la app se cobra el ${c.porcentaje.toStringAsFixed(c.porcentaje % 1 == 0 ? 0 : 1)} % del total. El corte es el 1 de cada mes.', style: const TextStyle(color: Cy.suave)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _kpi('Acumulado', bs(c.porLiquidar), '${c.reservasPorLiquidar} reservas')),
              const SizedBox(width: 10),
              Expanded(child: _kpi('Por pagar', bs(c.adeudado), c.tieneVencidas ? 'hay un pago vencido' : 'al día')),
            ]),
            const SizedBox(height: 18),
            Text('Liquidaciones', style: titulo(18)),
            const SizedBox(height: 8),
            if (c.liquidaciones.isEmpty) const Aviso('Todavía no hubo cortes.', tipo: 'gris'),
            for (final l in c.liquidaciones)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Card(child: ListTile(
                title: Text('${f(l.desde)} al ${f(l.hasta)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${l.reservas} reservas · vence ${f(l.venceEn)}'),
                trailing: l.estado == 'pendiente'
                    ? FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: () => _pagar(l), child: Text('Pagar ${bs(l.total)}'))
                    : EstadoChip(l.estado == 'pagada' ? 'Confirmada' : 'Pendiente'),
              ))),
          ]),
        ),
      ),
    );
  }

  Widget _kpi(String t, String v, String s) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(color: Cy.suave, fontSize: 12)), Text(v, style: titulo(24)), Text(s, style: const TextStyle(color: Cy.suave, fontSize: 12)),
      ])));
}
