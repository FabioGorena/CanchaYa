import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../modelos.dart';
import '../widgets/calificar.dart';
import '../widgets/comunes.dart';

import 'complejo.dart';
import 'explorar.dart';
import 'mis_reservas.dart';
import 'perfil.dart';
import 'torneos/torneo_detalle.dart';
import 'torneos/torneos.dart';

/// Pestañas principales: explorar, torneos, mis reservas y perfil.
class Inicio extends StatefulWidget {
  const Inicio({super.key});
  @override
  State<Inicio> createState() => _InicioState();
}

bool _abiertoPorQr = false;
bool _preguntado = false;   // la invitación a calificar sale como mucho una vez por apertura

class _InicioState extends State<Inicio> {
  int _i = 0;
  final _reservas = GlobalKey<MisReservasState>();
  final _torneos = GlobalKey<TorneosState>();

  /// Si jugaste hace poco (llegaste y ya terminó la hora), la app te pregunta qué te pareció. Solo una vez por reserva.
  Future<void> _preguntarPartido() async {
    try {
      final lista = (await Api.i.get('/api/reservas/mias') as List).map((x) => Reserva.json(x)).toList();
      // Solo el último partido jugado (de las últimas 48 h), y una sola vez: no se insiste con los anteriores
      if (_preguntado) return;
      _preguntado = true;
      final hace = DateTime.now().subtract(const Duration(hours: 48));
      final jugadas = lista.where((r) => r.checkinEn != null && r.fin.isBefore(DateTime.now()) && r.fin.isAfter(hace)).toList()
        ..sort((a, b) => b.fin.compareTo(a.fin));
      final r = jugadas.firstOrNull;
      if (r == null || !r.puedeCalificar || !mounted) return;
      final prefs = await SharedPreferences.getInstance();
      final vistas = prefs.getStringList('cy_preguntadas') ?? [];
      if (vistas.contains('${r.id}')) return;
      await prefs.setStringList('cy_preguntadas', [...vistas, '${r.id}']);
      if (!mounted) return;
      if (await calificar(context, r)) _reservas.currentState?.cargar();
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1600), _preguntarPartido);
    // Si se entró con el QR de un complejo (…/app/?complejo=1), se abre directo ese complejo
    final id = int.tryParse(Uri.base.queryParameters['complejo'] ?? '');
    if (id != null && !_abiertoPorQr) {
      _abiertoPorQr = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final reservo = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PantallaComplejo(id: id, nombre: 'Complejo')));
        if (reservo == true && mounted) { setState(() => _i = 2); _reservas.currentState?.cargar(); }
      });
    }
    // …/app/?torneo=5 abre directo ese torneo (enlace que comparten los capitanes)
    final t = int.tryParse(Uri.base.queryParameters['torneo'] ?? '');
    if (t != null && !_abiertoPorQr) {
      _abiertoPorQr = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() => _i = 1);
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => TorneoDetallePantalla(id: t, codigo: Uri.base.queryParameters['codigo'])));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _i, children: [
        Explorar(onReservado: () { setState(() => _i = 2); _reservas.currentState?.cargar(); }),
        Torneos(key: _torneos),
        MisReservas(key: _reservas),
        const Perfil(),
      ]),
      bottomNavigationBar: NavFlotante(
        indice: _i,
        onCambio: (i) {
          setState(() => _i = i);
          if (i == 1) _torneos.currentState?.cargar(silencioso: true);
          if (i == 2) _reservas.currentState?.cargar();
        },
        items: const [
          (icono: Icons.explore_outlined, activo: Icons.explore_rounded, texto: 'Explorar', aviso: 0),
          (icono: Icons.emoji_events_outlined, activo: Icons.emoji_events_rounded, texto: 'Torneos', aviso: 0),
          (icono: Icons.confirmation_number_outlined, activo: Icons.confirmation_number_rounded, texto: 'Reservas', aviso: 0),
          (icono: Icons.person_outline_rounded, activo: Icons.person_rounded, texto: 'Perfil', aviso: 0),
        ],
      ),
    );
  }
}
