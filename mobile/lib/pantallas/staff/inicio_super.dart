import 'dart:async';
import '../../tiempo_real.dart';
import 'package:flutter/material.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../sesion.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';

/// App del superadmin: aprobar complejos y controlar lo que cobra CanchaYa.
class InicioSuper extends StatefulWidget {
  const InicioSuper({super.key});
  @override
  State<InicioSuper> createState() => _InicioSuperState();
}

class _InicioSuperState extends State<InicioSuper> {
  int _i = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _i, children: const [_Cobros(), _Solicitudes(), _Cuenta()]),
      bottomNavigationBar: NavFlotante(
        indice: _i,
        onCambio: (i) => setState(() => _i = i),
        items: const [
          (icono: Icons.payments_outlined, activo: Icons.payments_rounded, texto: 'Cobros', aviso: 0),
          (icono: Icons.verified_outlined, activo: Icons.verified_rounded, texto: 'Complejos', aviso: 0),
          (icono: Icons.person_outline_rounded, activo: Icons.person_rounded, texto: 'Cuenta', aviso: 0),
        ],
      ),
    );
  }
}

class _Cobros extends StatefulWidget {
  const _Cobros();
  @override
  State<_Cobros> createState() => _CobrosState();
}

class _CobrosState extends State<_Cobros> {
  Map<String, dynamic>? _r;
  String? _error;
  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() { super.initState(); _cargar(); _vivo = TiempoReal.i.escuchar(tipos: {'cobros'}, alCambiar: _cargar); }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  Future<void> _cargar() async {
    try {
      final r = await Api.i.get('/api/super/cobros') as Map<String, dynamic>;
      if (mounted) setState(() { _r = r; _error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _revisar(Liquidacion l, bool aprobar) async {
    try {
      await Api.i.patch('/api/super/liquidaciones/${l.id}', {'aprobar': aprobar, 'motivo': aprobar ? null : 'El comprobante no coincide'});
      if (mounted) avisar(context, aprobar ? 'Pago de ${l.complejo} confirmado.' : 'Pago rechazado.');
      _cargar();
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  Future<void> _corte() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('¿Hacer el corte ahora?'),
      content: const Text('Se agrupa lo acumulado de todos los complejos y se les avisa cuánto deben pagar.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')), FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(context, true), child: const Text('Hacer corte'))],
    ));
    if (ok != true) return;
    try {
      final n = await Api.i.post('/api/super/liquidaciones', {'complejoId': null, 'hasta': fechaIso(hoyBolivia())}) as List;
      if (mounted) avisar(context, 'Se generaron ${n.length} liquidaciones.');
      _cargar();
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final porRevisar = r == null ? <Liquidacion>[] : (r['porRevisar'] as List).map((x) => Liquidacion.json(x)).toList();
    final complejos = r == null ? [] : r['complejos'] as List;
    double n(String k) => ((r?[k] as num?) ?? 0).toDouble();
    return Scaffold(
      appBar: AppBar(title: const Text('Cobros de CanchaYa', style: TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(
        child: RefreshIndicator(
          onRefresh: _cargar,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            if (_error != null) Aviso(_error!),
            if (r == null && _error == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
            if (r != null) ...[
              Row(children: [
                Expanded(child: _kpi('Acumulado', bs(n('totalPorLiquidar')), Cy.tinta)),
                const SizedBox(width: 8),
                Expanded(child: _kpi('Por cobrar', bs(n('totalAdeudado')), Cy.ambar)),
                const SizedBox(width: 8),
                Expanded(child: _kpi('Este mes', bs(n('cobradoEsteMes')), Cy.verde)),
              ]),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: n('totalPorLiquidar') > 0 ? _corte : null, icon: const Icon(Icons.content_cut), label: const Text('Hacer corte ahora')),
              const SizedBox(height: 18),
              if (porRevisar.isNotEmpty) ...[
                Text('Pagos por confirmar · ${porRevisar.length}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final l in porRevisar)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            if (l.comprobanteUrl != null)
                              ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(l.comprobanteUrl!, width: 56, height: 72, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 56))),
                            const SizedBox(width: 12),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(l.complejo, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${l.reservas} reservas', style: const TextStyle(color: Cy.suave)),
                              Text(bs(l.total), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                            ])),
                          ]),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(child: OutlinedButton(onPressed: () => _revisar(l, false), child: const Text('Rechazar', style: TextStyle(color: Cy.rojo)))),
                            const SizedBox(width: 8),
                            Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => _revisar(l, true), child: const Text('Confirmar'))),
                          ]),
                        ]),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
              ],
              const Text('Por complejo', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final c in complejos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      title: Text(c['complejo'], style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${(c['porcentaje'] as num)} % · acumulado ${bs(c['porLiquidar'] as num)} (${c['reservasPorLiquidar']})'),
                      trailing: (c['adeudado'] as num) > 0
                          ? Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(bs(c['adeudado'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: c['tieneVencidas'] == true ? Cy.rojo : Cy.ambar)),
                              Text(c['tieneVencidas'] == true ? 'vencida' : 'debe', style: const TextStyle(fontSize: 11, color: Cy.suave)),
                            ])
                          : const Icon(Icons.check_circle_outline, color: Cy.verde),
                    ),
                  ),
                ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _kpi(String t, String v, Color color) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(color: Cy.suave, fontSize: 12)),
            FittedBox(child: Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color))),
          ]),
        ),
      );
}

