import '../tiempo_real.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../api.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/calificar.dart';
import '../widgets/comunes.dart';

/// Una reserva: pagar el adelanto, esperar la validación y mostrar el ticket con QR.
class PantallaReserva extends StatefulWidget {
  const PantallaReserva({super.key, required this.reservaInicial, this.complejo});
  final Reserva reservaInicial;
  final ComplejoDetalle? complejo;
  @override
  State<PantallaReserva> createState() => _PantallaReservaState();
}

class _PantallaReservaState extends State<PantallaReserva> {
  late Reserva _r = widget.reservaInicial;
  ComplejoDetalle? _c;
  Timer? _reloj, _sondeo;
  StreamSubscription<Cambio>? _vivo;
  bool _subiendo = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _c = widget.complejo;
    if (_c == null) {
      Api.i.get('/api/complejos/${_r.complejoId}').then((j) { if (mounted) setState(() => _c = ComplejoDetalle.json(j)); }).catchError((_) {});
    }
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted && _r.estado == 'Pendiente') setState(() {}); });
    // Cuando el complejo valida el pago, el ticket aparece al instante; el sondeo lento queda de respaldo
    _vivo = TiempoReal.i.escuchar(tipos: {'reservas', 'pagos'}, alCambiar: _refrescar);
    _sondeo = Timer.periodic(const Duration(seconds: 60), (_) { if (_r.estado == 'Pendiente') _refrescar(); });
  }

  @override
  void dispose() { _reloj?.cancel(); _sondeo?.cancel(); _vivo?.cancel(); super.dispose(); }

  Future<void> _refrescar() async {
    try {
      final r = Reserva.json(await Api.i.get('/api/reservas/${_r.id}'));
      if (mounted) setState(() => _r = r);
    } catch (_) {}
  }

  Future<void> _subirComprobante() async {
    final foto = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (foto == null) return;
    setState(() { _subiendo = true; _error = null; });
    try {
      final url = await Api.i.subirImagen(await foto.readAsBytes(), foto.name);
      await Api.i.post('/api/reservas/${_r.id}/pagos', {'comprobanteUrl': url, 'metodo': 'qr'});
      await _refrescar();
      if (mounted) avisar(context, 'Comprobante enviado. El complejo lo revisará en unos minutos.');
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  Future<void> _cancelar() async {
    final limite = _c?.horasLimiteCancelacion ?? 2;
    final pagado = _r.pagos.any((p) => p.tipo == 'adelanto' && p.estado == 'aprobado');
    final a = _r.inicio.difference(DateTime.now()).inMinutes / 60;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('¿Cancelar la reserva?'),
        content: Text(!pagado
            ? 'La cancha queda libre para otra persona.'
            : a >= limite
                ? 'Faltan más de $limite h: el complejo te devolverá el adelanto de ${bs(_r.adelanto)}.'
                : 'Faltan menos de $limite h: según las reglas del complejo, el adelanto no se devuelve.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Cy.rojo, minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(context, true), child: const Text('Cancelar reserva')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      _r = Reserva.json(await Api.i.patch('/api/reservas/${_r.id}/cancelar'));
      setState(() {});
      if (mounted) avisar(context, 'Reserva cancelada.');
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(title: Text(r.codigo, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(child: RefreshIndicator(
        onRefresh: _refrescar,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(r.complejo, style: const TextStyle(color: Cy.suave, fontWeight: FontWeight.w600))), EstadoChip(r.estado)]),
                const SizedBox(height: 6),
                Text('${r.cancha} · ${r.deporte}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('${fechaLarga(r.inicio)}, ${hhmm(r.inicio)} a ${hhmm(r.fin)}', style: const TextStyle(fontSize: 15)),
                const Divider(height: 28),
                _fila('Total', bs(r.total)),
                _fila('Adelanto', bs(r.adelanto)),
                _fila('Saldo en el complejo', bs(r.total - r.adelanto)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260), switchInCurve: Cy.salida,
            transitionBuilder: (hijo, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(a), child: hijo)),
            child: KeyedSubtree(key: ValueKey('${r.estado}-${r.comprobanteEnviado}'), child: _paso(r)),
          ),
          if (_error != null) ...[const SizedBox(height: 12), Aviso(_error!)],
          const SizedBox(height: 16),
          AccionesReserva(r: r),
          if (r.puedeCalificar) ...[
            const SizedBox(height: 16),
            _InvitarCalificar(onTap: () async { if (await calificar(context, r)) await _refrescar(); }),
          ] else if (r.miPuntuacion != null) ...[
            const SizedBox(height: 16),
            Card(child: ListTile(leading: const Icon(Icons.verified_rounded, color: Cy.verde), title: const Text('Calificaste este complejo'), trailing: Estrellas(r.miPuntuacion!.toDouble(), tam: 18))),
          ],
          if (r.activa) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(onPressed: _cancelar, icon: const Icon(Icons.close, color: Cy.rojo), label: const Text('Cancelar reserva', style: TextStyle(color: Cy.rojo))),
          ],
        ]),
      )),
    );
  }

  Widget _fila(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [Text(a, style: const TextStyle(color: Cy.suave)), const Spacer(), Text(b, style: const TextStyle(fontWeight: FontWeight.w700))]),
      );

  Widget _paso(Reserva r) {
    if (r.estado == 'Confirmada' || r.estado == 'Completada') return _Ticket(r);
    if (r.estado != 'Pendiente') {
      return Aviso(switch (r.estado) {
        'Expirada' => 'Se acabó el tiempo para pagar y la cancha se liberó. Puedes reservar de nuevo.',
        'Cancelada' => 'Esta reserva fue cancelada.',
        'NoAsistio' => 'No registraste tu llegada. Con 3 inasistencias se te pedirá pagar el 100 % por adelantado.',
        _ => r.estado,
      }, tipo: 'gris', icono: Icons.info_outline);
    }
    final restante = r.expiraEn == null ? Duration.zero : r.expiraEn!.difference(DateTime.now());
    final reloj = restante.isNegative ? '00:00' : '${restante.inMinutes.toString().padLeft(2, '0')}:${(restante.inSeconds % 60).toString().padLeft(2, '0')}';

    if (r.comprobanteEnviado) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
            const SizedBox(width: double.infinity),
            const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(height: 14),
            const Text('Revisando tu comprobante', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('El complejo lo confirma en unos minutos. La cancha sigue guardada para ti ($reloj).', textAlign: TextAlign.center, style: const TextStyle(color: Cy.suave)),
          ]),
        ),
      );
    }
    final rechazo = r.rechazado;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('Paga el adelanto', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Cy.ambarClaro, borderRadius: BorderRadius.circular(99)),
              child: Text(reloj, style: const TextStyle(color: Cy.ambar, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ]),
          const SizedBox(height: 6),
          Text('Escanea el QR del complejo con tu app del banco, paga ${bs(r.adelanto)} y sube la captura del comprobante.', style: const TextStyle(color: Cy.suave, height: 1.35)),
          if (rechazo != null) ...[const SizedBox(height: 12), const Aviso('El complejo rechazó el comprobante anterior. Revisa el monto y vuelve a subirlo.', tipo: 'ambar')],
          const SizedBox(height: 14),
          if (_c?.qrPagoUrl != null)
            ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(_c!.qrPagoUrl!, height: 220, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Aviso('No se pudo cargar el QR.', tipo: 'gris')))
          else
            Aviso('Este complejo aún no subió su QR. Pídelo al ${_c?.telefono ?? 'complejo'}.', tipo: 'gris', icono: Icons.qr_code_2),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _subiendo ? null : _subirComprobante,
            icon: _subiendo ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.upload_rounded),
            label: Text(_subiendo ? 'Subiendo…' : 'Subir comprobante'),
          ),
        ]),
      ),
    );
  }
}

