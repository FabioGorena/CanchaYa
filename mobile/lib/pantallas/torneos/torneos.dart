import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../modelos_torneo.dart';
import '../../sesion.dart';
import '../../tema.dart';
import '../../tiempo_real.dart';
import '../../widgets/celebracion.dart';
import '../../widgets/comunes.dart';
import 'crear_torneo.dart';
import 'torneo_detalle.dart';

/// Pestaña de torneos: los tuyos, los abiertos para inscribirse y los que se están jugando.
class Torneos extends StatefulWidget {
  const Torneos({super.key});
  @override
  State<Torneos> createState() => TorneosState();
}

class TorneosState extends State<Torneos> {
  List<TorneoResumen> _todos = [], _mios = [];
  List<InvitacionT> _invitaciones = [];
  final _scroll = ScrollController();
  final _claveLista = GlobalKey();
  List<Deporte> _deportes = [];
  int? _deporte;
  bool _cargando = true;
  String? _error;
  dynamic _sub;

  @override
  void initState() {
    super.initState();
    Api.i.get('/api/deportes').then((d) => setState(() => _deportes = (d as List).map((x) => Deporte.json(x)).toList())).catchError((_) {});
    cargar();
    _sub = TiempoReal.i.escuchar(tipos: {'torneos'}, alCambiar: () => cargar(silencioso: true));
  }

  @override
  void dispose() { _sub?.cancel(); _scroll.dispose(); super.dispose(); }

  Future<void> cargar({bool silencioso = false}) async {
    if (!silencioso) setState(() { _cargando = true; _error = null; });
    try {
      final r = await Future.wait([
        Api.i.get('/api/torneos${_deporte == null ? '' : '?deporteId=$_deporte'}'),
        Api.i.get('/api/torneos/mios'),
        Api.i.get('/api/torneos/invitaciones').catchError((_) => []),
      ]);
      setState(() {
        _todos = (r[0] as List).map((x) => TorneoResumen.json(x)).toList();
        _invitaciones = (r[2] as List).map((x) => InvitacionT.json(x)).toList();
        _mios = (r[1] as List).map((x) => TorneoResumen.json(x)).where((t) => t.estado != 'cancelado' && t.estado != 'rechazado' || t.soyOrganizador).toList();
      });
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _verTorneos() {
    final c = _claveLista.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 500), curve: Cy.salida);
  }

  Future<void> _abrir(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TorneoDetallePantalla(id: id)));
    cargar(silencioso: true);
  }

  Future<void> _crear() async {
    final id = await Navigator.of(context).push<int>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const CrearTorneo()));
    if (id != null) { await cargar(silencioso: true); _abrir(id); }
  }

  @override
  Widget build(BuildContext context) {
    final abiertos = _todos.where((t) => t.estado == 'inscripciones').toList();
    final enJuego = _todos.where((t) => t.estado == 'en_curso').toList();
    final terminados = _todos.where((t) => t.estado == 'finalizado').toList();
    return RefreshIndicator(
      onRefresh: cargar,
      color: Cy.tinta,
      child: CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(child: _Portada(onCrear: _crear, onVer: _verTorneos, abiertos: abiertos.length)),
        if (_invitaciones.isNotEmpty) ...[
          const _Titulo('Te invitaron'),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.separated(
              itemCount: _invitaciones.length, separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) => Aparecer(child: _TarjetaInvitacion(i: _invitaciones[i], onTap: () => _abrir(_invitaciones[i].torneoId))),
            ),
          ),
        ],
        SliverToBoxAdapter(
          key: _claveLista,
          child: SizedBox(
            height: 58,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 12, 16, 6), children: [
              Padding(padding: const EdgeInsets.only(right: 8), child: FichaCy(texto: 'Todos', elegida: _deporte == null, onTap: () { setState(() => _deporte = null); cargar(); })),
              for (final d in _deportes)
                Padding(padding: const EdgeInsets.only(right: 8), child: FichaCy(texto: d.nombre, deporte: d.nombre, elegida: _deporte == d.id, onTap: () { setState(() => _deporte = d.id); cargar(); })),
            ]),
          ),
        ),
        if (_cargando && _todos.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
        else ...[
          if (_error != null) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(16), child: Aviso(_error!))),
          if (_mios.isNotEmpty) ...[
            const _Titulo('Tus torneos'),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _mios.length, separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => Aparecer(retraso: Duration(milliseconds: 40 * i), child: _TarjetaMia(t: _mios[i], onTap: () => _abrir(_mios[i].id))),
                ),
              ),
            ),
          ],
          if (abiertos.isNotEmpty) ...[const _Titulo('Inscripciones abiertas'), _lista(abiertos)],
          if (enJuego.isNotEmpty) ...[const _Titulo('Se están jugando'), _lista(enJuego)],
          if (terminados.isNotEmpty) ...[const _Titulo('Terminados'), _lista(terminados)],
          if (_todos.isEmpty && _error == null)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.all(16),
              child: _Vacio(onCrear: _crear),
            )),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ]),
    );
  }

  Widget _lista(List<TorneoResumen> l) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: l.length, separatorBuilder: (_, _) => const SizedBox(height: 14),
          itemBuilder: (_, i) => Aparecer(retraso: Duration(milliseconds: 50 * i.clamp(0, 6)), child: TarjetaTorneo(t: l[i], onTap: () => _abrir(l[i].id))),
        ),
      );
}

