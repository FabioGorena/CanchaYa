import 'package:flutter/material.dart';

import '../../api.dart';
import '../../modelos_torneo.dart';
import '../../tema.dart';
import '../../tiempo_real.dart';
import '../../widgets/comunes.dart';
import 'crear_torneo.dart';
import 'torneo_detalle.dart';
import 'torneos.dart';

/// Para el personal del complejo: solicitudes de torneo por responder y los torneos del complejo.
class TorneosComplejo extends StatefulWidget {
  const TorneosComplejo({super.key, required this.complejoId});
  final int complejoId;
  @override
  State<TorneosComplejo> createState() => _TorneosComplejoState();
}

class _TorneosComplejoState extends State<TorneosComplejo> {
  List<TorneoResumen>? _l;
  String? _error;
  dynamic _sub;

  @override
  void initState() {
    super.initState();
    _cargar();
    _sub = TiempoReal.i.escuchar(tipos: {'torneos'}, alCambiar: _cargar);
  }

  @override
  void dispose() { _sub?.cancel(); super.dispose(); }

  Future<void> _cargar() async {
    try {
      final d = await Api.i.get('/api/admin/complejos/${widget.complejoId}/torneos') as List;
      setState(() { _l = d.map((x) => TorneoResumen.json(x)).toList(); _error = null; });
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  Future<void> _abrir(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TorneoDetallePantalla(id: id)));
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    final grupos = <(String, List<TorneoResumen>)>[
      if (l != null) ...[
        ('Solicitudes por responder', l.where((t) => t.estado == 'solicitado').toList()),
        ('En juego', l.where((t) => t.estado == 'en_curso').toList()),
        ('Inscripciones abiertas', l.where((t) => t.estado == 'inscripciones').toList()),
        ('Terminados', l.where((t) => t.estado == 'finalizado').toList()),
        ('Rechazados y cancelados', l.where((t) => t.estado == 'rechazado' || t.estado == 'cancelado').toList()),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Torneos del complejo')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Cy.tinta, foregroundColor: Colors.white,
        onPressed: () async {
          final id = await Navigator.of(context).push<int>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => CrearTorneo(complejoId: widget.complejoId)));
          if (id != null) { await _cargar(); _abrir(id); }
        },
        icon: const Icon(Icons.add_rounded), label: const Text('Crear torneo'),
      ),
      body: l == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Padding(padding: const EdgeInsets.all(20), child: Aviso(_error!)))
          : RefreshIndicator(
              onRefresh: _cargar,
              child: Ancho(
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
                  if (l.isEmpty)
                    const Padding(padding: EdgeInsets.only(top: 40), child: Aviso('Todavía no hay torneos. Crea uno o espera las propuestas de los jugadores: te llegan aquí para aceptarlas o rechazarlas.', tipo: 'gris')),
                  for (final (titulo_, lista) in grupos)
                    if (lista.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                        child: Row(children: [
                          Text(titulo_, style: titulo(18)),
                          if (titulo_.startsWith('Solicitudes')) ...[
                            const SizedBox(width: 8),
                            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFFF5A3C), borderRadius: BorderRadius.circular(99)),
                                child: Text('${lista.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))),
                          ],
                        ]),
                      ),
                      for (final t in lista) Padding(padding: const EdgeInsets.only(bottom: 12), child: TarjetaTorneo(t: t, onTap: () => _abrir(t.id))),
                    ],
                ]),
              ),
            ),
    );
  }
}
