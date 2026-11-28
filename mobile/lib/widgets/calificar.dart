import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../modelos.dart';
import '../tema.dart';
import 'celebracion.dart';
import 'comunes.dart';

/// Abre Google Maps con la ruta hasta el complejo.
Future<void> comoLlegar(double lat, double lng) =>
    launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'), mode: LaunchMode.externalApplication);

/// Contacto con el local: WhatsApp o llamada.
Future<void> contactarLocal(BuildContext context, String? telefono, {String? mensaje}) async {
  final num = (telefono ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (num.isEmpty) { avisar(context, 'El complejo no dejó un número de contacto.', error: true); return; }
  final opcion = await showModalBottomSheet<String>(
    context: context, showDragHandle: true, backgroundColor: Colors.white,
    builder: (_) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)), title: const Text('Escribir por WhatsApp'), subtitle: Text(num), onTap: () => Navigator.pop(context, 'wa')),
        ListTile(leading: const Icon(Icons.call_rounded, color: Cy.verde), title: const Text('Llamar'), subtitle: Text(num), onTap: () => Navigator.pop(context, 'tel')),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (opcion == 'wa') {
    final texto = mensaje == null ? '' : '?text=${Uri.encodeComponent(mensaje)}';
    await launchUrl(Uri.parse('https://wa.me/${num.length == 8 ? '591$num' : num}$texto'), mode: LaunchMode.externalApplication);
  } else if (opcion == 'tel') {
    await launchUrl(Uri.parse('tel:$num'));
  }
}

/// Botones "Cómo llegar" y "Contactar" de una reserva.
class AccionesReserva extends StatelessWidget {
  const AccionesReserva({super.key, required this.r});
  final Reserva r;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => comoLlegar(r.lat, r.lng), icon: const Icon(Icons.directions_rounded), label: const Text('Cómo llegar'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(
          onPressed: () => contactarLocal(context, r.telefonoComplejo, mensaje: 'Hola, tengo la reserva ${r.codigo} (${r.cancha}, ${hhmm(r.inicio)}).'),
          icon: const Icon(Icons.chat_bubble_outline_rounded), label: const Text('Contactar'))),
      ]);
}

/// Hoja para calificar el complejo después de jugar. Devuelve true si se envió.
Future<bool> calificar(BuildContext context, Reserva r) async {
  final ok = await showModalBottomSheet<bool>(
    context: context, isScrollControlled: true, showDragHandle: true, backgroundColor: Colors.white, useSafeArea: true,
    builder: (_) => _HojaCalificar(r: r),
  );
  return ok == true;
}

/// Lo que se puede marcar cambia con la nota: con 1-2 estrellas se pregunta qué falló,
/// con 3 qué podría mejorar y con 4-5 qué estuvo bien.
List<String> _etiquetas(int nota) => switch (nota) {
      1 || 2 => ['Cancha en mal estado', 'Poca iluminación', 'Me hicieron esperar', 'Mala atención', 'Sucio', 'Muy caro', 'No respetaron mi reserva'],
      3 => ['El piso podría mejorar', 'Falta luz', 'Demoras al entrar', 'Atención regular', 'Baños descuidados', 'Algo caro'],
      _ => ['Cancha en buen estado', 'Buena iluminación', 'Puntuales', 'Buena atención', 'Limpio', 'Buen precio'],
    };
const _preguntas = ['', '¿Qué salió mal?', '¿Qué salió mal?', '¿Qué podría mejorar?', '¿Qué te gustó?', '¿Qué te gustó?'];
const _frases = ['', 'Muy malo', 'Malo', 'Regular', 'Bueno', '¡Excelente!'];

class _HojaCalificar extends StatefulWidget {
  const _HojaCalificar({required this.r});
  final Reserva r;
  @override
  State<_HojaCalificar> createState() => _HojaCalificarState();
}

