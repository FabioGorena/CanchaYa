import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../modelos_torneo.dart';
import '../../sesion.dart';
import '../../tema.dart';
import '../../tiempo_real.dart';
import '../../widgets/calificar.dart' show comoLlegar;
import '../../widgets/celebracion.dart';
import '../../widgets/desglose.dart';
import '../../widgets/comunes.dart';
import '../../widgets/llave.dart';
import '../../widgets/momentos.dart';
import 'elegir_canchas.dart';
import 'torneos.dart';

/// Campeones ya festejados en esta apertura (para no lanzar papelitos cada vez que se entra).
final _festejados = <int>{};

/// Detalle de un torneo: portada, datos, equipos, llave o fixture y tabla.
/// Si gestionas el torneo, aquí mismo aceptas la solicitud, lo inicias, asignas canchas y cargas resultados.
class TorneoDetallePantalla extends StatefulWidget {
  const TorneoDetallePantalla({super.key, required this.id, this.codigo});
  final int id;
  /// Código de equipo que vino en el enlace de invitación (…?torneo=1&codigo=ABC123)
  final String? codigo;
  @override
  State<TorneoDetallePantalla> createState() => _TorneoDetalleState();
}

class _TorneoDetalleState extends State<TorneoDetallePantalla> {
  TorneoDetalle? _t;
  String? _error;
  String _pestana = 'equipos';
  bool _ocupado = false;
  bool _ofrecido = false;
  dynamic _sub;

  @override
  void initState() {
    super.initState();
    _cargar();
    _sub = TiempoReal.i.escuchar(tipos: {'torneos'}, alCambiar: () => _cargar());
  }

  @override
  void dispose() { _sub?.cancel(); super.dispose(); }

