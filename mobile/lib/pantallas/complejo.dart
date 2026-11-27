import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/calificar.dart';
import '../widgets/comunes.dart';
import '../widgets/plano.dart';
import '../tiempo_real.dart';
import 'reserva.dart';
import '../widgets/reserva_hecha.dart';

/// Complejo: plano con el estado de cada cancha a la hora elegida y reserva.
class PantallaComplejo extends StatefulWidget {
  const PantallaComplejo({super.key, required this.id, required this.nombre});
  final int id;
  final String nombre;
  @override
  State<PantallaComplejo> createState() => _PantallaComplejoState();
}

class _PantallaComplejoState extends State<PantallaComplejo> {
  ComplejoDetalle? _c;
  String? _error;
  late DateTime _dia = _primerDia();
  late int _hora = _minHora(_dia);
  Map<int, String> _estados = {};
  int? _sel;
  Timer? _espera;
  int _pedido = 0;
  StreamSubscription<Cambio>? _vivo;

  /// Horario real del complejo ese día (viene de la API). Mientras carga se asume 08:00 a 23:00.
  /// Un día sin horario devuelve (0, 0): el complejo no atiende.
  (int, int) _rango(DateTime dia) {
    final c = _c;
    if (c == null || c.horarios.isEmpty) return (8, 23);
    return c.horarios[dia.weekday % 7] ?? (0, 0);
  }

  bool _atiende(DateTime dia) => _rango(dia).$2 > _rango(dia).$1;

  /// Última hora en la que se puede llegar (el bloque que termina al cierre).
  int _ultimaHora(DateTime dia) => _rango(dia).$2 - 1;

  /// Hoy solo se puede elegir desde la hora que viene; otro día, todo el horario.
  int _minHora(DateTime dia) {
    final apertura = _rango(dia).$1;
    if (dia != hoyBolivia()) return apertura;
    final h = aBolivia(DateTime.now()).hour + 1;
    return h < apertura ? apertura : h;
  }

  bool _sinHoras(DateTime dia) => !_atiende(dia) || _minHora(dia) > _ultimaHora(dia);

  /// Primer día (de los próximos 14) en que todavía se puede reservar algo.
  DateTime _primerDia() {
    final hoy = hoyBolivia();
    for (var i = 0; i < 14; i++) {
      final d = hoy.add(Duration(days: i));
      if (!_sinHoras(d)) return d;
    }
    return hoy;
  }

  @override
  void initState() {
    super.initState();
    _cargar();
    // Si otro cliente reserva o se libera una cancha, el plano cambia solo
    _vivo = TiempoReal.i.escuchar(complejoId: widget.id, tipos: {'reservas', 'catalogo'}, alCambiar: () {
      _cargarEstado();
    });
  }

  @override
  void dispose() { _espera?.cancel(); _vivo?.cancel(); super.dispose(); }

  void _cambiarDia(DateTime d) {
    setState(() { _dia = d; if (!_sinHoras(d)) _hora = _hora.clamp(_minHora(d), _ultimaHora(d)); });
    _cargarEstado();
  }