/// Pide el código de 6 letras y te une al equipo. Devuelve el id del torneo.
Future<int?> unirseConCodigo(BuildContext context) async {
  final ctl = TextEditingController();
  String? error;
  bool enviando = false;
  return showModalBottomSheet<int>(
    context: context, isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, set) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Unirme a un equipo', style: titulo(26)),
        const SizedBox(height: 4),
        const Text('Pídele a tu capitán el código de 6 letras del equipo.', style: TextStyle(color: Cy.suave)),
        const SizedBox(height: 18),
        TextField(
          controller: ctl, autofocus: true, maxLength: 6, textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')), _Mayusculas()],
          style: titulo(34).copyWith(letterSpacing: 10),
          decoration: const InputDecoration(hintText: 'ABC123', counterText: ''),
        ),
        if (error != null) ...[const SizedBox(height: 10), Aviso(error!)],
        const SizedBox(height: 14),
        BotonPrincipal(
          texto: 'Unirme', cargando: enviando,
          onTap: () async {
            if (ctl.text.length != 6) { set(() => error = 'El código tiene 6 letras o números.'); return; }
            set(() { enviando = true; error = null; });
            try {
              final r = TorneoDetalle.json(await Api.i.post('/api/torneos/unirse', {'codigo': ctl.text}));
              if (c.mounted) {
                Navigator.pop(c, r.r.id);
                celebrar(context);
                avisar(context, '¡Ya eres parte de ${r.miEquipo?.nombre}!');
              }
            } on ApiError catch (e) {
              set(() { error = e.mensaje; enviando = false; });
            }
          },
        ),
      ]),
    )),
  );
}

class _Mayusculas extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue a, TextEditingValue b) => b.copyWith(text: b.text.toUpperCase());
}

/// Encabezado oscuro con el trofeo que gira despacio entre destellos.
class _Portada extends StatelessWidget {
  const _Portada({required this.onCrear, required this.onVer, required this.abiertos});
  final VoidCallback onCrear, onVer;
  final int abiertos;
  @override
  Widget build(BuildContext context) {
    final propietario = Sesion.i.usuario?.rol != 'cliente';
    return Container(
      decoration: const BoxDecoration(
        color: Cy.noche,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        const Positioned(right: -30, top: -10, child: _TrofeoVivo()),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Cy.lima.withValues(alpha: .14), borderRadius: BorderRadius.circular(99), border: Border.all(color: Cy.lima.withValues(alpha: .4))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const _Latido(),
                  const SizedBox(width: 7),
                  Text(abiertos == 0 ? 'Torneos en tu ciudad' : '$abiertos ${abiertos == 1 ? 'torneo' : 'torneos'} con inscripción abierta',
                      style: const TextStyle(color: Cy.lima, fontSize: 12, fontWeight: FontWeight.w800)),
                ]),
              ),
              const SizedBox(height: 14),
              Aparecer(child: Text('Arma tu equipo.\nGana la copa.', style: titulo(34, color: Colors.white).copyWith(height: 1.05))),
              const SizedBox(height: 8),
              const Text('Entra a un torneo, crea tu equipo o súmate al de tus amigos, y sigue los resultados en vivo.', style: TextStyle(color: Color(0xFFB9CEC0), height: 1.3)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: _BotonClaro(icono: Icons.travel_explore_rounded, texto: 'Ver torneos', relleno: true, onTap: onVer)),
                const SizedBox(width: 10),
                Expanded(child: _BotonClaro(icono: Icons.add_rounded, texto: propietario ? 'Crear torneo' : 'Organizar el tuyo', onTap: onCrear)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _BotonClaro extends StatelessWidget {
  const _BotonClaro({required this.icono, required this.texto, required this.onTap, this.relleno = false});
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  final bool relleno;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            color: relleno ? Cy.lima : Colors.white.withValues(alpha: .06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: relleno ? Cy.lima : Colors.white24),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icono, size: 20, color: relleno ? Cy.tinta : Colors.white),
            const SizedBox(width: 8),
            Flexible(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: relleno ? Cy.tinta : Colors.white))),
          ]),
        ),
      );
}