  Future<void> _cargar() async {
    try {
      final t = TorneoDetalle.json(await Api.i.get('/api/torneos/${widget.id}'));
      final antes = _t;
      final antesPago = antes?.miEquipo?.pagoEstado;
      setState(() {
        _t = t;
        _error = null;
        // Al arrancar, se pasa directo a la llave / fixture
        if (antes?.r.estado == 'inscripciones' && t.r.estado == 'en_curso') _pestana = t.r.formato == 'liga' ? 'fixture' : t.r.formato == 'grupos' ? 'grupos' : 'llave';
        if (antes == null && t.r.estado != 'inscripciones' && t.partidos.isNotEmpty) _pestana = t.r.formato == 'liga' ? 'tabla' : 'llave';
      });
      // El complejo acaba de confirmar nuestro pago
      if (antesPago == 'revision' && t.miEquipo?.pagoEstado == 'pagado') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) mostrarPagoConfirmado(context, equipo: t.miEquipo!.nombre, color: Cy.hex(t.miEquipo!.color), torneo: t.r.nombre, monto: t.r.precio);
        });
      }
      // Llegó con el enlace de un amigo: se ofrece unirse a su equipo
      if (!_ofrecido && widget.codigo != null && t.miEquipo == null && (t.r.estado == 'inscripciones' || t.r.estado == 'en_curso')) {
        _ofrecido = true;
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _unirme(codigo: widget.codigo); });
      }
      if (t.r.estado == 'finalizado' && t.r.campeon != null && _festejados.add(t.r.id)) {
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) celebrar(context, colores: const [Color(0xFFF5C451), Cy.lima, Colors.white]); });
      }
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  Future<bool> _accion(Future<dynamic> Function() f, {String? ok, bool fiesta = false}) async {
    setState(() => _ocupado = true);
    try {
      final r = await f();
      if (r is Map<String, dynamic> && r.containsKey('resumen')) setState(() => _t = TorneoDetalle.json(r));
      if (!mounted) return true;
      if (fiesta) celebrar(context);
      if (ok != null) avisar(context, ok);
      return true;
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
      return false;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    if (t == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: _error == null ? const CircularProgressIndicator() : Padding(padding: const EdgeInsets.all(20), child: Aviso(_error!))));
    }
    final r = t.r;
    final pestanas = <(String, String)>[
      ('equipos', 'Equipos'),
      if (r.formato == 'liga') ...[('fixture', 'Partidos'), ('tabla', 'Posiciones')],
      if (r.formato == 'grupos') ...[('grupos', 'Grupos'), ('llave', 'Eliminación')],
      if (r.formato == 'eliminacion') ('llave', 'Cruces'),
    ];
    return Scaffold(
      backgroundColor: Cy.fondo,
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: CustomScrollView(slivers: [
          _Cabecera(t: t, onCancelar: t.puedoGestionar && (r.estado == 'inscripciones' || r.estado == 'en_curso' || r.estado == 'solicitado') ? _confirmarCancelar : null),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(_lado(context), 16, _lado(context), 120),
            sliver: SliverList.list(children: [
              if (r.estado == 'finalizado' && r.campeon != null) ...[_BannerCampeon(nombre: r.campeon!, equipo: t.equipos.where((e) => e.nombre == r.campeon).firstOrNull), const SizedBox(height: 14)],
              if (r.estado == 'rechazado') ...[Aviso('El complejo no aceptó este torneo${t.motivoRechazo == null ? '.' : ': ${t.motivoRechazo}'}'), const SizedBox(height: 14)],
              if (r.estado == 'cancelado') ...[const Aviso('Este torneo se canceló.', tipo: 'gris'), const SizedBox(height: 14)],
              for (final i in t.invitaciones) ...[_BannerInvitacion(i: i, ocupado: _ocupado, onResponder: (ok) => _responderInvitacion(i, ok)), const SizedBox(height: 14)],
              if (t.puedoGestionar) ...[_PanelOrganizador(t: t, ocupado: _ocupado, onAceptar: () => _responder(true), onRechazar: () => _responder(false), onIniciar: _iniciar, onPagos: _accionPago, onCanchas: _cambiarCanchas), const SizedBox(height: 14)],
              _Datos(t: t),
              const SizedBox(height: 12),
              _ComoFunciona(formato: r.formato, abierto: r.estado == 'inscripciones' && t.miEquipo == null),
              if (t.descripcion != null) ...[
                const SizedBox(height: 14),
                Text(t.descripcion!, style: const TextStyle(height: 1.45, color: Color(0xFF3B4A40))),
              ],
              const SizedBox(height: 20),
              Segmentado<String>(opciones: pestanas, valor: _pestana, onCambio: (v) => setState(() => _pestana = v)),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240), switchInCurve: Cy.salida,
                transitionBuilder: (h, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .03), end: Offset.zero).animate(a), child: h)),
                child: KeyedSubtree(key: ValueKey(_pestana), child: _contenido(t)),
              ),
            ]),
          ),
        ]),
      ),
      bottomNavigationBar: _BarraAccion(t: t, ocupado: _ocupado, onInscribir: _inscribir, onCodigo: () => _unirme(), onCompartir: _invitar, onSalir: _salir, onPagar: _pagar),
    );
  }

  /// En pantallas anchas (web, tablet) el contenido se centra a lo ancho de un teléfono grande.
  double _lado(BuildContext c) => ((MediaQuery.of(c).size.width - 680) / 2).clamp(16, 2000).toDouble();

  Widget _contenido(TorneoDetalle t) {
    final miId = t.miEquipo?.id;
    final gestiona = t.puedoGestionar && t.r.estado == 'en_curso';
    void abrir(PartidoT p) { if (gestiona) _gestionarPartido(p); }
    switch (_pestana) {
      case 'llave':
        if (t.llave.isEmpty) {
          return _Espera(texto: t.r.estado == 'inscripciones' ? 'Los cruces se sortean cuando el organizador inicie el torneo.' : 'La fase de eliminación se arma cuando terminen los grupos: pasan los 2 primeros de cada uno.');
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (gestiona) const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('Toca un partido para cargar el resultado o asignarle cancha.', style: TextStyle(color: Cy.suave, fontSize: 12.5))),
          Llave(partidos: t.llave, campeon: t.r.campeon, miEquipoId: miId, onPartido: gestiona ? abrir : null),
        ]);
      case 'fixture':
        if (t.partidos.isEmpty) return const _Espera(texto: 'Los partidos se sortean cuando el organizador inicie el torneo.');
        final fechas = <int, List<PartidoT>>{};
        for (final p in t.partidos) { fechas.putIfAbsent(p.ronda, () => []).add(p); }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final f in fechas.entries) ...[
            Padding(padding: const EdgeInsets.only(bottom: 8, top: 4), child: Text('FECHA ${f.key}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: Cy.suave))),
            for (final p in f.value) Padding(padding: const EdgeInsets.only(bottom: 8), child: FilaPartido(p: p, mio: miId, onTap: gestiona ? () => abrir(p) : null)),
            const SizedBox(height: 8),
          ],
        ]);
      case 'tabla':
        if (t.tabla.isEmpty) return const _Espera(texto: 'La tabla aparece cuando empiece el torneo.');
        return TablaPosiciones(filas: t.tabla, clasifican: 1, miEquipoId: miId);
      case 'grupos':
        if (t.tabla.isEmpty) return const _Espera(texto: 'Los grupos se sortean cuando el organizador inicie el torneo.');
        final grupos = t.tabla.map((f) => f.grupo).toSet().toList()..sort((a, b) => (a ?? '').compareTo(b ?? ''));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final g in grupos) ...[
            Text('Grupo $g', style: titulo(18)),
            const SizedBox(height: 8),
            TablaPosiciones(filas: t.tabla.where((f) => f.grupo == g).toList(), clasifican: 2, miEquipoId: miId),
            const SizedBox(height: 10),
            for (final p in t.partidos.where((p) => p.fase == 'grupo' && p.grupo == g))
              Padding(padding: const EdgeInsets.only(bottom: 8), child: FilaPartido(p: p, mio: miId, onTap: gestiona ? () => abrir(p) : null)),
            const SizedBox(height: 14),
          ],
        ]);
      default:
        return _Equipos(t: t);
    }
  }

  // ---------------------------------------------------------------- acciones del jugador

  Future<void> _inscribir() async {
    final datos = await showModalBottomSheet<(String, String)>(context: context, isScrollControlled: true, builder: (_) => const _HojaEquipo());
    if (datos == null) return;
    final ok = await _accion(() => Api.i.post('/api/torneos/${widget.id}/equipos', {'nombre': datos.$1, 'color': datos.$2}));
    final e = _t?.miEquipo;
    if (!ok || e == null || !mounted) return;
    final cobra = e.pagoEstado == 'pendiente';
    final op = await mostrarEquipoListo(context, nombre: e.nombre, color: Cy.hex(e.color), codigo: e.codigo, torneo: _t!.r.nombre, pagar: cobra ? _t!.r.precio : null);
    if (op == 'invitar' && mounted) _invitar();
    if (op == 'pagar' && mounted) _pagar();
  }

  /// Pagar la inscripción: QR del complejo, referencia y subir el comprobante.
  Future<void> _pagar() async {
    final t = _t;
    final e = t?.miEquipo;
    if (t == null || e == null) return;
    final url = await showModalBottomSheet<String>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _HojaPago(t: t, e: e));
    if (url == null) return;
    final ok = await _accion(() => Api.i.post('/api/torneos/${t.r.id}/equipos/${e.id}/comprobante', {'comprobanteUrl': url}),
        ok: 'Comprobante enviado. El complejo lo revisa y te avisamos.');
    if (ok && mounted && t.miEquipo?.miembros.length == 1) {
      // Mientras revisan, que vaya invitando a su gente
      final invitar = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
        title: const Text('Mientras revisan…'),
        content: const Text('¿Invitas a tus amigos al equipo?'),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Después')), FilledButton(style: _chico, onPressed: () => Navigator.pop(d, true), child: const Text('Invitar'))],
      ));
      if (invitar == true && mounted) _invitar();
    }
  }

  /// Acciones de la caja (complejo y organizador).
  Future<void> _accionPago(String accion, [EquipoT? e]) async {
    final id = widget.id;
    switch (accion) {
      case 'ver':
        await showDialog<void>(context: context, builder: (d) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.all(14), child: Text('Comprobante de ${e!.nombre}', style: titulo(17))),
            Flexible(child: InteractiveViewer(child: Image.network(urlArchivo(e.comprobanteUrl!), fit: BoxFit.contain))),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: OutlinedButton(style: _chico, onPressed: () { Navigator.pop(d); _accionPago('rechazar', e); }, child: const Text('No coincide'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(style: _chico, onPressed: () { Navigator.pop(d); _accionPago('aprobar', e); }, child: Text('Recibí ${bs(_t!.r.precio)}'))),
              ]),
            ),
          ]),
        ));
      case 'aprobar':
        await _accion(() => Api.i.post('/api/torneos/$id/equipos/${e!.id}/pago', {'aprobar': true}), ok: 'Pago confirmado: ${e!.nombre} está dentro.', fiesta: true);
      case 'rechazar':
        final c = TextEditingController();
        final motivo = await showDialog<String>(context: context, builder: (d) => AlertDialog(
          title: Text('¿Qué pasa con el pago de ${e!.nombre}?'),
          content: TextField(controller: c, maxLength: 200, decoration: const InputDecoration(hintText: 'Ej: el monto no coincide, no llegó a la cuenta…')),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Volver')), FilledButton(style: _chico, onPressed: () => Navigator.pop(d, c.text), child: const Text('Avisar al equipo'))],
        ));
        if (motivo != null) await _accion(() => Api.i.post('/api/torneos/$id/equipos/${e!.id}/pago', {'aprobar': false, 'motivo': motivo}), ok: 'Le avisamos al equipo para que lo revise.');
      case 'reembolsado':
        if (await _confirmar('¿Ya le devolviste a ${e!.nombre}?', 'Marca esto solo si ya le transferiste ${bs(_t!.r.precio)} al capitán.', 'Sí, ya devolví')) {
          await _accion(() => Api.i.post('/api/torneos/$id/equipos/${e.id}/reembolsado'), ok: 'Devolución registrada.');
        }
      case 'pagar-organizador':
        final monto = _t!.caja!.paraOrganizador;
        if (await _confirmar('¿Le pagaste al organizador?', 'Marca esto cuando le hayas transferido ${bs(monto)} a ${_t!.r.organizador}. Él tendrá que confirmar que lo recibió.', 'Sí, ya pagué')) {
          await _accion(() => Api.i.post('/api/torneos/$id/pagar-organizador'), ok: 'Pago al organizador registrado.');
        }
      case 'recibi':
        await _accion(() => Api.i.post('/api/torneos/$id/recibi-pago'), ok: '¡Gracias! Quedó registrado que recibiste tu parte.', fiesta: true);
    }
  }

  /// Unirse a un equipo de ESTE torneo con el código (o el que vino en el enlace).
  Future<void> _unirme({String? codigo}) async {
    final t = _t!;
    final c = await showModalBottomSheet<String>(context: context, isScrollControlled: true, builder: (_) => _HojaUnirme(t: t, codigo: codigo));
    if (c == null) return;
    final ok = await _accion(() => Api.i.post('/api/torneos/unirse', {'codigo': c}));
    final e = _t?.miEquipo;
    if (ok && e != null && mounted) await mostrarEquipoListo(context, nombre: e.nombre, color: Cy.hex(e.color), unido: true, torneo: _t!.r.nombre);
  }

  Future<void> _responderInvitacion(InvitacionT i, bool aceptar) async {
    final ok = await _accion(() => Api.i.post('/api/torneos/invitaciones/${i.id}/responder', {'aceptar': aceptar}), ok: aceptar ? null : 'Invitación rechazada.');
    if (ok && aceptar && mounted) await mostrarEquipoListo(context, nombre: i.equipo, color: Cy.hex(i.color), unido: true, torneo: i.torneo);
  }

  /// Invitar: buscar jugadores en la app y mandarles la invitación, o compartir el enlace.
  Future<void> _invitar() async {
    final t = _t;
    if (t?.miEquipo == null) return;
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _HojaInvitar(t: t!, alInvitar: _cargar));
  }

  Future<void> _salir() async {
    final e = _t?.miEquipo;
    if (e == null) return;
    final capitan = e.capitanId == Sesion.i.usuario?.id;
    final ok = await _confirmar(
      capitan && e.miembros.length == 1 ? '¿Retirar a ${e.nombre}?' : '¿Salir de ${e.nombre}?',
      capitan && e.miembros.length > 1 ? 'La capitanía pasa al compañero que se unió primero.' : capitan ? 'El equipo queda fuera del torneo y se libera el cupo.' : 'Puedes volver a unirte con el código.',
      'Salir',
    );
    if (ok) await _accion(() => Api.i.post('/api/torneos/${widget.id}/salir'), ok: 'Saliste del equipo.');
  }

  // ---------------------------------------------------------------- acciones del organizador

  Future<void> _responder(bool aceptar) async {
    String? motivo;
    Set<int>? canchas;
    if (aceptar && _t!.horario.definido) {
      canchas = await elegirCanchasTorneo(context, _t!, accion: 'Aceptar y apartar canchas');
      if (canchas == null) return;
    }
    if (!aceptar) {
      final c = TextEditingController();
      final r = await showDialog<String>(context: context, builder: (d) => AlertDialog(
        title: const Text('Rechazar el torneo'),
        content: TextField(controller: c, maxLength: 200, decoration: const InputDecoration(hintText: 'Motivo (opcional): ej. esas fechas tenemos otro evento')),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Volver')), FilledButton(style: _chico, onPressed: () => Navigator.pop(d, c.text), child: const Text('Rechazar'))],
      ));
      if (r == null) return;
      motivo = r;
    }
    await _accion(() => Api.i.post('/api/torneos/${widget.id}/responder', {'aceptar': aceptar, 'motivo': motivo, if (canchas != null) 'canchaIds': canchas.toList()}),
        ok: aceptar ? 'Torneo aceptado: ya se pueden inscribir equipos.' : 'Le avisamos al organizador.', fiesta: aceptar);
  }

  Future<void> _iniciar() async {
    final t = _t!;
    final ok = await _confirmar('¿Iniciar el torneo?',
        'Se cierran las inscripciones y se sortean ${t.r.formato == 'liga' ? 'las fechas' : t.r.formato == 'grupos' ? 'los grupos' : 'los cruces'} entre los ${t.inscritos.length} equipos. Los que estén en espera quedan fuera.',
        'Sortear e iniciar');
    if (!ok) return;
    if (!await _accion(() => Api.i.post('/api/torneos/${widget.id}/iniciar')) || !mounted || _t?.r.estado != 'en_curso') return;
    final d = _t!;
    // Primera fecha: los partidos de la ronda 1 (de la llave, la liga o los grupos)
    final equipos = d.inscritos;
    final idx = {for (final (i, e) in equipos.indexed) e.id: i};
    final primera = d.partidos.where((p) => p.ronda == 1 && p.fase != 'eliminatoria' || p.ronda == 1 && d.r.formato == 'eliminacion').toList();
    await mostrarSorteo(context,
        titulo: d.r.nombre,
        equipos: [for (final e in equipos) (e.nombre, Cy.hex(e.color))],
        cruces: [for (final p in primera.take(8)) (idx[p.localId], idx[p.visitaId])]);
    if (mounted) setState(() => _pestana = d.r.formato == 'liga' ? 'fixture' : d.r.formato == 'grupos' ? 'grupos' : 'llave');
  }

  Future<void> _cambiarCanchas() async {
    final c = await elegirCanchasTorneo(context, _t!, accion: 'Apartar estas canchas');
    if (c == null) return;
    await _accion(() => Api.i.put('/api/torneos/${widget.id}/horario', {'canchaIds': c.toList()}), ok: 'Listo: esas canchas quedaron apartadas para el torneo.');
  }

  Future<void> _confirmarCancelar() async {
    final ok = await _confirmar('¿Cancelar el torneo?', 'Se avisa a todos los equipos y se liberan las canchas apartadas. No se puede deshacer.', 'Cancelar torneo');
    if (ok) await _accion(() => Api.i.post('/api/torneos/${widget.id}/cancelar'), ok: 'Torneo cancelado.');
  }

  Future<void> _gestionarPartido(PartidoT p) async {
    final t = _t!;
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context, isScrollControlled: true,
      builder: (_) => _HojaPartido(t: t, p: p),
    );
    if (r == null) return;
    final ruta = '/api/torneos/${widget.id}/partidos/${p.id}/${r['tipo']}';
    final antes = t.r.estado;
    await _accion(() => Api.i.put(ruta, r['datos']), ok: r['tipo'] == 'programar' ? 'Partido programado: la cancha quedó apartada.' : 'Resultado guardado.');
    if (antes == 'en_curso' && _t?.r.estado == 'finalizado' && mounted) {
      celebrar(context, colores: const [Color(0xFFF5C451), Cy.lima, Colors.white]);
      _festejados.add(widget.id);
    }
  }

  Future<bool> _confirmar(String titulo, String texto, String accion) async =>
      await showDialog<bool>(context: context, builder: (d) => AlertDialog(
        title: Text(titulo), content: Text(texto),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Volver')), FilledButton(style: _chico, onPressed: () => Navigator.pop(d, true), child: Text(accion))],
      )) ?? false;
}