class _Solicitudes extends StatefulWidget {
  const _Solicitudes();
  @override
  State<_Solicitudes> createState() => _SolicitudesState();
}

class _SolicitudesState extends State<_Solicitudes> {
  List<ComplejoResumen>? _pendientes;

  @override
  void initState() { super.initState(); _cargar(); }

  Future<void> _cargar() async {
    try {
      final r = await Api.i.get('/api/admin/complejos/pendientes') as List;
      if (mounted) setState(() => _pendientes = r.map((x) => ComplejoResumen.json(x)).toList());
    } catch (_) {}
  }

  Future<void> _cambiar(ComplejoResumen c, String estado) async {
    try {
      await Api.i.patch('/api/admin/complejos/${c.id}/estado?estado=$estado');
      if (mounted) avisar(context, estado == 'aprobado' ? '${c.nombre} ya aparece en la app.' : '${c.nombre} rechazado.');
      _cargar();
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _pendientes ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitudes de complejos', style: TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(
        child: RefreshIndicator(
          onRefresh: _cargar,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            if (_pendientes != null && lista.isEmpty) const Aviso('No hay solicitudes nuevas.', tipo: 'gris', icono: Icons.inbox),
            for (final c in lista)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(c.nombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(c.direccion, style: const TextStyle(color: Cy.suave)),
                      Text(c.deportes.isEmpty ? 'Todavía sin canchas' : c.deportes.map((d) => d.nombre).join(', '), style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(child: OutlinedButton(onPressed: () => _cambiar(c, 'suspendido'), child: const Text('Rechazar', style: TextStyle(color: Cy.rojo)))),
                        const SizedBox(width: 8),
                        Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => _cambiar(c, 'aprobado'), child: const Text('Aprobar'))),
                      ]),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Cuenta extends StatelessWidget {
  const _Cuenta();
  @override
  Widget build(BuildContext context) {
    final u = Sesion.i.usuario!;
    return Scaffold(
      appBar: AppBar(title: const Text('Cuenta', style: TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Card(child: ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFFEDE9FE), child: Icon(Icons.shield_outlined, color: Color(0xFF7C3AED))), title: Text(u.nombre, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text('Superadmin · ${u.email}'))),
          const SizedBox(height: 12),
          const Aviso('Deportes, parámetros de cobro y el QR de CanchaYa se configuran en el panel web.', tipo: 'gris', icono: Icons.computer),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(onPressed: () => Sesion.i.cambiarModoCliente(true), icon: const Icon(Icons.sports_soccer), label: const Text('Ver la app como cliente')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: Sesion.i.salir, icon: const Icon(Icons.logout), label: const Text('Cerrar sesión')),
        ]),
      ),
    );
  }
}