/// Punto lima que late (algo está pasando ahora).
class _Latido extends StatefulWidget {
  const _Latido();
  @override
  State<_Latido> createState() => _LatidoState();
}

class _LatidoState extends State<_Latido> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 10, height: 10,
        child: AnimatedBuilder(animation: _c, builder: (_, _) => Stack(alignment: Alignment.center, children: [
          Transform.scale(scale: 1 + _c.value * 1.4, child: Container(decoration: BoxDecoration(shape: BoxShape.circle, color: Cy.lima.withValues(alpha: .5 * (1 - _c.value))))),
          Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Cy.lima)),
        ])),
      );
}

/// Trofeo grande y tenue que flota y gira apenas, con destellos alrededor.
class _TrofeoVivo extends StatefulWidget {
  const _TrofeoVivo();
  @override
  State<_TrofeoVivo> createState() => _TrofeoVivoState();
}

class _TrofeoVivoState extends State<_TrofeoVivo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return const Icon(Icons.emoji_events_rounded, size: 190, color: Color(0x14B8F04A));
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = _c.value * 2 * math.pi;
        return SizedBox(
          width: 220, height: 220,
          child: Stack(alignment: Alignment.center, children: [
            Transform.translate(
              offset: Offset(0, math.sin(t) * 6),
              child: Transform.rotate(angle: math.sin(t) * .06, child: const Icon(Icons.emoji_events_rounded, size: 190, color: Color(0x1FB8F04A))),
            ),
            for (var k = 0; k < 4; k++)
              Transform.translate(
                offset: Offset(math.cos(t + k * 1.6) * 92, math.sin(t * 1.3 + k) * 70),
                child: Opacity(
                  opacity: (.25 + .75 * (math.sin(t * 2 + k * 2) * .5 + .5)) * .7,
                  child: Icon(Icons.auto_awesome, size: 10 + k * 3.0, color: Cy.lima),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
        child: Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 10), child: Text(t, style: titulo(20))),
      );
}

/// Tarjeta de un torneo: portada del deporte, estado, fechas, cupo y premio.
class TarjetaTorneo extends StatelessWidget {
  const TarjetaTorneo({super.key, required this.t, required this.onTap});
  final TorneoResumen t;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x120E1A13), blurRadius: 18, offset: Offset(0, 6))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 132,
              child: Stack(fit: StackFit.expand, children: [
                Hero(tag: 'torneo-${t.id}', child: FotoComplejo(url: null, deporte: t.deporte)),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0xE607130C)]))),
                Positioned(left: 14, top: 12, child: EstadoTorneo(t: t)),
                Positioned(right: 12, top: 10, child: Container(
                  padding: const EdgeInsets.all(7), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: PelotaDeporte(t.deporte, tam: 18),
                )),
                Positioned(
                  left: 16, right: 16, bottom: 12,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: titulo(22, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text('${t.complejo} · ${nombresFormato[t.formato]}', style: const TextStyle(color: Color(0xFFCADBD0), fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  _Dato(icono: Icons.event_rounded, texto: rangoFechas(t.fechaInicio, t.fechaFin)),
                  const SizedBox(width: 14),
                  _Dato(icono: Icons.payments_outlined, texto: t.precio == 0 ? 'Gratis' : '${bs(t.precio)} / equipo'),
                ]),
                if (t.premio != null) ...[
                  const SizedBox(height: 8),
                  _Dato(icono: Icons.emoji_events_outlined, texto: t.premio!, color: const Color(0xFFB7791F)),
                ],
                if (t.estado == 'inscripciones') ...[
                  const SizedBox(height: 12),
                  Cupo(inscritos: t.inscritos, cupo: t.cupo, espera: t.enEspera),
                ],
                if (t.campeon != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    const Icon(Icons.emoji_events_rounded, color: Color(0xFFF5C451), size: 18),
                    const SizedBox(width: 6),
                    Text('Campeón: ${t.campeon}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      );
}

class _Dato extends StatelessWidget {
  const _Dato({required this.icono, required this.texto, this.color});
  final IconData icono;
  final String texto;
  final Color? color;
  @override
  Widget build(BuildContext context) => Flexible(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 16, color: color ?? Cy.suave),
          const SizedBox(width: 5),
          Flexible(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color ?? Cy.tinta))),
        ]),
      );
}