// ==================================================================== piezas

class _Cabecera extends StatelessWidget {
  const _Cabecera({required this.t, this.onCancelar});
  final TorneoDetalle t;
  final VoidCallback? onCancelar;
  @override
  Widget build(BuildContext context) {
    final r = t.r;
    return SliverAppBar(
      expandedHeight: 270, pinned: true, stretch: true,
      backgroundColor: Cy.noche, foregroundColor: Colors.white,
      title: Text(r.nombre, style: titulo(18, color: Colors.white)),
      actions: [
        if (onCancelar != null)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (_) => onCancelar!(),
            itemBuilder: (_) => const [PopupMenuItem(value: 'cancelar', child: Text('Cancelar torneo'))],
          ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground, StretchMode.fadeTitle],
        collapseMode: CollapseMode.parallax,
        titlePadding: EdgeInsets.zero,
        background: Stack(fit: StackFit.expand, children: [
          Hero(tag: 'torneo-${r.id}', child: FotoComplejo(url: null, deporte: r.deporte)),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0x99000000), Color(0x33000000), Color(0xF207130C)], stops: [0, .35, 1]))),
          Positioned(
            left: 18, right: 18, bottom: 18,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                EstadoTorneo(t: r),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    PelotaDeporte(r.deporte, tam: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(r.deporte, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
                if (!r.publico) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.lock_rounded, color: Colors.white70, size: 16),
                ],
              ]),
              const SizedBox(height: 10),
              Text(r.nombre, style: titulo(30, color: Colors.white).copyWith(height: 1.05)),
              const SizedBox(height: 6),
              Text('${r.complejo} · organiza ${r.organizador}', style: const TextStyle(color: Color(0xFFCADBD0), fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Datos extends StatelessWidget {
  const _Datos({required this.t});
  final TorneoDetalle t;
  @override
  Widget build(BuildContext context) {
    final r = t.r;
    final items = <(IconData, String, String)>[
      (Icons.account_tree_rounded, 'Formato', nombresFormato[r.formato] ?? r.formato),
      (Icons.event_rounded, 'Fechas', rangoFechas(r.fechaInicio, r.fechaFin)),
      (Icons.groups_rounded, 'Por equipo', '${t.jugadoresMin} a ${t.jugadoresMax} jugadores'),
      (Icons.payments_outlined, 'Inscripción', r.precio == 0 ? 'Gratis' : '${bs(r.precio)} por equipo'),
      if (t.horario.definido) (Icons.schedule_rounded, 'Horario', t.horario.texto),
      if (t.horario.definido) (Icons.stadium_rounded, 'Canchas', t.horario.canchas.isEmpty ? '${t.horario.canchasNecesarias} (las elige el complejo)' : t.horario.canchas.map((c) => c.nombre).join(', ')),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (r.premio != null)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFF4D6), Color(0xFFFFE9B0)]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(children: [
            const Icon(Icons.emoji_events_rounded, color: Color(0xFFB7791F), size: 30),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('PREMIO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .9, color: Color(0xFF92600E))),
              Text(r.premio!, style: titulo(17, color: const Color(0xFF5C3B06))),
            ])),
          ]),
        ),
      GridView(
        shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 68),
        children: [
          for (final (i, d) in items.indexed)
            Aparecer(
              retraso: Duration(milliseconds: 40 * i),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Cy.borde)),
                child: Row(children: [
                  Icon(d.$1, color: Cy.tinta, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.$2.toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: .7, fontWeight: FontWeight.w800, color: Cy.suave)),
                    Text(d.$3, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ])),
                ]),
              ),
            ),
        ],
      ),
      if (r.estado == 'inscripciones') ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Cy.borde)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Cupo(inscritos: r.inscritos, cupo: r.cupo, espera: r.enEspera),
            const SizedBox(height: 12),
            _CuentaRegresiva(hasta: r.cierre),
          ]),
        ),
      ],
      if (r.precio > 0) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Cy.borde)),
          child: BarraDesglose(d: t.desglose),
        ),
      ],
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => comoLlegar(t.lat, t.lng), icon: const Icon(Icons.directions_rounded, size: 18), label: Text(r.complejo, maxLines: 1, overflow: TextOverflow.ellipsis))),
      ]),
    ]);
  }
}

/// "Cierran las inscripciones en 2 d 04 h 11 min", con los números que cambian solos.
class _CuentaRegresiva extends StatefulWidget {
  const _CuentaRegresiva({required this.hasta});
  final DateTime hasta;
  @override
  State<_CuentaRegresiva> createState() => _CuentaRegresivaState();
}

class _CuentaRegresivaState extends State<_CuentaRegresiva> {
  late final Timer _timer = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  @override
  void dispose() { _timer.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final falta = widget.hasta.difference(DateTime.now());
    if (falta.isNegative) return const Text('Las inscripciones ya cerraron.', style: TextStyle(color: Cy.rojo, fontWeight: FontWeight.w700));
    Widget caja(int v, String u) => Container(
          width: 54, padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (h, a) => SlideTransition(position: Tween(begin: const Offset(0, -.4), end: Offset.zero).animate(a), child: FadeTransition(opacity: a, child: h)),
              child: Text(v.toString().padLeft(2, '0'), key: ValueKey(v), style: titulo(18, color: Colors.white)),
            ),
            Text(u, style: const TextStyle(color: Cy.lima, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
          ]),
        );
    return Row(children: [
      const Expanded(child: Text('Cierran las inscripciones en', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
      caja(falta.inDays, 'DÍAS'), const SizedBox(width: 5),
      caja(falta.inHours % 24, 'HRS'), const SizedBox(width: 5),
      caja(falta.inMinutes % 60, 'MIN'), const SizedBox(width: 5),
      caja(falta.inSeconds % 60, 'SEG'),
    ]);
  }
}

class _Equipos extends StatelessWidget {
  const _Equipos({required this.t});
  final TorneoDetalle t;
  @override
  Widget build(BuildContext context) {
    if (t.equipos.isEmpty) return const _Espera(texto: 'Todavía no hay equipos. ¡Inscribe el primero!');
    final inscritos = t.inscritos, espera = t.enEspera;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, e) in inscritos.indexed) Padding(padding: const EdgeInsets.only(bottom: 10), child: Aparecer(retraso: Duration(milliseconds: 35 * i.clamp(0, 10)), child: _TarjetaEquipo(e: e, t: t))),
      if (espera.isNotEmpty) ...[
        const SizedBox(height: 6),
        const Text('LISTA DE ESPERA', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: Cy.suave)),
        const SizedBox(height: 4),
        const Text('Entran solos, en orden, si algún equipo se retira.', style: TextStyle(color: Cy.suave, fontSize: 12.5)),
        const SizedBox(height: 8),
        for (final e in espera) Padding(padding: const EdgeInsets.only(bottom: 10), child: Opacity(opacity: .7, child: _TarjetaEquipo(e: e, t: t))),
      ],
    ]);
  }
}

