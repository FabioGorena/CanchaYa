import 'package:flutter/material.dart';

import '../api.dart';
import '../modelos_torneo.dart';
import '../tema.dart';

/// "¿A dónde va tu inscripción?": barra que se llena por partes (canchas, premio, organizador) y su leyenda.
class BarraDesglose extends StatelessWidget {
  const BarraDesglose({super.key, required this.d, this.encabezado = '¿A dónde va tu inscripción?', this.oscuro = false});
  final Desglose d;
  final String encabezado;
  final bool oscuro;

  static const _cCancha = Color(0xFF15803D), _cPremio = Color(0xFFF5B83D), _cOrg = Color(0xFF7C3AED);

  @override
  Widget build(BuildContext context) {
    if (d.precio <= 0) return const SizedBox.shrink();
    final partes = [
      (d.canchas, _cCancha, 'Complejo (canchas, árbitro, luz)'),
      if (d.premio > 0) (d.premio, _cPremio, 'Fondo del premio'),
      if (d.organizador > 0) (d.organizador, _cOrg, 'Organizador'),
    ];
    final texto = oscuro ? Colors.white : Cy.tinta;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(encabezado.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: .8, fontWeight: FontWeight.w800, color: oscuro ? const Color(0xFF9DB0A3) : Cy.suave))),
        Text(bs(d.precio), style: titulo(16, color: texto)),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 900), curve: Cy.salida,
          builder: (_, v, _) => SizedBox(
            height: 12,
            child: Row(children: [
              for (final (i, (monto, color, _)) in partes.indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: (monto * 100).round().clamp(1, 1 << 30),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    // Cada parte se llena un poquito después de la anterior
                    child: FractionallySizedBox(widthFactor: ((v * partes.length) - i).clamp(0.0, 1.0), child: Container(color: color)),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      for (final (monto, color, nombre) in partes)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 8),
            Expanded(child: Text(nombre, style: TextStyle(fontSize: 13, color: texto))),
            Text(bs(monto), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: texto)),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          Icon(Icons.verified_user_rounded, size: 15, color: oscuro ? Cy.lima : Cy.verde),
          const SizedBox(width: 6),
          Expanded(child: Text('Pagas solo al QR del complejo, nunca a una persona.', style: TextStyle(fontSize: 12, color: oscuro ? const Color(0xFFB9CEC0) : Cy.suave))),
        ]),
      ),
    ]);
  }
}