class _HojaCalificarState extends State<_HojaCalificar> {
  int _nota = 0;
  final _elegidas = <String>{};
  final _texto = TextEditingController();
  bool _enviando = false;
  String? _error;

  int _grupo(int n) => n <= 2 ? 0 : n == 3 ? 1 : 2;

  Future<void> _enviar() async {
    setState(() { _enviando = true; _error = null; });
    final partes = [if (_elegidas.isNotEmpty) _elegidas.join(' · '), if (_texto.text.trim().isNotEmpty) _texto.text.trim()];
    try {
      await Api.i.post('/api/reservas/${widget.r.id}/resena', {'puntuacion': _nota, 'comentario': partes.isEmpty ? null : partes.join('. ')});
      HapticFeedback.mediumImpact();
      if (mounted && _nota == 5) celebrar(context);
      if (mounted) { Navigator.pop(context, true); avisar(context, '¡Gracias! Tu opinión ayuda a otros jugadores.'); }
    } on ApiError catch (e) {
      setState(() { _error = e.mensaje; _enviando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('¿Qué tal estuvo el partido?', style: titulo(24)),
          const SizedBox(height: 4),
          Text('${r.cancha} · ${r.complejo}, ${fechaLarga(r.inicio)}', style: const TextStyle(color: Cy.suave)),
          const SizedBox(height: 18),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++) _Estrella(llena: _nota >= i, retraso: i, onTap: () { HapticFeedback.selectionClick(); setState(() { if (_grupo(i) != _grupo(_nota)) _elegidas.clear(); _nota = i; }); }),
          ]),
          const SizedBox(height: 6),
          AnimatedSwitcher(
            duration: Cy.rapido,
            child: Text(_frases[_nota], key: ValueKey(_nota), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Cy.ambar)),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260), curve: Cy.salida, alignment: Alignment.topCenter,
            child: _nota == 0 ? const SizedBox(width: double.infinity) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 14),
              Text(_preguntas[_nota], style: const TextStyle(fontSize: 12, letterSpacing: .6, fontWeight: FontWeight.w800, color: Cy.suave)),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (h, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(a), child: h)),
                child: Wrap(key: ValueKey(_grupo(_nota)), spacing: 8, runSpacing: 8, children: [
                for (final e in _etiquetas(_nota))
                  FichaCy(
                    texto: e, elegida: _elegidas.contains(e),
                    icono: _elegidas.contains(e) ? Icons.check_rounded : null,
                    onTap: () => setState(() => _elegidas.contains(e) ? _elegidas.remove(e) : _elegidas.add(e)),
                  ),
              ])),
              const SizedBox(height: 12),
              TextField(controller: _texto, maxLines: 3, maxLength: 400, decoration: InputDecoration(hintText: _nota <= 2 ? 'Cuéntale al complejo qué pasó (opcional)' : 'Cuéntales a otros cómo te fue (opcional)')),
              if (_error != null) ...[const SizedBox(height: 4), Aviso(_error!)],
              const SizedBox(height: 8),
              BotonPrincipal(texto: 'Enviar calificación', cargando: _enviando, onTap: _enviar, icono: Icons.send_rounded),
            ]),
          ),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Ahora no')),
        ]),
      ),
    );
  }
}

/// Estrella que rebota al marcarse.
class _Estrella extends StatelessWidget {
  const _Estrella({required this.llena, required this.retraso, required this.onTap});
  final bool llena;
  final int retraso;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: llena ? 1 : 0),
            duration: Duration(milliseconds: 260 + retraso * 30),
            curve: Curves.easeOutBack,
            builder: (_, v, _) => Transform.scale(
              scale: 1 + .18 * v * (1 - v) * 4,   // se infla en el medio de la transición y vuelve
              child: Icon(llena ? Icons.star_rounded : Icons.star_outline_rounded, size: 46, color: Color.lerp(const Color(0xFFCBD5CE), const Color(0xFFF5A524), v)),
            ),
          ),
        ),
      );
}