  /// Mientras se arrastra la barra, pide el estado del plano sin esperar a soltarla (con una pausa corta)
  void _cambiarHora(double v) {
    final h = v.round();
    if (h == _hora) return;
    HapticFeedback.selectionClick();
    setState(() => _hora = h);
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 120), _cargarEstado);
  }

  Future<void> _cargar() async {
    try {
      final c = ComplejoDetalle.json(await Api.i.get('/api/complejos/${widget.id}'));
      setState(() {
        final primeraCarga = _c == null;
        _c = c;
        // Con el horario real: si hoy ya cerró, se pasa al siguiente día abierto, y la hora entra en el rango
        if (primeraCarga && _sinHoras(_dia)) { _dia = _primerDia(); _hora = _minHora(_dia); }
        if (!_sinHoras(_dia)) _hora = _hora.clamp(_minHora(_dia), _ultimaHora(_dia));
      });
      _cargarEstado();
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  Future<void> _cargarEstado() async {
    if (_sinHoras(_dia)) { setState(() => _estados = {}); return; }
    final pedido = ++_pedido;
    try {
      final r = await Api.i.get('/api/complejos/${widget.id}/estado?fecha=${fechaIso(_dia)}&hora=${_hora.toString().padLeft(2, '0')}:00');
      // Si mientras tanto se movió la barra, esta respuesta ya no sirve
      if (!mounted || pedido != _pedido) return;
      setState(() => _estados = {for (final x in r['canchas'] as List) x['canchaId'] as int: x['estado'] as String});
    } catch (_) {/* el plano se muestra igual, todo libre */}
  }

  /// Al tocar una mitad se puede elegir esa mitad o la cancha completa.
  void _tocarCancha(Cancha k) async {
    final madre = k.padreId == null ? null : _c!.canchas.where((x) => x.id == k.padreId).firstOrNull;
    if (madre == null) return _elegirCancha(k);
    setState(() => _sel = k.id);
    final elegida = await showModalBottomSheet<Cancha>(
      context: context, showDragHandle: true, backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('¿Qué quieres reservar?', style: titulo(22)),
            const SizedBox(height: 12),
            for (final x in [k, madre])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Presionable(
                  onTap: () => Navigator.pop(ctx, x),
                  child: Card(
                    child: ListTile(
                      leading: Icon(x == madre ? Icons.crop_free_rounded : Icons.splitscreen_rounded, color: Cy.verde),
                      title: Text(x == madre ? '${x.nombre} completa' : x.nombre, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('${x.deportes.map((d) => '${d.deporte} ${bs(d.precioBase)}').join(' · ')}${(_estados[x.id] ?? 'libre') != 'libre' ? ' · ocupada a esta hora' : ''}'),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _sel = null);
    if (elegida != null) _elegirCancha(elegida);
  }

  void _elegirCancha(Cancha k) async {
    setState(() => _sel = k.id);
    final reserva = await showModalBottomSheet<Reserva>(
      context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => HojaReservar(complejo: _c!, cancha: k, dia: _dia, horaSugerida: _hora),
    );
    if (!mounted) return;
    setState(() => _sel = null);
    if (reserva != null) {
      await mostrarReservaHecha(context, reserva);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaReserva(reservaInicial: reserva, complejo: _c)));
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final hoy = hoyBolivia();
    return Scaffold(
      appBar: AppBar(title: Hero(tag: 'complejo-${widget.id}', child: Material(type: MaterialType.transparency, child: Text(_c?.nombre ?? widget.nombre, style: titulo(21))))),
      body: _error != null
          ? Padding(padding: const EdgeInsets.all(20), child: Aviso(_error!))
          : c == null
              ? const Center(child: CircularProgressIndicator())
              : Ancho(max: 760, child: RefreshIndicator(
                  onRefresh: _cargar,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
                    _Portada(c: c),
                    const SizedBox(height: 14),
                    Row(children: [
                      const Icon(Icons.place_outlined, size: 18, color: Cy.suave), const SizedBox(width: 4),
                      Expanded(child: Text(c.direccion, style: const TextStyle(color: Cy.suave))),
                    ]),
                    if (c.descripcion != null && c.descripcion!.isNotEmpty) ...[const SizedBox(height: 8), Text(c.descripcion!, style: const TextStyle(height: 1.4))],
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: OutlinedButton.icon(
                        onPressed: () => comoLlegar(c.lat, c.lng),
                        icon: const Icon(Icons.directions_outlined), label: const Text('Cómo llegar'),
                      )),
                      if (c.telefono != null && c.telefono!.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Expanded(child: OutlinedButton.icon(
                          onPressed: () => contactarLocal(context, c.telefono, mensaje: 'Hola, vi ${c.nombre} en CanchaYa.'),
                          icon: const Icon(Icons.chat_outlined), label: const Text('Contactar'),
                        )),
                      ],
                    ]),
                    const SizedBox(height: 18),
                    Text('¿Cuándo quieres jugar?', style: titulo(19)),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 68,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal, itemCount: 14, separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final d = hoy.add(Duration(days: i));
                          final sel = d == _dia;
                          final cerrado = _sinHoras(d);
                          return Presionable(
                            onTap: () => _cambiarDia(d),
                            child: AnimatedContainer(
                              duration: Cy.rapido, curve: Cy.salida, width: 58,
                              decoration: BoxDecoration(color: sel ? Cy.tinta : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: sel ? Cy.tinta : Cy.borde)),
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Text(i == 0 ? 'Hoy' : dias[d.weekday % 7], style: TextStyle(fontSize: 12, color: sel ? Cy.lima : Cy.suave, fontWeight: FontWeight.w600)),
                                Text('${d.day}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: sel ? Colors.white : cerrado ? Cy.borde : Cy.tinta, decoration: cerrado ? TextDecoration.lineThrough : null)),
                              ]),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_sinHoras(_dia))
                      Aviso(_atiende(_dia) ? 'Por hoy ya no quedan horarios. Elige otro día.' : 'El complejo no atiende este día. Elige otro.', tipo: 'gris', icono: Icons.nightlight_round)
                    else ...[
                      Row(children: [
                        const Text('Hora de llegada', style: TextStyle(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 150),
                          transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a), child: w)),
                          child: Text('${_hora.toString().padLeft(2, '0')}:00 – ${((_hora + 1) % 24).toString().padLeft(2, '0')}:00',
                              key: ValueKey(_hora), style: titulo(18)),
                        ),
                      ]),
                      Slider(
                        value: _hora.clamp(_minHora(_dia), _ultimaHora(_dia)).toDouble(),
                        min: _minHora(_dia).toDouble(),
                        max: _minHora(_dia) == _ultimaHora(_dia) ? _ultimaHora(_dia) + 0.001 : _ultimaHora(_dia).toDouble(),
                        divisions: (_ultimaHora(_dia) - _minHora(_dia)).clamp(1, 24),
                        label: '${_hora.toString().padLeft(2, '0')}:00',
                        onChanged: _minHora(_dia) == _ultimaHora(_dia) ? null : _cambiarHora,
                      ),
                      Row(children: [
                        Text('${_minHora(_dia).toString().padLeft(2, '0')}:00', style: const TextStyle(color: Cy.suave, fontSize: 12)),
                        const Spacer(),
                        Text('${_ultimaHora(_dia).toString().padLeft(2, '0')}:00', style: const TextStyle(color: Cy.suave, fontSize: 12)),
                      ]),
                    ],
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(child: Text('Toca una cancha', style: titulo(19))),
                      Text('${c.canchas.length} canchas', style: const TextStyle(color: Cy.suave)),
                    ]),
                    const SizedBox(height: 10),
                    PlanoComplejo(complejo: c, estados: _estados, seleccion: _sel, onCancha: _tocarCancha),
                    const SizedBox(height: 10),
                    const LeyendaPlano(),
                    const SizedBox(height: 20),
                    for (final (i, k) in c.canchas.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Aparecer(retraso: Duration(milliseconds: 40 * i.clamp(0, 5)), child: _FilaCancha(cancha: k, estado: _estados[k.id] ?? 'libre', complejo: c, onTap: () => _elegirCancha(k))),
                      ),
                    const SizedBox(height: 8),
                    Aviso('Para confirmar pagas un adelanto del ${c.porcentajeAdelanto} %. Puedes cancelar sin perderlo hasta ${c.horasLimiteCancelacion} h antes.', tipo: 'gris', icono: Icons.info_outline),
                    const SizedBox(height: 24),
                    _Resenas(c: c),
                  ]),
                )),
    );
  }
}