class _TarjetaEquipo extends StatelessWidget {
  const _TarjetaEquipo({required this.e, required this.t});
  final EquipoT e;
  final TorneoDetalle t;
  @override
  Widget build(BuildContext context) {
    final mio = t.miEquipo?.id == e.id;
    final completo = e.miembros.length >= t.jugadoresMin;
    final campeon = t.r.campeon == e.nombre;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: mio ? Cy.tinta : Cy.borde, width: mio ? 1.6 : 1),
      ),
      child: Row(children: [
        Escudo(nombre: e.nombre, color: Cy.hex(e.color), tam: 44, campeon: campeon),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(e.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(16))),
            if (mio) ...[
              const SizedBox(width: 6),
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(6)),
                  child: const Text('TU EQUIPO', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800))),
            ],
            if (e.grupo != null) ...[const SizedBox(width: 6), Text('Grupo ${e.grupo}', style: const TextStyle(fontSize: 11, color: Cy.suave, fontWeight: FontWeight.w700))],
          ]),
          const SizedBox(height: 2),
          Row(children: [
            Flexible(child: Text('Capitán: ${e.capitan}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cy.suave, fontSize: 12))),
            if (t.r.precio > 0 && e.estado == 'inscrito') ...[const SizedBox(width: 6), _ChipPago(estado: e.pagoEstado)],
          ]),
          const SizedBox(height: 6),
          Row(children: [
            _Avatares(miembros: e.miembros),
            const SizedBox(width: 8),
            Text('${e.miembros.length}/${t.jugadoresMax}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: completo ? Cy.verde : const Color(0xFFB45309))),
            if (!completo) Text(' · faltan ${t.jugadoresMin - e.miembros.length}', style: const TextStyle(fontSize: 12, color: Color(0xFFB45309))),
          ]),
        ])),
      ]),
    );
  }
}

/// Fotos de los jugadores encimadas.
class _Avatares extends StatelessWidget {
  const _Avatares({required this.miembros});
  final List<MiembroT> miembros;
  @override
  Widget build(BuildContext context) {
    final ver = miembros.take(5).toList();
    return SizedBox(
      width: 22.0 * ver.length + 8 + (miembros.length > 5 ? 26 : 0), height: 28,
      child: Stack(children: [
        for (final (i, m) in ver.indexed)
          Positioned(left: i * 22.0, child: Container(
            padding: const EdgeInsets.all(1.5), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Avatar(nombre: m.nombre, url: m.fotoUrl, tam: 25),
          )),
        if (miembros.length > 5)
          Positioned(left: ver.length * 22.0, child: Container(
            width: 28, height: 28, alignment: Alignment.center,
            decoration: BoxDecoration(color: Cy.fondo, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
            child: Text('+${miembros.length - 5}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
          )),
      ]),
    );
  }
}

class _Espera extends StatelessWidget {
  const _Espera({required this.texto});
  final String texto;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Cy.borde)),
        child: Column(children: [
          const Icon(Icons.hourglass_top_rounded, color: Cy.suave, size: 30),
          const SizedBox(height: 8),
          Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: Cy.suave, height: 1.35)),
        ]),
      );
}

class _BannerCampeon extends StatelessWidget {
  const _BannerCampeon({required this.nombre, this.equipo});
  final String nombre;
  final EquipoT? equipo;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 700), curve: Curves.easeOutBack,
        builder: (_, v, hijo) => Transform.scale(scale: .85 + .15 * v, child: Opacity(opacity: v.clamp(0, 1), child: hijo)),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Cy.tinta, Color(0xFF1C3B26)]),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              if (equipo != null) Escudo(nombre: nombre, color: Cy.hex(equipo!.color), tam: 58, campeon: true),
              const Positioned(right: -10, top: -12, child: Icon(Icons.emoji_events_rounded, color: Color(0xFFF5C451), size: 30)),
            ]),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('CAMPEÓN', style: TextStyle(color: Cy.lima, fontWeight: FontWeight.w800, letterSpacing: 1.4, fontSize: 12)),
              Text(nombre, style: titulo(24, color: Colors.white)),
              if (equipo != null) Text(equipo!.miembros.map((m) => m.nombre.split(' ').first).join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF9DB0A3), fontSize: 12)),
            ])),
          ]),
        ),
      );
}

/// Panel para quien organiza: responder la solicitud, iniciar, y recordatorios de qué hacer.
class _PanelOrganizador extends StatelessWidget {
  const _PanelOrganizador({required this.t, required this.ocupado, required this.onAceptar, required this.onRechazar, required this.onIniciar, required this.onPagos, required this.onCanchas});
  final TorneoDetalle t;
  final bool ocupado;
  final VoidCallback onAceptar, onRechazar, onIniciar, onCanchas;
  final void Function(String accion, [EquipoT? e]) onPagos;
  @override
  Widget build(BuildContext context) {
    final r = t.r;
    // Si cobra, solo cuentan los que ya pagaron
    final listos = r.precio > 0 ? t.inscritos.where((e) => e.pagoEstado == 'pagado').length : t.inscritos.length;
    final faltan = t.minEquipos - listos;
    final cortos = t.inscritos.where((e) => e.miembros.length < t.jugadoresMin).length;
    Widget caja(List<Widget> hijos) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Cy.tinta, width: 1.4)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.admin_panel_settings_rounded, size: 18),
              const SizedBox(width: 6),
              Text(t.puedoProgramar ? 'PANEL DEL COMPLEJO' : 'PANEL DEL ORGANIZADOR', style: const TextStyle(fontSize: 11, letterSpacing: .9, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            ...hijos,
            if (t.puedoProgramar && t.horario.definido && (r.estado == 'inscripciones' || r.estado == 'en_curso')) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: t.horario.canchas.isEmpty ? const Color(0xFFFFF1D6) : Cy.verdeClaro, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Icon(t.horario.canchas.isEmpty ? Icons.warning_amber_rounded : Icons.lock_clock_rounded, size: 20, color: t.horario.canchas.isEmpty ? const Color(0xFFB45309) : Cy.verdeOsc),
                  const SizedBox(width: 8),
                  Expanded(child: Text(
                    t.horario.canchas.isEmpty ? 'Todavía no apartaste canchas para el horario del torneo.' : 'Apartadas: ${t.horario.canchas.map((c) => c.nombre).join(', ')}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  )),
                  TextButton(style: _chico, onPressed: onCanchas, child: Text(t.horario.canchas.isEmpty ? 'Apartar' : 'Cambiar')),
                ]),
              ),
            ],
            if (r.precio > 0 && t.caja != null && r.estado != 'solicitado' && r.estado != 'rechazado') ...[
              const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1)),
              _Pagos(t: t, onPagos: onPagos),
            ],
          ]),
        );
    final pagosVisibles = r.precio > 0 && t.caja != null && (r.estado == 'finalizado' || r.estado == 'cancelado');
    switch (r.estado) {
      case 'solicitado':
        if (!t.puedoProgramar) return caja([const Text('Enviamos tu propuesta al complejo. Te avisamos apenas responda.', style: TextStyle(color: Cy.suave))]);
        return caja([
          Text('${r.organizador} propone este torneo en tu complejo.', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(t.horario.definido
              ? 'Pide ${t.horario.texto} en ${t.horario.canchasNecesarias} ${t.horario.canchasNecesarias == 1 ? 'cancha' : 'canchas'} (${t.horario.turnos} ${t.horario.turnos == 1 ? 'día' : 'días'}). Al aceptar eliges las canchas y quedan apartadas.'
              : 'Si lo aceptas se abren las inscripciones. Después podrás asignar canchas a cada partido.',
              style: const TextStyle(color: Cy.suave, fontSize: 13)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: ocupado ? null : onRechazar, child: const Text('Rechazar'))),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: BotonPrincipal(texto: 'Aceptar', cargando: ocupado, onTap: onAceptar, icono: Icons.check_rounded)),
          ]),
        ]);
      case 'inscripciones':
        return caja([
          Text(faltan > 0 ? 'Faltan $faltan equipos ${r.precio > 0 ? 'con la inscripción pagada ' : ''}para el mínimo (${t.minEquipos}).'
              : '¡Ya hay $listos equipos${r.precio > 0 ? ' pagados' : ''}! Puedes iniciar cuando quieras.', style: const TextStyle(fontWeight: FontWeight.w700)),
          if (r.precio > 0 && listos < t.inscritos.length)
            const Padding(padding: EdgeInsets.only(top: 4), child: Text('Al iniciar, los equipos que no hayan pagado quedan fuera.', style: TextStyle(color: Cy.suave, fontSize: 13))),
          if (cortos > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('$cortos ${cortos == 1 ? 'equipo no llega' : 'equipos no llegan'} a ${t.jugadoresMin} jugadores todavía.', style: const TextStyle(color: Color(0xFFB45309), fontSize: 13))),
          const SizedBox(height: 12),
          BotonPrincipal(texto: 'Sortear e iniciar', detalle: 'Cierra las inscripciones y arma el fixture', cargando: ocupado, onTap: faltan > 0 ? null : onIniciar, icono: Icons.shuffle_rounded),
        ]);
      case 'en_curso':
        final pendientes = t.partidos.where((p) => !p.jugado && p.listo).length;
        final sinHora = t.partidos.where((p) => !p.jugado && p.listo && p.inicio == null).length;
        return caja([
          Text('$pendientes ${pendientes == 1 ? 'partido por jugar' : 'partidos por jugar'}${sinHora > 0 ? ' · $sinHora sin horario' : ''}.', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(t.puedoProgramar ? 'Toca un partido para asignarle cancha y hora (la cancha queda apartada) o cargar el resultado.' : 'Toca un partido para cargar el resultado. Las canchas las asigna el complejo.',
              style: const TextStyle(color: Cy.suave, fontSize: 13)),
        ]);
      default:
        return pagosVisibles ? caja([]) : const SizedBox.shrink();
    }
  }
}