/// Ticket con el QR que se muestra en la entrada (check-in).
class _Ticket extends StatelessWidget {
  const _Ticket(this.r);
  final Reserva r;
  @override
  Widget build(BuildContext context) {
    final usado = r.checkinEn != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          const SizedBox(width: double.infinity),
          Text(usado ? 'Ya registraste tu llegada' : 'Muestra este QR al llegar', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          Opacity(
            opacity: usado ? .35 : 1,
            child: QrImageView(data: r.codigo, size: 220, backgroundColor: Colors.white, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Cy.tinta), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Cy.tinta)),
          ),
          const SizedBox(height: 10),
          SelectableText(r.codigo, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
          const SizedBox(height: 6),
          Text(usado ? 'Check-in a las ${hhmm(r.checkinEn!)}. ¡Buen partido!' : 'Llega 10 minutos antes. Si no registras tu llegada, cuenta como inasistencia.',
              textAlign: TextAlign.center, style: const TextStyle(color: Cy.suave)),
        ]),
      ),
    );
  }
}

class _InvitarCalificar extends StatelessWidget {
  const _InvitarCalificar({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Cy.ambarClaro, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFF5D58A))),
          child: const Row(children: [
            Icon(Icons.star_rounded, color: Color(0xFFF5A524), size: 30),
            SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('¿Cómo estuvo la cancha?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('Califica el complejo: solo pueden hacerlo quienes jugaron.', style: TextStyle(color: Color(0xFF7C2D12), fontSize: 13)),
            ])),
            Icon(Icons.chevron_right, color: Color(0xFF7C2D12)),
          ]),
        ),
      );
}