class _FilaCancha extends StatelessWidget {
  const _FilaCancha({required this.cancha, required this.estado, required this.complejo, required this.onTap});
  final Cancha cancha;
  final String estado;
  final ComplejoDetalle complejo;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final madre = cancha.padreId == null ? null : complejo.canchas.where((x) => x.id == cancha.padreId).firstOrNull;
    final precio = cancha.deportes.isEmpty ? null : cancha.deportes.map((d) => d.precioBase).reduce((a, b) => a < b ? a : b);
    return Presionable(
      onTap: onTap,
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Container(width: 12, height: 40, decoration: BoxDecoration(color: Cy.superficie[cancha.superficie], borderRadius: BorderRadius.circular(4))),
          title: Text(cancha.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            cancha.deportes.map((d) => d.deporte).join(' · '),
            if (cancha.techada) 'techada',
            if (madre != null) 'mitad de ${madre.nombre}',
          ].join(' · ')),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (precio != null) Text(bs(precio), style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(estado == 'ocupada' ? 'ocupada' : 'libre', style: TextStyle(fontSize: 12, color: estado == 'ocupada' ? Cy.rojo : Cy.verde, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

/// Hoja inferior: deporte, horas libres y confirmación.
class HojaReservar extends StatefulWidget {
  const HojaReservar({super.key, required this.complejo, required this.cancha, required this.dia, required this.horaSugerida});
  final ComplejoDetalle complejo;
  final Cancha cancha;
  final DateTime dia;
  final int horaSugerida;
  @override
  State<HojaReservar> createState() => _HojaReservarState();
}

class _HojaReservarState extends State<HojaReservar> {
  late int _deporte = widget.cancha.deportes.first.deporteId;
  Disponibilidad? _disp;
  int? _desde; // índice del primer bloque
  int _horas = 1;
  bool _enviando = false;
  String? _error;
  List<String> _alternativas = [];
  StreamSubscription<Cambio>? _vivo;

  @override
  void initState() {
    super.initState();
    _cargar();
    // Si otra persona reserva mientras esta hoja está abierta, las horas se actualizan solas
    _vivo = TiempoReal.i.escuchar(complejoId: widget.complejo.id, tipos: {'reservas', 'catalogo'}, alCambiar: _refrescar);
  }

  @override
  void dispose() { _vivo?.cancel(); super.dispose(); }

  /// Vuelve a pedir las horas sin perder lo elegido: si la hora de inicio sigue libre se mantiene,
  /// y la duración se recorta a lo que todavía cabe antes de la siguiente reserva.
  Future<void> _refrescar() async {
    try {
      final d = Disponibilidad.json(await Api.i.get('/api/canchas/${widget.cancha.id}/disponibilidad?fecha=${fechaIso(widget.dia)}&deporteId=$_deporte'));
      if (!mounted) return;
      setState(() {
        _disp = d;
        if (_desde != null && (_desde! >= d.bloques.length || !d.bloques[_desde!].libre)) { _desde = null; _horas = 1; }
        if (_horas > _maxHoras) _horas = _maxHoras;
      });
    } catch (_) {/* se mantiene lo que había */}
  }

  Future<void> _cargar() async {
    setState(() { _disp = null; _desde = null; _error = null; _alternativas = []; });
    try {
      final d = Disponibilidad.json(await Api.i.get('/api/canchas/${widget.cancha.id}/disponibilidad?fecha=${fechaIso(widget.dia)}&deporteId=$_deporte'));
      final sugerido = d.bloques.indexWhere((b) => b.libre && b.hora.startsWith(widget.horaSugerida.toString().padLeft(2, '0')));
      setState(() { _disp = d; _desde = sugerido >= 0 ? sugerido : null; _horas = 1; });
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    }
  }

  /// Cuántas horas seguidas libres hay desde el bloque elegido (máximo 4).
  int get _maxHoras {
    if (_disp == null || _desde == null) return 1;
    var n = 0;
    for (var i = _desde!; i < _disp!.bloques.length && _disp!.bloques[i].libre && n < 4; i++) { n++; }
    return n.clamp(1, 4);
  }

  /// Explica por qué no se puede reservar más tiempo desde la hora elegida (o null si caben las 4 horas).
  String? get _motivoLimite {
    final d = _disp;
    if (d == null || _desde == null || _maxHoras >= 4) return null;
    final hasta = d.bloques[_desde! + _maxHoras - 1].fin;
    final i = _desde! + _maxHoras;
    if (i >= d.bloques.length) return 'Puedes reservar hasta las ${hhmm(hasta)}: a esa hora cierra la cancha.';
    return 'Puedes reservar hasta las ${hhmm(hasta)}: desde esa hora la cancha ya está reservada.';
  }

  double get _total => _desde == null ? 0 : _disp!.bloques.skip(_desde!).take(_horas).fold(0.0, (s, b) => s + b.precio);

  Future<void> _reservar() async {
    final ini = _disp!.bloques[_desde!];
    final fin = _disp!.bloques[_desde! + _horas - 1];
    setState(() { _enviando = true; _error = null; _alternativas = []; });
    try {
      final r = Reserva.json(await Api.i.post('/api/reservas', {
        'canchaId': widget.cancha.id, 'deporteId': _deporte,
        'inicio': ini.inicio.toUtc().toIso8601String(), 'fin': fin.fin.toUtc().toIso8601String(),
      }));
      if (mounted) Navigator.of(context).pop(r);
    } on ApiError catch (e) {
      setState(() {
        _error = e.mensaje;
        if (e.datos is List) _alternativas = (e.datos as List).map((a) => '${a['cancha']} ${hhmm(DateTime.parse(a['inicio']))}').cast<String>().toList();
      });
      if (e.status == 409) _refrescar();
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.cancha;
    final d = _disp;
    final adelanto = _total * widget.complejo.porcentajeAdelanto / 100;
    // Las horas que ya pasaron no se muestran: solo lo que de verdad se puede reservar
    final visibles = d == null ? <(int, Bloque)>[] : [for (final (i, b) in d.bloques.indexed) if (b.estado != 'pasado') (i, b)];
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k.nombre, style: titulo(26)),
              const SizedBox(height: 2),
              Text(widget.complejo.nombre, style: const TextStyle(color: Cy.suave, fontWeight: FontWeight.w600)),
            ])),
            _Fecha(dia: widget.dia),
          ]),
          const SizedBox(height: 18),
          if (k.deportes.length > 1) ...[
            const _Rotulo('¿Qué vas a jugar?'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in k.deportes)
                FichaCy(
                  texto: '${x.deporte} · ${bs(x.precioBase)}', deporte: x.deporte, elegida: _deporte == x.deporteId,
                  onTap: () { setState(() => _deporte = x.deporteId); _cargar(); },
                ),
            ]),
            const SizedBox(height: 18),
          ],
          Row(children: [
            const _Rotulo('Hora de inicio'),
            const Spacer(),
            if (d != null && d.abierto) Text('${d.apertura} – ${d.cierre}', style: const TextStyle(color: Cy.suave, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: Cy.rapido,
            child: d == null
                ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
                : !d.abierto
                    ? const Aviso('La cancha no atiende este día.', tipo: 'gris')
                    : visibles.isEmpty
                        ? const Aviso('Por hoy ya no quedan horas. Elige otro día.', tipo: 'gris', icono: Icons.nightlight_round)
                        : GridView.count(
                            key: ValueKey(_deporte), crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 1.25,
                            children: [
                              for (final (j, (i, b)) in visibles.indexed)
                                Aparecer(
                                  retraso: Duration(milliseconds: 18 * j.clamp(0, 12)),
                                  child: _Bloque(
                                    bloque: b,
                                    elegido: _desde != null && i >= _desde! && i < _desde! + _horas,
                                    primero: _desde == i,
                                    onTap: b.libre ? () { HapticFeedback.selectionClick(); setState(() { _desde = i; _horas = 1; }); } : null,
                                  ),
                                ),
                            ],
                          ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260), curve: Cy.salida,
            child: _desde == null ? const SizedBox(width: double.infinity) : Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const _Rotulo('¿Cuánto tiempo?'),
                const SizedBox(height: 8),
                Segmentado<int>(
                  opciones: [for (var h = 1; h <= 4; h++) (h, '$h h')],
                  valor: _horas, habilitada: (h) => h <= _maxHoras,
                  onCambio: (h) => setState(() => _horas = h),
                ),
                if (_motivoLimite != null) ...[
                  const SizedBox(height: 8),
                  Aviso(_motivoLimite!, tipo: 'gris', icono: Icons.schedule_rounded),
                ],
              ]),
            ),
          ),
          if (_error != null) ...[const SizedBox(height: 12), Aviso(_error!)],
          if (_alternativas.isNotEmpty) ...[const SizedBox(height: 8), Aviso('Libres cerca: ${_alternativas.join(' · ')}', tipo: 'gris')],
          const SizedBox(height: 18),
          AnimatedOpacity(
            opacity: _desde == null ? .45 : 1, duration: Cy.rapido,
            child: _Ticket(
              horario: _desde == null ? 'Elige una hora' : '${d!.bloques[_desde!].hora} – ${hhmm(d.bloques[_desde! + _horas - 1].fin)}',
              total: _total, adelanto: adelanto, porcentaje: widget.complejo.porcentajeAdelanto,
            ),
          ),
          const SizedBox(height: 14),
          BotonPrincipal(
            texto: 'Reservar', detalle: 'Te la guardamos 10 minutos mientras pagas',
            cargando: _enviando,
            onTap: _desde == null ? null : _reservar,
          ),
        ]),
      ),
    );
  }
}