final _chico = ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(0, 40)), padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 14)));

/// La caja del torneo: cuánto se juntó, comprobantes por revisar, devoluciones y la parte del organizador.
class _Pagos extends StatelessWidget {
  const _Pagos({required this.t, required this.onPagos});
  final TorneoDetalle t;
  final void Function(String accion, [EquipoT? e]) onPagos;
  @override
  Widget build(BuildContext context) {
    final c = t.caja!;
    final complejo = t.puedoProgramar;
    final revisar = t.equipos.where((e) => e.pagoEstado == 'revision').toList();
    final devolver = t.equipos.where((e) => e.pagoEstado == 'reembolso').toList();
    Widget dato(String k, String v, {Color? color}) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: const TextStyle(fontSize: 10.5, letterSpacing: .7, fontWeight: FontWeight.w800, color: Cy.suave)),
          const SizedBox(height: 2),
          Text(v, style: titulo(18, color: color ?? Cy.tinta)),
        ]));
    final ganaOrganizador = t.desglose.organizador > 0 && !t.organizadorEsComplejo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('CAJA DEL TORNEO', style: TextStyle(fontSize: 11, letterSpacing: .9, fontWeight: FontWeight.w800, color: Cy.suave)),
      const SizedBox(height: 10),
      Row(children: [
        dato('RECAUDADO', bs(c.recaudado), color: Cy.verde),
        dato('PAGARON', '${c.pagados}'),
        dato('POR REVISAR', '${c.enRevision}', color: c.enRevision > 0 ? const Color(0xFFB45309) : null),
        dato('SIN PAGAR', '${c.pendientes}'),
      ]),
      if (complejo && revisar.isNotEmpty) ...[
        const SizedBox(height: 14),
        for (final e in revisar)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFFFF7E6), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFF5D08A))),
            child: Row(children: [
              Escudo(nombre: e.nombre, color: Cy.hex(e.color), tam: 32),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.nombre, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('Mandó comprobante de ${bs(t.r.precio)} · ref. ${e.codigo ?? ''}', style: const TextStyle(fontSize: 12, color: Cy.suave)),
              ])),
              FilledButton(style: _chico, onPressed: () => onPagos('ver', e), child: const Text('Revisar')),
            ]),
          ),
      ],
      if (complejo && devolver.isNotEmpty) ...[
        const SizedBox(height: 10),
        const Text('Devoluciones pendientes', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final e in devolver)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Escudo(nombre: e.nombre, color: Cy.hex(e.color), tam: 28),
              const SizedBox(width: 10),
              Expanded(child: Text('${e.nombre} · devolver ${bs(t.r.precio)} a ${e.capitan}', style: const TextStyle(fontSize: 13))),
              TextButton(style: _chico, onPressed: () => onPagos('reembolsado', e), child: const Text('Ya devolví')),
            ]),
          ),
      ],
      if (ganaOrganizador) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFF3EEFF), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            const Icon(Icons.handshake_rounded, color: Color(0xFF7C3AED)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(complejo ? 'Para ${t.r.organizador}: ${bs(c.paraOrganizador)}' : 'Tu ganancia: ${bs(c.paraOrganizador)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                c.organizadorRecibidoEn != null ? 'Pagado y confirmado ✓'
                    : c.organizadorPagadoEn != null ? (complejo ? 'Marcado como pagado. Falta que lo confirme.' : 'El complejo dice que ya te pagó. ¿Lo recibiste?')
                    : '${bs(t.desglose.organizador)} por cada equipo que pagó. Se paga cuando termina el torneo.',
                style: const TextStyle(fontSize: 12, color: Cy.suave),
              ),
            ])),
            if (complejo && t.r.estado == 'finalizado' && c.organizadorPagadoEn == null && c.paraOrganizador > 0)
              FilledButton(style: _chico, onPressed: () => onPagos('pagar-organizador'), child: const Text('Ya le pagué')),
            if (!complejo && c.organizadorPagadoEn != null && c.organizadorRecibidoEn == null)
              FilledButton(style: _chico, onPressed: () => onPagos('recibi'), child: const Text('Lo recibí')),
          ]),
        ),
      ],
    ]);
  }
}

/// Barra inferior según quién mira: inscribirse, unirse, compartir el código o salir.
class _BarraAccion extends StatelessWidget {
  const _BarraAccion({required this.t, required this.ocupado, required this.onInscribir, required this.onCodigo, required this.onCompartir, required this.onSalir, required this.onPagar});
  final TorneoDetalle t;
  final bool ocupado;
  final VoidCallback onInscribir, onCodigo, onCompartir, onSalir, onPagar;
  @override
  Widget build(BuildContext context) {
    final e = t.miEquipo;
    final r = t.r;
    Widget? contenido;
    if (e != null && e.estado == 'inscrito' && (e.pagoEstado == 'pendiente' || e.pagoEstado == 'revision') && r.estado == 'inscripciones') {
      final revision = e.pagoEstado == 'revision';
      contenido = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (e.motivoPago != null && !revision)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Aviso('El complejo no pudo confirmar tu pago: ${e.motivoPago}', tipo: 'ambar')),
        Row(children: [
          Escudo(nombre: e.nombre, color: Cy.hex(e.color), tam: 38),
          const SizedBox(width: 12),
          Expanded(child: revision
              ? const Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('REVISANDO TU PAGO', style: TextStyle(fontSize: 10.5, letterSpacing: .8, fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
                  Text('El complejo lo confirma pronto', style: TextStyle(fontWeight: FontWeight.w700)),
                ])
              : BotonPrincipal(
                  texto: 'Pagar inscripción · ${bs(r.precio)}',
                  detalle: e.pagoVence == null ? null : 'Tu cupo se guarda hasta las ${hhmm(e.pagoVence!)} del ${aBolivia(e.pagoVence!).day}/${aBolivia(e.pagoVence!).month}',
                  icono: Icons.qr_code_2_rounded, onTap: onPagar,
                )),
          if (revision) IconButton(onPressed: onCompartir, icon: const Icon(Icons.person_add_alt_1_rounded), tooltip: 'Invitar'),
        ]),
      ]);
    } else if (e != null) {
      contenido = Row(children: [
        Escudo(nombre: e.nombre, color: Cy.hex(e.color), tam: 38),
        const SizedBox(width: 12),
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.estado == 'espera' ? 'EN LISTA DE ESPERA' : e.pagoEstado == 'reembolso' ? 'TE DEVOLVERÁN ${bs(r.precio)}' : e.pagoEstado == 'pagado' ? 'TU EQUIPO · PAGADO ✓' : 'TU EQUIPO',
              style: TextStyle(fontSize: 10.5, letterSpacing: .8, fontWeight: FontWeight.w800, color: e.pagoEstado == 'pagado' ? Cy.verde : Cy.suave)),
          Text(e.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(17)),
        ])),
        if (r.estado == 'inscripciones' || r.estado == 'en_curso')
          Presionable(
            onTap: onCompartir,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.person_add_alt_1_rounded, color: Cy.lima, size: 18),
                const SizedBox(width: 8),
                const Text('Invitar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        if (r.estado == 'inscripciones') IconButton(onPressed: onSalir, icon: const Icon(Icons.logout_rounded), tooltip: 'Salir del equipo'),
      ]);
    } else if (r.abierto && !t.puedoProgramar) {
      contenido = Row(children: [
        Expanded(flex: 3, child: BotonPrincipal(
          texto: r.lleno ? 'Crear equipo (en espera)' : 'Crear mi equipo',
          detalle: r.precio == 0 ? 'Gratis' : '${bs(r.precio)} por equipo',
          cargando: ocupado, onTap: onInscribir, icono: Icons.add_rounded,
        )),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: SizedBox(height: 58, child: OutlinedButton.icon(onPressed: onCodigo, icon: const Icon(Icons.group_add_rounded, size: 20), label: const Text('Unirme')))),
      ]);
    }
    if (contenido == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Cy.borde)),
          boxShadow: [BoxShadow(color: Color(0x140E1A13), blurRadius: 18, offset: Offset(0, -4))]),
      child: SafeArea(top: false, child: contenido),
    );
  }
}

