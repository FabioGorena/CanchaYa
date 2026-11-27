import '../../tiempo_real.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';

/// Reservas del día ordenadas por hora, con check-in y cancelación.
class Hoy extends StatefulWidget {
  const Hoy({super.key, required this.complejo});
  final ComplejoPersonal complejo;
  @override
  State<Hoy> createState() => HoyState();
}

class HoyState extends State<Hoy> {
  late DateTime _dia = hoyBolivia();
  List<ReservaStaff>? _lista;
  String? _error;
  Timer? _t;
  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() {
    super.initState();
    cargar();
    _escuchar();
    _t = Timer.periodic(const Duration(minutes: 2), (_) => cargar()); // respaldo por si se corta la conexión
  }

  // Reservas nuevas, pagos y check-in llegan al instante
  void _escuchar() {
    _vivo?.cancel();
    _vivo = TiempoReal.i.escuchar(complejoId: widget.complejo.id, tipos: {'reservas', 'pagos'}, alCambiar: cargar);
  }

  @override
  void didUpdateWidget(covariant Hoy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.complejo.id != widget.complejo.id) { cargar(); _escuchar(); }
  }

  @override
  void dispose() { _t?.cancel(); _vivo?.cancel(); super.dispose(); }

  Future<void> cargar() async {
    try {
      final r = await Api.i.get('/api/admin/complejos/${widget.complejo.id}/reservas?fecha=${fechaIso(_dia)}') as List;
      if (mounted) setState(() { _lista = r.map((x) => ReservaStaff.json(x)).toList(); _error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  void _detalle(ReservaStaff x) async {
    final cambio = await showModalBottomSheet<bool>(
      context: context, showDragHandle: true, backgroundColor: Colors.white, isScrollControlled: true,
      builder: (_) => _Detalle(x),
    );
    if (cambio == true) cargar();
  }

  @override
  Widget build(BuildContext context) {
    final lista = (_lista ?? []).where((x) => x.r.estado != 'Cancelada' && x.r.estado != 'Expirada').toList()..sort((a, b) => a.r.inicio.compareTo(b.r.inicio));
    final confirmadas = lista.where((x) => x.r.estado != 'Pendiente').length;
    final ingreso = lista.where((x) => x.r.estado != 'Pendiente').fold(0.0, (s, x) => s + x.r.total);
    final hoy = hoyBolivia();
    return Scaffold(
      appBar: AppBar(title: Text(widget.complejo.nombre, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(
        child: RefreshIndicator(
          onRefresh: cargar,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal, itemCount: 8, separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final d = hoy.add(Duration(days: i - 1));
                  final sel = d == _dia;
                  return Presionable(
                    onTap: () { setState(() { _dia = d; _lista = null; }); cargar(); },
                    child: AnimatedContainer(
                      duration: Cy.rapido, curve: Cy.salida, width: 56,
                      decoration: BoxDecoration(color: sel ? Cy.tinta : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: sel ? Cy.tinta : Cy.borde)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(i == 1 ? 'Hoy' : dias[d.weekday % 7], style: TextStyle(fontSize: 11, color: sel ? Colors.white70 : Cy.suave, fontWeight: FontWeight.w600)),
                        Text('${d.day}', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: sel ? Colors.white : Cy.tinta)),
                      ]),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _kpi('Reservas', '${lista.length}', '$confirmadas confirmadas')),
              const SizedBox(width: 10),
              Expanded(child: _kpi('Total del día', bs(ingreso), 'reservas confirmadas')),
            ]),
            const SizedBox(height: 16),
            if (_error != null) Aviso(_error!, icono: Icons.wifi_off),
            if (_lista == null && _error == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
            if (_lista != null && lista.isEmpty) const Aviso('No hay reservas este día.', tipo: 'gris', icono: Icons.event_available),
            for (final (i, x) in lista.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Aparecer(
                  retraso: Duration(milliseconds: 30 * i.clamp(0, 6)),
                  child: Presionable(
                    onTap: () => _detalle(x),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          SizedBox(
                            width: 56,
                            child: Column(children: [
                              Text(hhmm(x.r.inicio), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              Text(hhmm(x.r.fin), style: const TextStyle(color: Cy.suave, fontSize: 12)),
                            ]),
                          ),
                          Container(width: 1, height: 40, color: Cy.borde, margin: const EdgeInsets.symmetric(horizontal: 12)),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(x.cliente, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${x.r.cancha} · ${x.r.deporte}', style: const TextStyle(color: Cy.suave, fontSize: 13)),
                            const SizedBox(height: 6),
                            Row(children: [
                              EstadoChip(x.r.checkinEn != null ? 'Llegó' : x.r.estado),
                              if (x.origen == 'manual') const Padding(padding: EdgeInsets.only(left: 6), child: Text('en mostrador', style: TextStyle(fontSize: 11, color: Cy.suave))),
                            ]),
                          ])),
                          const Icon(Icons.chevron_right, color: Cy.suave),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _kpi(String t, String v, String s) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(color: Cy.suave, fontSize: 12)),
            Text(v, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            Text(s, style: const TextStyle(color: Cy.suave, fontSize: 12)),
          ]),
        ),
      );
}

class _Detalle extends StatefulWidget {
  const _Detalle(this.x);
  final ReservaStaff x;
  @override
  State<_Detalle> createState() => _DetalleState();
}

class _DetalleState extends State<_Detalle> {
  bool _ocupado = false;
  String? _error;

  Future<void> _hacer(Future<dynamic> Function() f, String ok) async {
    setState(() { _ocupado = true; _error = null; });
    try {
      await f();
      if (mounted) { avisar(context, ok); Navigator.pop(context, true); }
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    final r = x.r;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(x.cliente, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))), EstadoChip(r.estado)]),
        Text('${r.codigo} · ${x.origen == 'manual' ? 'registrada en el complejo' : 'desde la app'}', style: const TextStyle(color: Cy.suave)),
        const SizedBox(height: 14),
        _fila('Cancha', '${r.cancha} · ${r.deporte}'),
        _fila('Horario', '${hhmm(r.inicio)} a ${hhmm(r.fin)}'),
        _fila('Total', bs(r.total)),
        _fila('Adelanto', bs(r.adelanto)),
        _fila('Saldo a cobrar', bs(r.total - r.adelanto)),
        if (r.checkinEn != null) _fila('Llegó', hhmm(r.checkinEn!)),
        if (_error != null) ...[const SizedBox(height: 12), Aviso(_error!)],
        const SizedBox(height: 16),
        if (r.estado == 'Confirmada' && r.checkinEn == null)
          FilledButton.icon(
            onPressed: _ocupado ? null : () => _hacer(() => Api.i.post('/api/admin/checkin', {'codigo': r.codigo}), 'Check-in de ${x.cliente} listo.'),
            icon: const Icon(Icons.how_to_reg), label: const Text('Registrar llegada'),
          ),
        if (r.activa) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _ocupado ? null : () async {
              final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
                title: const Text('¿Cancelar la reserva?'),
                content: const Text('Se avisará al cliente y, si pagó adelanto, se registrará la devolución.'),
                actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancelar reserva', style: TextStyle(color: Cy.rojo)))],
              ));
              if (ok == true) _hacer(() => Api.i.patch('/api/reservas/${r.id}/cancelar'), 'Reserva cancelada.');
            },
            child: const Text('Cancelar reserva', style: TextStyle(color: Cy.rojo)),
          ),
        ],
      ]),
    );
  }

  Widget _fila(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [Text(a, style: const TextStyle(color: Cy.suave)), const Spacer(), Text(b, style: const TextStyle(fontWeight: FontWeight.w700))]),
      );
}
