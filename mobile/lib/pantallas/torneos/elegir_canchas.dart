import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api.dart';
import '../../modelos_torneo.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';

/// Lista de canchas del deporte con su disponibilidad para el horario del torneo.
/// Cada cancha dice "Libre todo el horario" o cuántos choques tiene (reservas o bloqueos), y se eligen tocándolas.
class ElegirCanchas extends StatefulWidget {
  const ElegirCanchas({
    super.key, required this.complejoId, required this.deporteId, required this.desde, required this.hasta,
    required this.dias, required this.horaInicio, required this.horaFin, required this.necesarias,
    required this.elegidas, required this.onCambio, this.torneoId, this.soloMirar = false,
  });
  final int complejoId, deporteId, dias, horaInicio, horaFin, necesarias;
  final DateTime desde, hasta;
  final int? torneoId;
  final Set<int> elegidas;
  final ValueChanged<Set<int>> onCambio;
  /// Para el jugador que propone: solo ve cuántas hay libres, no elige.
  final bool soloMirar;
  @override
  State<ElegirCanchas> createState() => _ElegirCanchasState();
}

class _ElegirCanchasState extends State<ElegirCanchas> {
  List<CanchaDisponible>? _l;
  String? _error;
  Timer? _espera;
  String _clave = '';

  @override
  void initState() { super.initState(); _pedir(); }

  @override
  void didUpdateWidget(covariant ElegirCanchas old) { super.didUpdateWidget(old); _pedir(); }

  @override
  void dispose() { _espera?.cancel(); super.dispose(); }

  void _pedir() {
    final w = widget;
    final clave = '${w.complejoId}-${w.deporteId}-${w.desde}-${w.hasta}-${w.dias}-${w.horaInicio}-${w.horaFin}';
    if (clave == _clave) return;
    _clave = clave;
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), () async {
      setState(() { _l = null; _error = null; });
      try {
        final d = await Api.i.post('/api/torneos/disponibilidad', {
          'complejoId': w.complejoId, 'deporteId': w.deporteId, 'fechaInicio': fechaIso(w.desde), 'fechaFin': fechaIso(w.hasta),
          'diasSemana': w.dias, 'horaInicio': '${w.horaInicio.toString().padLeft(2, '0')}:00', 'horaFin': '${w.horaFin.toString().padLeft(2, '0')}:00',
          'torneoId': w.torneoId,
        }) as List;
        if (!mounted || clave != _clave) return;
        final l = d.map((x) => CanchaDisponible.json(x)).toList();
        setState(() => _l = l);
        // Si todavía no eligió, se sugieren las primeras libres
        if (!w.soloMirar && w.elegidas.isEmpty) {
          final libres = l.where((c) => c.libre).take(w.necesarias).map((c) => c.id).toSet();
          if (libres.isNotEmpty) w.onCambio(libres);
        } else if (!w.soloMirar) {
          // Se sueltan las que ahora tienen choques
          final siguen = w.elegidas.where((id) => l.any((c) => c.id == id && c.libre)).toSet();
          if (siguen.length != w.elegidas.length) w.onCambio(siguen);
        }
      } on ApiError catch (e) {
        if (mounted && clave == _clave) setState(() => _error = e.mensaje);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    if (_error != null) return Aviso(_error!, tipo: 'ambar');
    if (l == null) return const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: LinearProgressIndicator());
    final libres = l.where((c) => c.libre).length;
    if (widget.soloMirar) {
      final ok = libres >= widget.necesarias;
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: ok ? Cy.verdeClaro : const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.info_rounded, color: ok ? Cy.verdeOsc : const Color(0xFFB45309), size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(
            ok ? 'Hay $libres ${libres == 1 ? 'cancha libre' : 'canchas libres'} en ese horario. El complejo las aparta al aceptar.'
               : libres == 0 ? 'Ahora no hay canchas libres todo ese horario. Prueba otras horas o días: el complejo igual puede ajustarlo.'
               : 'Solo hay $libres libre${libres == 1 ? '' : 's'} y pides ${widget.necesarias}. Prueba otro horario o pide menos canchas.',
            style: TextStyle(fontSize: 13, height: 1.3, color: ok ? Cy.verdeOsc : const Color(0xFF92400E)),
          )),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, c) in l.indexed)
        Aparecer(
          retraso: Duration(milliseconds: 40 * i),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Presionable(
              onTap: !c.libre ? null : () {
                HapticFeedback.selectionClick();
                final s = {...widget.elegidas};
                s.contains(c.id) ? s.remove(c.id) : s.add(c.id);
                widget.onCambio(s);
              },
              child: AnimatedContainer(
                duration: Cy.rapido,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: widget.elegidas.contains(c.id) ? Cy.tinta : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: widget.elegidas.contains(c.id) ? Cy.tinta : Cy.borde),
                ),
                child: Row(children: [
                  Icon(
                    !c.libre ? Icons.block_rounded : widget.elegidas.contains(c.id) ? Icons.check_circle_rounded : Icons.radio_button_off_rounded,
                    color: !c.libre ? Cy.rojo : widget.elegidas.contains(c.id) ? Cy.lima : Cy.suave,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.nombre, style: TextStyle(fontWeight: FontWeight.w800, color: widget.elegidas.contains(c.id) ? Colors.white : Cy.tinta)),
                    Text(c.libre ? 'Libre todo el horario' : '${c.choques} ${c.choques == 1 ? 'choque' : 'choques'}: ${c.detalle.first}${c.choques > 1 ? '…' : ''}',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: !c.libre ? Cy.rojo : widget.elegidas.contains(c.id) ? const Color(0xFFB9CEC0) : Cy.verde)),
                  ])),
                ]),
              ),
            ),
          ),
        ),
      if (l.isNotEmpty)
        Text(
          widget.elegidas.length == widget.necesarias ? '✓ ${widget.necesarias} ${widget.necesarias == 1 ? 'cancha elegida' : 'canchas elegidas'}'
              : 'Elige ${widget.necesarias} ${widget.necesarias == 1 ? 'cancha' : 'canchas'} (llevas ${widget.elegidas.length})',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: widget.elegidas.length == widget.necesarias ? Cy.verde : Cy.suave),
        ),
    ]);
  }
}