/// Inscribir equipo: nombre y color, con el escudo que se actualiza en vivo.
class _HojaEquipo extends StatefulWidget {
  const _HojaEquipo();
  @override
  State<_HojaEquipo> createState() => _HojaEquipoState();
}

const _coloresEquipo = ['#EA580C', '#DC2626', '#BE185D', '#7C3AED', '#4F46E5', '#2563EB', '#0891B2', '#0F766E', '#15803D', '#CA8A04', '#0E1A13'];

class _HojaEquipoState extends State<_HojaEquipo> {
  final _nombre = TextEditingController();
  String _color = _coloresEquipo.first;
  @override
  void initState() { super.initState(); _nombre.addListener(() => setState(() {})); }
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tu equipo', style: titulo(26)),
          const SizedBox(height: 4),
          const Text('Serás el capitán. Después compartes el código para que se sumen los demás.', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 18),
          Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (h, a) => ScaleTransition(scale: Tween(begin: .8, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: FadeTransition(opacity: a, child: h)),
              child: Escudo(key: ValueKey('$_color${_nombre.text}'), nombre: _nombre.text.isEmpty ? 'Mi Equipo' : _nombre.text, color: Cy.hex(_color), tam: 86),
            ),
          ),
          const SizedBox(height: 18),
          TextField(controller: _nombre, autofocus: true, maxLength: 40, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nombre del equipo', helperText: 'Obligatorio · mínimo 3 letras')),
          const SizedBox(height: 6),
          const Text('COLOR', style: TextStyle(fontSize: 11, letterSpacing: .9, fontWeight: FontWeight.w800, color: Cy.suave)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in _coloresEquipo)
              GestureDetector(
                onTap: () { HapticFeedback.selectionClick(); setState(() => _color = c); },
                child: AnimatedContainer(
                  duration: Cy.rapido, width: 34, height: 34,
                  decoration: BoxDecoration(color: Cy.hex(c), shape: BoxShape.circle,
                      border: Border.all(color: _color == c ? Cy.tinta : Colors.white, width: 3),
                      boxShadow: _color == c ? const [BoxShadow(color: Color(0x330E1A13), blurRadius: 8)] : null),
                  child: _color == c ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                ),
              ),
          ]),
          const SizedBox(height: 20),
          BotonPrincipal(
            texto: 'Inscribir equipo', icono: Icons.shield_rounded,
            onTap: _nombre.text.trim().length < 3 ? null : () => Navigator.pop(context, (_nombre.text.trim(), _color)),
          ),
        ]),
      );
}

/// Para el organizador: cargar el resultado o asignar cancha y hora a un partido.
class _HojaPartido extends StatefulWidget {
  const _HojaPartido({required this.t, required this.p});
  final TorneoDetalle t;
  final PartidoT p;
  @override
  State<_HojaPartido> createState() => _HojaPartidoState();
}

class _HojaPartidoState extends State<_HojaPartido> {
  late String _modo = widget.t.puedoProgramar && widget.p.inicio == null && widget.p.listo ? 'programar' : 'resultado';
  late int _gl = widget.p.golesLocal ?? 0, _gv = widget.p.golesVisita ?? 0;
  int _pl = 0, _pv = 0;
  // Programar
  List<Cancha> _canchas = [];
  int? _cancha;
  late DateTime _dia = () {
    final hoy = hoyBolivia();
    var d = widget.t.r.fechaInicio.isAfter(hoy) ? widget.t.r.fechaInicio : hoy;
    // el primer día de juego del torneo
    for (var i = 0; i < 14 && !diaEnMascara(widget.t.horario.diasSemana, d); i++) { d = d.add(const Duration(days: 1)); }
    return d;
  }();
  late int _hora = widget.t.horario.definido ? widget.t.horario.desde : 19;
  int _minutos = 60;

  @override
  void initState() {
    super.initState();
    if (widget.t.puedoProgramar) {
      Api.i.get('/api/complejos/${widget.t.r.complejoId}').then((c) {
        final d = ComplejoDetalle.json(c);
        setState(() {
          _canchas = d.canchas.where((k) => k.deportes.any((x) => x.deporteId == widget.t.r.deporteId)).toList();
          _cancha = widget.p.canchaId ?? widget.t.horario.canchas.firstOrNull?.id ?? _canchas.firstOrNull?.id;
        });
      }).catchError((_) {});
    }
  }

  bool get _eliminatoria => widget.p.fase == 'eliminatoria';

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(p.fase == 'eliminatoria' ? nombreRonda(p.ronda, widget.t.llave.map((x) => x.ronda).fold(1, (a, b) => a > b ? a : b)) : 'Fecha ${p.ronda}${p.grupo == null ? '' : ' · Grupo ${p.grupo}'}',
              style: const TextStyle(fontSize: 12, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
          const SizedBox(height: 4),
          Text('${p.local ?? 'Por definir'} vs ${p.visita ?? 'Por definir'}', style: titulo(22)),
          const SizedBox(height: 14),
          if (widget.t.puedoProgramar && p.listo && !p.jugado) ...[
            Segmentado<String>(opciones: const [('programar', 'Cancha y hora'), ('resultado', 'Resultado')], valor: _modo, onCambio: (v) => setState(() => _modo = v)),
            const SizedBox(height: 16),
          ],
          if (!p.listo)
            const Aviso('Todavía no se sabe quiénes juegan: se define con los partidos anteriores.', tipo: 'gris')
          else if (_modo == 'resultado') ..._resultado()
          else ..._programar(),
        ]),
      ),
    );
  }

  List<Widget> _resultado() {
    final p = widget.p;
    final empate = _gl == _gv;
    return [
      Row(children: [
        Expanded(child: _Marcador(nombre: p.local!, color: p.colorLocal, valor: _gl, onCambio: (v) => setState(() => _gl = v))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('–', style: titulo(30, color: Cy.suave))),
        Expanded(child: _Marcador(nombre: p.visita!, color: p.colorVisita, valor: _gv, onCambio: (v) => setState(() => _gv = v))),
      ]),
      AnimatedSize(
        duration: Cy.rapido, curve: Cy.salida,
        child: _eliminatoria && empate
            ? Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(children: [
                  const Text('EMPATE: DEFINE POR PENALES', style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _Marcador(nombre: 'Penales', valor: _pl, chico: true, onCambio: (v) => setState(() => _pl = v))),
                    const SizedBox(width: 30),
                    Expanded(child: _Marcador(nombre: 'Penales', valor: _pv, chico: true, onCambio: (v) => setState(() => _pv = v))),
                  ]),
                ]),
              )
            : const SizedBox(width: double.infinity),
      ),
      const SizedBox(height: 18),
      BotonPrincipal(
        texto: 'Guardar resultado', icono: Icons.check_rounded,
        detalle: _eliminatoria ? 'El ganador pasa solo a la siguiente ronda' : null,
        onTap: _eliminatoria && empate && _pl == _pv ? null : () => Navigator.pop(context, {
          'tipo': 'resultado',
          'datos': {'golesLocal': _gl, 'golesVisita': _gv, if (_eliminatoria && empate) ...{'penalesLocal': _pl, 'penalesVisita': _pv}},
        }),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: TextButton(onPressed: () => Navigator.pop(context, {'tipo': 'resultado', 'datos': {'golesLocal': 0, 'golesVisita': 0, 'walkover': 'local'}}), child: Text('W.O. gana ${p.local}', maxLines: 1, overflow: TextOverflow.ellipsis))),
        Expanded(child: TextButton(onPressed: () => Navigator.pop(context, {'tipo': 'resultado', 'datos': {'golesLocal': 0, 'golesVisita': 0, 'walkover': 'visita'}}), child: Text('W.O. gana ${p.visita}', maxLines: 1, overflow: TextOverflow.ellipsis))),
      ]),
    ];
  }

  List<Widget> _programar() {
    final hoy = hoyBolivia();
    final base = widget.t.r.fechaInicio.isAfter(hoy) ? widget.t.r.fechaInicio : hoy;
    final h = widget.t.horario;
    final lista = [for (var i = 0; i < 40; i++) DateTime(base.year, base.month, base.day + i)]
        .where((d) => diaEnMascara(h.diasSemana, d) && !d.isAfter(widget.t.r.fechaFin.add(const Duration(days: 7)))).take(16).toList();
    final apartadas = h.canchas.map((c) => c.id).toSet();
    final dentro = h.definido && apartadas.contains(_cancha) && _hora >= h.desde && _hora * 60 + _minutos <= h.hasta * 60 && diaEnMascara(h.diasSemana, _dia);
    return [
      const Text('CANCHA', style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
      const SizedBox(height: 8),
      if (_canchas.isEmpty) const LinearProgressIndicator() else Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in [..._canchas.where((k) => apartadas.contains(k.id)), ..._canchas.where((k) => !apartadas.contains(k.id))])
          FichaCy(texto: apartadas.contains(k.id) ? '${k.nombre} · apartada' : k.nombre, elegida: _cancha == k.id, onTap: () => setState(() => _cancha = k.id)),
      ]),
      const SizedBox(height: 16),
      const Text('DÍA', style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
      const SizedBox(height: 8),
      SizedBox(
        height: 64,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final d in lista)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Presionable(
                onTap: () => setState(() => _dia = d),
                child: AnimatedContainer(
                  duration: Cy.rapido, width: 52,
                  decoration: BoxDecoration(color: d == _dia ? Cy.tinta : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: d == _dia ? Cy.tinta : Cy.borde)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(dias[d.weekday % 7], style: TextStyle(fontSize: 11, color: d == _dia ? Cy.lima : Cy.suave, fontWeight: FontWeight.w700)),
                    Text('${d.day}', style: titulo(18, color: d == _dia ? Colors.white : Cy.tinta)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      const Text('HORA', style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var x = h.definido ? h.desde : 8; x <= (h.definido ? h.hasta - 1 : 22); x++)
          FichaCy(texto: '${x.toString().padLeft(2, '0')}:00', elegida: _hora == x, onTap: () => setState(() => _hora = x)),
      ]),
      if (h.definido) ...[
        const SizedBox(height: 8),
        Row(children: [
          Icon(dentro ? Icons.lock_clock_rounded : Icons.info_outline_rounded, size: 16, color: dentro ? Cy.verde : const Color(0xFFB45309)),
          const SizedBox(width: 6),
          Expanded(child: Text(
            dentro ? 'Dentro del horario apartado del torneo: no se bloquea nada extra.' : 'Fuera del horario apartado: se aparta esta hora aparte (si está libre).',
            style: TextStyle(fontSize: 12, color: dentro ? Cy.verde : const Color(0xFFB45309)),
          )),
        ]),
      ],
      const SizedBox(height: 16),
      const Text('DURACIÓN', style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
      const SizedBox(height: 8),
      Segmentado<int>(opciones: const [(40, '40 min'), (50, '50 min'), (60, '1 h'), (90, '1 h 30')], valor: _minutos, onCambio: (v) => setState(() => _minutos = v)),
      const SizedBox(height: 18),
      BotonPrincipal(
        texto: 'Apartar la cancha', icono: Icons.event_available_rounded,
        detalle: 'Les avisamos a los dos equipos',
        onTap: _cancha == null ? null : () => Navigator.pop(context, {
          'tipo': 'programar',
          'datos': {'canchaId': _cancha, 'inicio': isoBolivia(_dia, _hora), 'minutos': _minutos},
        }),
      ),
    ];
  }
}

