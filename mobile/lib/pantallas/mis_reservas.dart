import 'dart:async';
import '../tiempo_real.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/calificar.dart';
import '../widgets/comunes.dart';
import 'reserva.dart';

class MisReservas extends StatefulWidget {
  const MisReservas({super.key});
  @override
  State<MisReservas> createState() => MisReservasState();
}

class MisReservasState extends State<MisReservas> {
  List<Reserva>? _lista;
  String? _error;

  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() {
    super.initState();
    cargar();
    // Cuando el complejo aprueba el pago o cancela, la lista cambia sola
    _vivo = TiempoReal.i.escuchar(tipos: {'reservas', 'pagos'}, alCambiar: cargar);
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  Future<void> cargar() async {
    try {
      final r = await Api.i.get('/api/reservas/mias') as List;
      if (mounted) setState(() { _lista = r.map((x) => Reserva.json(x)).toList(); _error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    final lista = _lista ?? [];
    final proximas = lista.where((r) => r.activa && r.fin.isAfter(ahora)).toList()..sort((a, b) => a.inicio.compareTo(b.inicio));
    final pasadas = lista.where((r) => !proximas.contains(r)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Mis reservas', style: TextStyle(fontWeight: FontWeight.w800))),
      body: Ancho(child: RefreshIndicator(
        onRefresh: cargar,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          if (_error != null) Aviso(_error!, icono: Icons.wifi_off),
          if (_lista == null && _error == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (_lista != null && lista.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Column(children: [
                Icon(Icons.sports_soccer, size: 56, color: Cy.borde),
                SizedBox(height: 12),
                Text('Todavía no reservaste', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text('Busca un complejo en Explorar y elige tu horario.', style: TextStyle(color: Cy.suave)),
              ]),
            ),
          if (proximas.isNotEmpty) const _Titulo('Próximas'),
          for (final (i, r) in proximas.indexed) Aparecer(retraso: Duration(milliseconds: 40 * i.clamp(0, 5)), child: _Fila(r, onCambio: cargar)),
          if (pasadas.isNotEmpty) const _Titulo('Anteriores'),
          for (final r in pasadas) _Fila(r, onCambio: cargar),
        ]),
      )),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 0, 10), child: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Cy.suave)));
}

class _Fila extends StatelessWidget {
  const _Fila(this.r, {required this.onCambio});
  final Reserva r;
  final VoidCallback onCambio;
  @override
  Widget build(BuildContext context) {
    final b = aBolivia(r.inicio);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Presionable(
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaReserva(reservaInicial: r)));
          onCambio();
        },
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 54, padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: r.activa ? Cy.verdeClaro : Cy.fondo, borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Text(dias[b.weekday % 7], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Cy.suave)),
                  Text('${b.day}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  Text(meses[b.month - 1], style: const TextStyle(fontSize: 11, color: Cy.suave)),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${hhmm(r.inicio)} – ${hhmm(r.fin)} · ${r.deporte}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('${r.cancha} · ${r.complejo}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cy.suave, fontSize: 13)),
                const SizedBox(height: 6),
                Row(children: [
                  EstadoChip(r.estado),
                  if (r.miPuntuacion != null) ...[const SizedBox(width: 8), Estrellas(r.miPuntuacion!.toDouble(), tam: 13)],
                ]),
                // Próximas: llegar y contactar a un toque. Jugadas: calificar.
                if (r.activa && r.fin.isAfter(DateTime.now())) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    _Mini(icono: Icons.directions_rounded, texto: 'Cómo llegar', onTap: () => comoLlegar(r.lat, r.lng)),
                    const SizedBox(width: 8),
                    _Mini(icono: Icons.chat_bubble_outline_rounded, texto: 'Contactar', onTap: () => contactarLocal(context, r.telefonoComplejo,
                        mensaje: 'Hola, tengo la reserva ${r.codigo} (${r.cancha}, ${hhmm(r.inicio)}).')),
                  ]),
                ] else if (r.puedeCalificar) ...[
                  const SizedBox(height: 10),
                  _Mini(icono: Icons.star_rounded, texto: 'Calificar', destacado: true, onTap: () async { if (await calificar(context, r)) onCambio(); }),
                ],
              ])),
              const Icon(Icons.chevron_right, color: Cy.suave),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.icono, required this.texto, required this.onTap, this.destacado = false});
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  final bool destacado;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: destacado ? Cy.ambarClaro : Colors.white, borderRadius: BorderRadius.circular(99),
            border: Border.all(color: destacado ? const Color(0xFFF5D58A) : Cy.borde)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 16, color: destacado ? const Color(0xFFF5A524) : Cy.verde),
            const SizedBox(width: 6),
            Text(texto, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}