/// Hoja para el complejo: elegir qué canchas aparta (al aceptar una propuesta o al cambiarlas). Devuelve los ids.
Future<Set<int>?> elegirCanchasTorneo(BuildContext context, TorneoDetalle t, {required String accion}) =>
    showModalBottomSheet<Set<int>>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _HojaCanchas(t: t, accion: accion));

class _HojaCanchas extends StatefulWidget {
  const _HojaCanchas({required this.t, required this.accion});
  final TorneoDetalle t;
  final String accion;
  @override
  State<_HojaCanchas> createState() => _HojaCanchasState();
}

class _HojaCanchasState extends State<_HojaCanchas> {
  late Set<int> _elegidas = widget.t.horario.canchas.map((c) => c.id).toSet();
  @override
  Widget build(BuildContext context) {
    final t = widget.t, h = t.horario;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Canchas para el torneo', style: titulo(24)),
        const SizedBox(height: 4),
        Text('${h.texto} · ${h.turnos} ${h.turnos == 1 ? 'día' : 'días'} de juego. Quedan bloqueadas para reservas en ese horario.', style: const TextStyle(color: Cy.suave, height: 1.35)),
        const SizedBox(height: 16),
        ElegirCanchas(
          complejoId: t.r.complejoId, deporteId: t.r.deporteId, desde: t.r.fechaInicio, hasta: t.r.fechaFin,
          dias: h.diasSemana, horaInicio: h.desde, horaFin: h.hasta, necesarias: h.canchasNecesarias, torneoId: t.r.id,
          elegidas: _elegidas, onCambio: (s) => setState(() => _elegidas = s),
        ),
        const SizedBox(height: 16),
        BotonPrincipal(texto: widget.accion, icono: Icons.event_available_rounded, onTap: _elegidas.isEmpty ? null : () => Navigator.pop(context, _elegidas)),
      ]),
    );
  }
}