class _Rotulo extends StatelessWidget {
  const _Rotulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Text(t.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: Cy.suave));
}

/// Fecha como "hoja de calendario".
class _Fecha extends StatelessWidget {
  const _Fecha({required this.dia});
  final DateTime dia;
  @override
  Widget build(BuildContext context) {
    final b = dia.add(const Duration(hours: 12));
    return Container(
      width: 62,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Cy.borde)),
      child: Column(children: [
        Container(width: double.infinity, color: Cy.tinta, padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(dias[b.weekday % 7].toUpperCase(), textAlign: TextAlign.center, style: const TextStyle(color: Cy.lima, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8))),
        Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('${b.day}', style: titulo(24))),
      ]),
    );
  }
}

/// Resumen como talón de entrada: horario, total y adelanto, con muescas y línea punteada.
class _Ticket extends StatelessWidget {
  const _Ticket({required this.horario, required this.total, required this.adelanto, required this.porcentaje});
  final String horario;
  final double total, adelanto;
  final int porcentaje;
  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: const _Muescas(),
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('HORARIO', style: TextStyle(fontSize: 10, letterSpacing: .8, fontWeight: FontWeight.w800, color: Cy.suave)),
              AnimatedSwitcher(duration: Cy.rapido, child: Text(horario, key: ValueKey(horario), style: titulo(19))),
            ])),
            // Línea punteada vertical entre las dos mitades del talón
            CustomPaint(size: const Size(1, 44), painter: _Punteada()),
            const SizedBox(width: 16),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              AnimatedSwitcher(duration: Cy.rapido, child: Text(bs(total), key: ValueKey(total), style: titulo(22))),
              Text('adelanto ${bs(adelanto)} ($porcentaje %)', style: const TextStyle(color: Cy.suave, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ]),
          ]),
        ),
      );
}

