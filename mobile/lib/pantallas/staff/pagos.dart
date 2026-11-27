import 'dart:async';
import '../../tiempo_real.dart';
import 'package:flutter/material.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';

/// Comprobantes de adelanto por revisar y devoluciones por hacer.
class PagosStaff extends StatefulWidget {
  const PagosStaff({super.key, required this.complejo, required this.onCambio});
  final ComplejoPersonal complejo;
  final VoidCallback onCambio;
  @override
  State<PagosStaff> createState() => _PagosStaffState();
}

class _PagosStaffState extends State<PagosStaff> {
  List<PagoPendiente>? _lista;
  String? _error;
  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() {
    super.initState();
    _cargar();
    _escuchar();
  }

  void _escuchar() {
    _vivo?.cancel();
    _vivo = TiempoReal.i.escuchar(complejoId: widget.complejo.id, tipos: {'pagos', 'reservas'}, alCambiar: () { _cargar(); widget.onCambio(); });
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  @override
  void didUpdateWidget(covariant PagosStaff oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.complejo.id != widget.complejo.id) { _cargar(); _escuchar(); }
  }

  Future<void> _cargar() async {
    try {
      final r = await Api.i.get('/api/admin/complejos/${widget.complejo.id}/pagos/pendientes') as List;
      if (mounted) setState(() { _lista = r.map((x) => PagoPendiente.json(x)).toList(); _error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _validar(PagoPendiente p, bool aprobar) async {
    String? motivo;
    if (!aprobar && p.tipo == 'adelanto') {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
        title: const Text('Rechazar comprobante'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Motivo', hintText: 'Ej.: el monto no coincide')),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')), FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: Cy.rojo), onPressed: () => Navigator.pop(context, true), child: const Text('Rechazar'))],
      ));
      if (ok != true) return;
      motivo = ctrl.text.trim().isEmpty ? 'sin detalle' : ctrl.text.trim();
    }
    try {
      await Api.i.patch('/api/admin/pagos/${p.pagoId}/validar', {'aprobar': aprobar, 'motivo': motivo});
      if (!mounted) return;
      avisar(context, p.tipo == 'reembolso' ? 'Devolución marcada como hecha.' : aprobar ? 'Pago aprobado: ${p.reserva.cliente} ya tiene su ticket.' : 'Comprobante rechazado.');
      _cargar();
      widget.onCambio();
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  void _verImagen(String url) => showDialog(
        context: context,
        builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: InteractiveViewer(child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Padding(padding: EdgeInsets.all(30), child: Text('No se pudo cargar la imagen')))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final lista = _lista ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Pagos por revisar', style: TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(
        child: RefreshIndicator(
          onRefresh: _cargar,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            if (_error != null) Aviso(_error!),
            if (_lista == null && _error == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
            if (_lista != null && lista.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Column(children: [
                  Icon(Icons.task_alt, size: 56, color: Cy.verde),
                  SizedBox(height: 10),
                  Text('Todo al día', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text('No hay comprobantes por revisar.', style: TextStyle(color: Cy.suave)),
                ]),
              ),
            for (final (i, p) in lista.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Aparecer(
                  retraso: Duration(milliseconds: 40 * i.clamp(0, 5)),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (p.comprobanteUrl != null)
                            GestureDetector(
                              onTap: () => _verImagen(p.comprobanteUrl!),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(p.comprobanteUrl!, width: 64, height: 86, fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(width: 64, height: 86, color: Cy.fondo, child: const Icon(Icons.image_not_supported))),
                              ),
                            ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.tipo == 'reembolso' ? 'DEVOLVER' : 'ADELANTO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.tipo == 'reembolso' ? Cy.ambar : Cy.azul, letterSpacing: .5)),
                            Text(p.reserva.cliente, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            Text('${p.reserva.r.cancha} · ${fechaLarga(p.reserva.r.inicio)}, ${hhmm(p.reserva.r.inicio)}', style: const TextStyle(color: Cy.suave, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text(bs(p.monto), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          ])),
                        ]),
                        const SizedBox(height: 12),
                        if (p.tipo == 'reembolso')
                          FilledButton(onPressed: () => _validar(p, true), child: Text('Ya devolví ${bs(p.monto)}'))
                        else
                          Row(children: [
                            Expanded(child: OutlinedButton(onPressed: () => _validar(p, false), child: const Text('Rechazar', style: TextStyle(color: Cy.rojo)))),
                            const SizedBox(width: 10),
                            Expanded(flex: 2, child: FilledButton(onPressed: () => _validar(p, true), child: const Text('Aprobar'))),
                          ]),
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
}
