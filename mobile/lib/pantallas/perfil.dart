import 'dart:async';
import '../tiempo_real.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../modelos.dart';
import '../sesion.dart';
import '../tema.dart';
import '../widgets/comunes.dart';

class Perfil extends StatefulWidget {
  const Perfil({super.key});
  @override
  State<Perfil> createState() => _PerfilState();
}

class _PerfilState extends State<Perfil> {
  List<Notificacion> _notis = [];

  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() {
    super.initState();
    _cargar();
    _vivo = TiempoReal.i.escuchar(tipos: {'notificaciones'}, alCambiar: _cargar);
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  bool _subiendo = false;

  Future<void> _cambiarFoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (f == null) return;
    setState(() => _subiendo = true);
    try {
      final u = Sesion.i.usuario!;
      final url = await Api.i.subirImagen(await f.readAsBytes(), f.name);
      await Sesion.i.actualizarPerfil(nombre: u.nombre, telefono: u.telefono, fotoUrl: url);
      if (mounted) avisar(context, 'Foto actualizada.');
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  Future<void> _editar() async {
    final u = Sesion.i.usuario!;
    final nombre = TextEditingController(text: u.nombre), tel = TextEditingController(text: u.telefono ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, showDragHandle: true, backgroundColor: Colors.white,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tu perfil', style: titulo(24)),
          const SizedBox(height: 14),
          TextField(controller: nombre, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nombre y apellido')),
          const SizedBox(height: 12),
          TextField(controller: tel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Celular', helperText: 'Los complejos lo usan para avisarte de tu reserva')),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
        ]),
      ),
    );
    if (ok != true) return;
    try {
      await Sesion.i.actualizarPerfil(nombre: nombre.text, telefono: tel.text.trim().isEmpty ? null : tel.text.trim(), fotoUrl: u.fotoUrl);
      if (mounted) { setState(() {}); avisar(context, 'Perfil guardado.'); }
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  Future<void> _cargar() async {
    try {
      final r = await Api.i.get('/api/notificaciones') as List;
      if (mounted) setState(() => _notis = r.map((x) => Notificacion.json(x)).toList());
      await Sesion.i.refrescar();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final u = Sesion.i.usuario!;
    final sinLeer = _notis.where((n) => !n.leida).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil', style: TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(child: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Aparecer(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  // Toca la foto para cambiarla
                  Presionable(
                    onTap: _cambiarFoto,
                    child: Stack(clipBehavior: Clip.none, children: [
                      AnimatedSwitcher(duration: Cy.rapido, child: Avatar(key: ValueKey(u.fotoUrl), nombre: u.nombre, url: u.fotoUrl, tam: 64)),
                      if (_subiendo) const Positioned.fill(child: CircularProgressIndicator(strokeWidth: 2.5)),
                      Positioned(right: -2, bottom: -2, child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Cy.borde)),
                        child: const Icon(Icons.photo_camera_rounded, size: 14, color: Cy.verde),
                      )),
                    ]),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(u.nombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(u.email, style: const TextStyle(color: Cy.suave)),
                    if (u.telefono != null) Text(u.telefono!, style: const TextStyle(color: Cy.suave)),
                  ])),
                  IconButton(onPressed: _editar, icon: const Icon(Icons.edit_rounded), tooltip: 'Editar perfil'),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Aviso(
            u.inasistencias == 0
                ? 'Sin inasistencias. ¡Sigue así!'
                : 'Tienes ${u.inasistencias} ${u.inasistencias == 1 ? 'inasistencia' : 'inasistencias'}. Con 3, los complejos te piden el 100 % por adelantado.',
            tipo: u.inasistencias >= 3 ? 'error' : u.inasistencias > 0 ? 'ambar' : 'ok',
            icono: u.inasistencias == 0 ? Icons.verified_outlined : Icons.warning_amber_rounded,
          ),
          const SizedBox(height: 20),
          Row(children: [
            Text('Notificaciones${sinLeer > 0 ? ' ($sinLeer)' : ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const Spacer(),
            if (sinLeer > 0)
              TextButton(onPressed: () async { await Api.i.patch('/api/notificaciones/leer'); _cargar(); }, child: const Text('Marcar leídas')),
          ]),
          const SizedBox(height: 6),
          if (_notis.isEmpty) const Aviso('No tienes notificaciones.', tipo: 'gris'),
          for (final n in _notis.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(n.leida ? Icons.notifications_none : Icons.notifications_active, color: n.leida ? Cy.suave : Cy.verde),
                  title: Text(n.titulo, style: TextStyle(fontWeight: n.leida ? FontWeight.w500 : FontWeight.w800)),
                  subtitle: Text('${n.mensaje}\n${fechaLarga(n.fecha)}, ${hhmm(n.fecha)}'),
                  isThreeLine: true,
                ),
              ),
            ),
          const SizedBox(height: 20),
          if (u.rol != 'cliente') ...[
            FilledButton.tonalIcon(
              onPressed: () => Sesion.i.cambiarModoCliente(false),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(u.rol == 'superadmin' ? 'Volver a administración' : 'Volver a mi complejo'),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(onPressed: Sesion.i.salir, icon: const Icon(Icons.logout), label: const Text('Cerrar sesión')),
        ]),
      )),
    );
  }
}