class _Muescas extends CustomClipper<Path> {
  const _Muescas();
  @override
  Path getClip(Size s) {
    const r = 9.0;
    final base = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(18)));
    final x = s.width * .62;
    final muescas = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(x, s.height), radius: r));
    return Path.combine(PathOperation.difference, base, muescas);
  }
  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

class _Punteada extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Cy.borde..strokeWidth = 1.4;
    for (double y = 0; y < s.height; y += 6) { c.drawLine(Offset(0, y), Offset(0, y + 3), p); }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Bloque extends StatelessWidget {
  const _Bloque({required this.bloque, required this.elegido, required this.primero, this.onTap});
  final Bloque bloque;
  final bool elegido, primero;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final libre = bloque.libre;
    return Presionable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Cy.rapido, curve: Cy.salida,
        decoration: BoxDecoration(
          color: elegido ? Cy.tinta : libre ? Colors.white : const Color(0xFFEDEBE4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: elegido ? Cy.tinta : libre ? Cy.borde : Colors.transparent),
          boxShadow: elegido ? const [BoxShadow(color: Color(0x330E1A13), blurRadius: 10, offset: Offset(0, 4))] : null,
        ),
        child: Stack(children: [
          if (!libre) const Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.all(Radius.circular(16)), child: CustomPaint(painter: _RayasOcupado()))),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(bloque.hora, style: titulo(17, color: elegido ? Colors.white : libre ? Cy.tinta : const Color(0xFF9EA59E))),
              const SizedBox(height: 1),
              Text(libre ? bs(bloque.precio) : 'ocupado',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: elegido ? Cy.lima : libre ? Cy.suave : const Color(0xFF9EA59E))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RayasOcupado extends CustomPainter {
  const _RayasOcupado();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = const Color(0x14000000)..strokeWidth = 5;
    for (double x = -s.height; x < s.width; x += 12) { c.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p); }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Foto de portada con la calificación encima.
class _Portada extends StatelessWidget {
  const _Portada({required this.c});
  final ComplejoDetalle c;
  @override
  Widget build(BuildContext context) {
    final deporte = c.canchas.expand((k) => k.deportes).map((d) => d.deporte).firstOrNull;
    return Aparecer(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 16 / 8,
          child: Stack(fit: StackFit.expand, children: [
            FotoComplejo(url: c.fotoUrl, deporte: deporte),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC07130C)], stops: [.45, 1]))),
            Positioned(
              left: 14, bottom: 12, right: 14,
              child: Row(children: [
                if (c.calificacion != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.star_rounded, color: Color(0xFFF5A524), size: 16),
                      const SizedBox(width: 4),
                      Text(c.calificacion!.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('  ${c.numResenas} ${c.numResenas == 1 ? 'reseña' : 'reseñas'}', style: const TextStyle(color: Cy.suave, fontSize: 12)),
                    ]),
                  ),
                ] else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(99)),
                    child: const Text('Nuevo en CanchaYa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Cy.tinta)),
                  ),
                const Spacer(),
                Text('${c.canchas.length} ${c.canchas.length == 1 ? 'cancha' : 'canchas'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Lo que dicen quienes jugaron ahí.
class _Resenas extends StatelessWidget {
  const _Resenas({required this.c});
  final ComplejoDetalle c;
  @override
  Widget build(BuildContext context) {
    if (c.resenas.isEmpty) {
      return const Aviso('Aún no hay reseñas. Solo pueden calificar quienes jugaron aquí: después de tu partido te preguntaremos qué tal estuvo.', tipo: 'gris', icono: Icons.star_outline_rounded);
    }
    // Cuántas de cada puntuación (para las barritas)
    final cuenta = List.filled(6, 0);
    for (final r in c.resenas) { cuenta[r.puntuacion]++; }
    final maximo = cuenta.reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Lo que dicen los que jugaron', style: titulo(19)),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Column(children: [
              Text(c.calificacion?.toStringAsFixed(1) ?? '–', style: titulo(40)),
              Estrellas(c.calificacion ?? 0, tam: 16),
              const SizedBox(height: 4),
              Text('${c.numResenas} reseñas', style: const TextStyle(color: Cy.suave, fontSize: 12)),
            ]),
            const SizedBox(width: 18),
            Expanded(child: Column(children: [
              for (var n = 5; n >= 1; n--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    SizedBox(width: 12, child: Text('$n', style: const TextStyle(fontSize: 12, color: Cy.suave))),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: cuenta[n] / maximo),
                          duration: Duration(milliseconds: 500 + (5 - n) * 60), curve: Cy.salida,
                          builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 7, backgroundColor: Cy.fondo, color: const Color(0xFFF5A524)),
                        ),
                      ),
                    ),
                  ]),
                ),
            ])),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      for (final r in c.resenas.where((r) => r.comentario != null).take(6))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(nombre: r.usuario, url: r.fotoUsuario, tam: 32),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.usuario, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('Jugó en ${r.cancha} · ${fechaLarga(r.fecha)}', style: const TextStyle(color: Cy.suave, fontSize: 12)),
                  ])),
                  Estrellas(r.puntuacion.toDouble(), tam: 14),
                ]),
                const SizedBox(height: 8),
                Text(r.comentario!, style: const TextStyle(height: 1.35)),
              ]),
            ),
          ),
        ),
    ]);
  }
}