/// Marcador grande con − y + (los números "saltan" al cambiar).
class _Marcador extends StatelessWidget {
  const _Marcador({required this.nombre, this.color, required this.valor, required this.onCambio, this.chico = false});
  final String nombre;
  final String? color;
  final int valor;
  final ValueChanged<int> onCambio;
  final bool chico;
  @override
  Widget build(BuildContext context) => Column(children: [
        if (!chico) ...[Escudo(nombre: nombre, color: Cy.hex(color ?? '#15803D'), tam: 40), const SizedBox(height: 6)],
        Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: chico ? 11 : 13, color: chico ? Cy.suave : Cy.tinta)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _Paso(icono: Icons.remove_rounded, onTap: valor > 0 ? () => onCambio(valor - 1) : null),
          SizedBox(
            width: chico ? 44 : 60,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (h, a) => ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: FadeTransition(opacity: a, child: h)),
              child: Text('$valor', key: ValueKey(valor), textAlign: TextAlign.center, style: titulo(chico ? 26 : 40)),
            ),
          ),
          _Paso(icono: Icons.add_rounded, onTap: () => onCambio(valor + 1)),
        ]),
      ]);
}

class _Paso extends StatelessWidget {
  const _Paso({required this.icono, this.onTap});
  final IconData icono;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap == null ? null : () { HapticFeedback.selectionClick(); onTap!(); },
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: onTap == null ? Cy.fondo : Cy.tinta, shape: BoxShape.circle),
          child: Icon(icono, size: 20, color: onTap == null ? Cy.suave : Colors.white),
        ),
      );
}

/// "¿Cómo se juega?": el formato explicado en 4 pasos, sin jerga.
class _ComoFunciona extends StatefulWidget {
  const _ComoFunciona({required this.formato, required this.abierto});
  final String formato;
  final bool abierto;
  @override
  State<_ComoFunciona> createState() => _ComoFuncionaState();
}

class _ComoFuncionaState extends State<_ComoFunciona> {
  late bool _abierto = widget.abierto;
  @override
  Widget build(BuildContext context) {
    final x = explicacionFormato[widget.formato];
    if (x == null) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Cy.borde)),
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _abierto = !_abierto),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(11)),
                  child: const Icon(Icons.lightbulb_outline_rounded, size: 20, color: Cy.tinta)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('¿Cómo se juega? · ${nombresFormato[widget.formato]}', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(x.corta, style: const TextStyle(color: Cy.suave, fontSize: 12.5)),
              ])),
              AnimatedRotation(turns: _abierto ? .5 : 0, duration: Cy.rapido, child: const Icon(Icons.expand_more_rounded)),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260), curve: Cy.salida, alignment: Alignment.topCenter,
          child: !_abierto ? const SizedBox(width: double.infinity) : Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(children: [
              for (final (i, paso) in x.pasos.indexed)
                Aparecer(
                  retraso: Duration(milliseconds: 60 * i),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 24, height: 24, alignment: Alignment.center,
                        decoration: const BoxDecoration(color: Cy.tinta, shape: BoxShape.circle),
                        child: Text('${i + 1}', style: const TextStyle(color: Cy.lima, fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(paso, style: const TextStyle(height: 1.35))),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// "Diego te invita a jugar con Cóndores": aceptar o rechazar.
class _BannerInvitacion extends StatelessWidget {
  const _BannerInvitacion({required this.i, required this.ocupado, required this.onResponder});
  final InvitacionT i;
  final bool ocupado;
  final ValueChanged<bool> onResponder;
  @override
  Widget build(BuildContext context) => Aparecer(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Cy.tinta, Color(0xFF1C3B26)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Escudo(nombre: i.equipo, color: Cy.hex(i.color), tam: 44),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('TE INVITARON', style: TextStyle(color: Cy.lima, fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 11)),
                Text('${i.invitadoPor.split(' ').first} quiere que juegues en ${i.equipo}', style: titulo(16, color: Colors.white)),
              ])),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: TextButton(
                onPressed: ocupado ? null : () => onResponder(false),
                style: TextButton.styleFrom(foregroundColor: Colors.white70, minimumSize: const Size.fromHeight(48)),
                child: const Text('No, gracias'),
              )),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: Presionable(
                onTap: ocupado ? null : () => onResponder(true),
                child: Container(
                  height: 48, alignment: Alignment.center,
                  decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(14)),
                  child: const Text('Aceptar y unirme', style: TextStyle(fontWeight: FontWeight.w800, color: Cy.tinta)),
                ),
              )),
            ]),
          ]),
        ),
      );
}

/// Unirse a un equipo de este torneo con su código (6 letras). Devuelve el código.
class _HojaUnirme extends StatefulWidget {
  const _HojaUnirme({required this.t, this.codigo});
  final TorneoDetalle t;
  final String? codigo;
  @override
  State<_HojaUnirme> createState() => _HojaUnirmeState();
}

class _HojaUnirmeState extends State<_HojaUnirme> {
  late final _c = TextEditingController(text: widget.codigo ?? '');
  @override
  void initState() { super.initState(); _c.addListener(() => setState(() {})); }
  @override
  Widget build(BuildContext context) {
    final equipo = widget.t.equipos.where((e) => e.codigo == _c.text.toUpperCase()).firstOrNull;
    final deEnlace = widget.codigo != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(deEnlace ? 'Te invitaron a este torneo' : 'Unirme a un equipo', style: titulo(26)),
        const SizedBox(height: 4),
        Text(deEnlace ? 'Confirma para entrar al equipo de tu amigo.' : 'Pídele al capitán el código del equipo (6 letras), o que te invite desde la app: te llegará aquí.',
            style: const TextStyle(color: Cy.suave, height: 1.35)),
        const SizedBox(height: 18),
        TextField(
          controller: _c, autofocus: !deEnlace, maxLength: 6, textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')), TextInputFormatter.withFunction((a, b) => b.copyWith(text: b.text.toUpperCase()))],
          style: titulo(34).copyWith(letterSpacing: 10),
          decoration: const InputDecoration(hintText: 'ABC123', counterText: ''),
        ),
        if (equipo != null) ...[
          const SizedBox(height: 10),
          Row(children: [Escudo(nombre: equipo.nombre, color: Cy.hex(equipo.color), tam: 30), const SizedBox(width: 10), Text(equipo.nombre, style: titulo(16))]),
        ],
        const SizedBox(height: 16),
        BotonPrincipal(texto: 'Unirme al equipo', icono: Icons.group_add_rounded, onTap: _c.text.length == 6 ? () => Navigator.pop(context, _c.text) : null),
      ]),
    );
  }
}