/// Barra de cupo que se llena con animación.
class Cupo extends StatelessWidget {
  const Cupo({super.key, required this.inscritos, required this.cupo, this.espera = 0});
  final int inscritos, cupo, espera;
  @override
  Widget build(BuildContext context) {
    final lleno = inscritos >= cupo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('$inscritos', style: titulo(16)),
        Text(' / $cupo equipos', style: const TextStyle(color: Cy.suave, fontWeight: FontWeight.w600, fontSize: 13)),
        const Spacer(),
        Text(lleno ? (espera > 0 ? 'Lleno · $espera en espera' : 'Lleno · queda lista de espera') : 'Quedan ${cupo - inscritos} cupos',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: lleno ? Cy.rojo : Cy.verde)),
      ]),
      const SizedBox(height: 7),
      ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: (inscritos / cupo).clamp(0, 1)), duration: const Duration(milliseconds: 900), curve: Cy.salida,
          builder: (_, v, _) => Stack(children: [
            Container(height: 8, color: const Color(0xFFEDEBE4)),
            FractionallySizedBox(widthFactor: v, child: Container(height: 8, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Cy.verde, Cy.lima])))),
          ]),
        ),
      ),
    ]);
  }
}

/// Píldora de estado del torneo (con punto que late si se está jugando).
class EstadoTorneo extends StatelessWidget {
  const EstadoTorneo({super.key, required this.t});
  final TorneoResumen t;
  @override
  Widget build(BuildContext context) {
    final (fondo, texto) = switch (t.estado) {
      'inscripciones' => (Cy.lima, Cy.tinta),
      'en_curso' => (const Color(0xFFFF5A3C), Colors.white),
      'finalizado' => (Colors.white, Cy.tinta),
      'solicitado' => (const Color(0xFFFDE68A), Cy.tinta),
      _ => (const Color(0xFFE5E7EB), Cy.suave),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (t.estado == 'en_curso') ...[const _PuntoVivo(), const SizedBox(width: 6)],
        Text(t.estado == 'en_curso' ? 'EN JUEGO' : (nombresEstadoTorneo[t.estado] ?? t.estado), style: TextStyle(color: texto, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .3)),
      ]),
    );
  }
}

class _PuntoVivo extends StatefulWidget {
  const _PuntoVivo();
  @override
  State<_PuntoVivo> createState() => _PuntoVivoState();
}

class _PuntoVivoState extends State<_PuntoVivo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: .35, end: 1.0).animate(_c),
        child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
      );
}

class _TarjetaMia extends StatelessWidget {
  const _TarjetaMia({required this.t, required this.onTap});
  final TorneoResumen t;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          width: 250, padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              PelotaDeporte(t.deporte, tam: 18, color: Cy.lima),
              const SizedBox(width: 6),
              Expanded(child: Text(t.soyOrganizador ? 'ORGANIZAS' : 'JUEGAS', style: const TextStyle(color: Cy.lima, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8))),
              Text(nombresEstadoTorneo[t.estado] ?? '', style: const TextStyle(color: Color(0xFF9DB0A3), fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
            const Spacer(),
            Text(t.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: titulo(18, color: Colors.white)),
            const SizedBox(height: 4),
            Text(rangoFechas(t.fechaInicio, t.fechaFin), style: const TextStyle(color: Color(0xFF9DB0A3), fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.onCrear});
  final VoidCallback onCrear;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: Cy.borde)),
        child: Column(children: [
          const Icon(Icons.emoji_events_outlined, size: 48, color: Cy.suave),
          const SizedBox(height: 8),
          Text('Todavía no hay torneos de este deporte', textAlign: TextAlign.center, style: titulo(18)),
          const SizedBox(height: 4),
          const Text('Propón uno a tu complejo favorito: si lo acepta, se abren las inscripciones.', textAlign: TextAlign.center, style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 14),
          BotonPrincipal(texto: 'Organizar un torneo', onTap: onCrear, icono: Icons.add_rounded),
        ]),
      );
}

String rangoFechas(DateTime a, DateTime b) {
  String f(DateTime d) => '${d.day} ${meses[d.month - 1]}';
  return a == b ? '${dias[a.weekday % 7]} ${f(a)}' : '${f(a)} – ${f(b)}';
}


class _TarjetaInvitacion extends StatelessWidget {
  const _TarjetaInvitacion({required this.i, required this.onTap});
  final InvitacionT i;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Cy.tinta, width: 1.4)),
          child: Row(children: [
            Escudo(nombre: i.equipo, color: Cy.hex(i.color), tam: 40),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${i.invitadoPor.split(' ').first} te invita a ${i.equipo}', style: titulo(15)),
              Text('${i.torneo} · ${i.deporte}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cy.suave, fontSize: 12.5)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Cy.lima, borderRadius: BorderRadius.circular(12)),
              child: const Text('Ver', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      );
}