/// Invitar a mi equipo: buscar jugadores en CanchaYa y mandarles la invitación, o compartir el enlace.
class _HojaInvitar extends StatefulWidget {
  const _HojaInvitar({required this.t, required this.alInvitar});
  final TorneoDetalle t;
  final VoidCallback alInvitar;
  @override
  State<_HojaInvitar> createState() => _HojaInvitarState();
}

class _HojaInvitarState extends State<_HojaInvitar> {
  final _q = TextEditingController();
  List<CandidatoT> _lista = [];
  final _enviadas = <int>{};
  int? _enviando;
  Timer? _espera;
  bool _buscando = false;
  late final List<String> _pendientes = [...widget.t.invitadosPendientes];

  @override
  void dispose() { _espera?.cancel(); super.dispose(); }

  void _buscar(String q) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), () async {
      if (q.trim().length < 2) { setState(() => _lista = []); return; }
      setState(() => _buscando = true);
      try {
        final d = await Api.i.get('/api/torneos/${widget.t.r.id}/candidatos?q=${Uri.encodeQueryComponent(q.trim())}') as List;
        if (mounted) setState(() => _lista = d.map((x) => CandidatoT.json(x)).toList());
      } catch (_) {} finally { if (mounted) setState(() => _buscando = false); }
    });
  }

  Future<void> _invitar(CandidatoT c) async {
    setState(() => _enviando = c.id);
    try {
      await Api.i.post('/api/torneos/${widget.t.r.id}/invitar', {'usuarioId': c.id});
      HapticFeedback.mediumImpact();
      setState(() { _enviadas.add(c.id); _pendientes.add(c.nombre); });
      widget.alInvitar();
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    } finally {
      if (mounted) setState(() => _enviando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.t.miEquipo!;
    final enlace = '${Uri.base.origin}/app/?torneo=${widget.t.r.id}&codigo=${e.codigo}';
    final texto = '¡Juega conmigo en ${e.nombre}! Torneo "${widget.t.r.nombre}" en CanchaYa. Entra aquí para unirte: $enlace (o usa el código ${e.codigo})';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Escudo(nombre: e.nombre, color: Cy.hex(e.color), tam: 38),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Invitar a ${e.nombre}', style: titulo(22)),
            Text('${e.miembros.length} de ${widget.t.jugadoresMax} jugadores', style: const TextStyle(color: Cy.suave)),
          ])),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _q, onChanged: _buscar,
          decoration: InputDecoration(
            hintText: 'Busca por nombre o correo',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _buscando ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))) : null,
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(top: 6), children: [
            if (_q.text.trim().length >= 2 && _lista.isEmpty && !_buscando)
              const Padding(padding: EdgeInsets.all(12), child: Text('Nadie con ese nombre (o ya juega en otro equipo). Mándale el enlace por WhatsApp.', style: TextStyle(color: Cy.suave))),
            for (final c in _lista)
              Aparecer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Avatar(nombre: c.nombre, url: c.fotoUrl, tam: 40),
                    const SizedBox(width: 12),
                    Expanded(child: Text(c.nombre, style: const TextStyle(fontWeight: FontWeight.w700))),
                    _BotonInvitar(
                      hecho: c.yaInvitado || _enviadas.contains(c.id),
                      cargando: _enviando == c.id,
                      onTap: () => _invitar(c),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
        if (_pendientes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Esperando respuesta: ${_pendientes.join(', ')}', style: const TextStyle(color: Cy.suave, fontSize: 12.5)),
        ],
        const SizedBox(height: 16),
        const Row(children: [
          Expanded(child: Divider()),
          Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('o comparte el enlace', style: TextStyle(color: Cy.suave, fontSize: 12))),
          Expanded(child: Divider()),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.chat_rounded), label: const Text('WhatsApp'),
          )),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: texto));
              HapticFeedback.selectionClick();
              if (context.mounted) avisar(context, 'Enlace copiado. Código: ${e.codigo}');
            },
            icon: const Icon(Icons.link_rounded), label: Text(e.codigo ?? 'Copiar'),
          )),
        ]),
      ]),
    );
  }
}

/// "Invitar" → se transforma en "Invitado ✓".
class _BotonInvitar extends StatelessWidget {
  const _BotonInvitar({required this.hecho, required this.cargando, required this.onTap});
  final bool hecho, cargando;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: hecho || cargando ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260), curve: Cy.salida,
          height: 38, width: hecho ? 112 : 92, alignment: Alignment.center,
          decoration: BoxDecoration(color: hecho ? Cy.verdeClaro : Cy.tinta, borderRadius: BorderRadius.circular(12)),
          child: cargando
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : AnimatedSwitcher(
                  duration: Cy.rapido,
                  transitionBuilder: (h, a) => ScaleTransition(scale: a, child: h),
                  child: hecho
                      ? const Row(key: ValueKey(1), mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.check_rounded, size: 18, color: Cy.verdeOsc), SizedBox(width: 4),
                          Text('Invitado', style: TextStyle(fontWeight: FontWeight.w800, color: Cy.verdeOsc)),
                        ])
                      : const Text('Invitar', key: ValueKey(0), style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                ),
        ),
      );
}


class _ChipPago extends StatelessWidget {
  const _ChipPago({required this.estado});
  final String? estado;
  @override
  Widget build(BuildContext context) {
    final (texto, fondo, color) = switch (estado) {
      'pagado' => ('Pagado ✓', Cy.verdeClaro, Cy.verdeOsc),
      'revision' => ('Revisando pago', const Color(0xFFFFF1D6), const Color(0xFFB45309)),
      'reembolso' => ('Por devolver', const Color(0xFFFFE4E1), Cy.rojo),
      'reembolsado' => ('Devuelto', const Color(0xFFEDEBE4), Cy.suave),
      _ => ('Sin pagar', const Color(0xFFEDEBE4), Cy.suave),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
      child: Text(texto, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

/// Pagar la inscripción al QR del complejo y subir la captura. Devuelve la URL del comprobante.
class _HojaPago extends StatefulWidget {
  const _HojaPago({required this.t, required this.e});
  final TorneoDetalle t;
  final EquipoT e;
  @override
  State<_HojaPago> createState() => _HojaPagoState();
}

class _HojaPagoState extends State<_HojaPago> {
  bool _subiendo = false;
  String? _error;

  Future<void> _subir() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    setState(() { _subiendo = true; _error = null; });
    try {
      final url = await Api.i.subirImagen(await f.readAsBytes(), f.name);
      if (mounted) Navigator.pop(context, url);
    } on ApiError catch (e) {
      setState(() { _error = e.mensaje; _subiendo = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t, e = widget.e;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Paga la inscripción', style: titulo(26)),
        const SizedBox(height: 4),
        Text('Escanea el QR de ${t.r.complejo} con la app de tu banco.', style: const TextStyle(color: Cy.suave)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Cy.borde)),
          child: Column(children: [
            if (t.qrPago != null)
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(urlArchivo(t.qrPago!), height: 240, fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Aviso('No se pudo cargar el QR.', tipo: 'gris')))
            else
              const Aviso('El complejo todavía no subió su QR. Págale en recepción y pide que lo confirme.', tipo: 'ambar'),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('MONTO EXACTO', style: TextStyle(fontSize: 10.5, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
                Text(bs(t.r.precio), style: titulo(26)),
              ])),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                const Text('PON EN LA GLOSA', style: TextStyle(fontSize: 10.5, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
                InkWell(
                  onTap: () { Clipboard.setData(ClipboardData(text: e.codigo ?? '')); HapticFeedback.selectionClick(); avisar(context, 'Referencia copiada'); },
                  child: Row(children: [
                    Text(e.codigo ?? '', style: titulo(22).copyWith(letterSpacing: 3)),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 18, color: Cy.suave),
                  ]),
                ),
              ]),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        BarraDesglose(d: t.desglose),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(14)),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.shield_rounded, color: Color(0xFF2563EB), size: 20),
            SizedBox(width: 10),
            Expanded(child: Text('Paga solo a este QR. Nadie de CanchaYa ni del torneo te pedirá pagar a un número personal. Si el torneo se cancela, el complejo te devuelve la plata.',
                style: TextStyle(fontSize: 12.5, height: 1.35, color: Color(0xFF1E3A8A)))),
          ]),
        ),
        if (_error != null) ...[const SizedBox(height: 10), Aviso(_error!)],
        const SizedBox(height: 16),
        BotonPrincipal(texto: _subiendo ? 'Subiendo…' : 'Ya pagué: subir comprobante', detalle: 'Una captura de la transferencia', icono: Icons.upload_rounded, cargando: _subiendo, onTap: _subir),
      ]),
    );
  }
}
