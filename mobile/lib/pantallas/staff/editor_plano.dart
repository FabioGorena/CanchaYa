import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/plano.dart';

/// Pieza editable del plano (cancha o elemento), en metros.
class _Pieza {
  _Pieza({required this.clave, this.canchaId, this.padreId, required this.nombre, required this.tipo, this.superficie,
      required this.x, required this.y, required this.w, required this.h});
  final String clave;          // 'c12' o 'e3'
  final int? canchaId, padreId;
  String nombre;               // nombre de la cancha o texto del elemento
  String tipo;                 // 'cancha' o el tipo de elemento
  final String? superficie;
  double x, y, w, h;
  bool get esCancha => canchaId != null;
}

const _ppm = 8.0;               // píxeles por metro en el lienzo (antes del zoom)
const _margen = 160.0;          // metros libres alrededor de lo dibujado: la pizarra crece sola
double _redondear(double v) => (v * 2).roundToDouble() / 2;    // medio metro

/// Editor del plano desde el celular: una pizarra libre con zoom.
/// Arrastra el fondo para moverte, pellizca para acercar, toca una pieza para elegirla y arrástrala.
class EditorPlano extends StatefulWidget {
  const EditorPlano({super.key, required this.complejoId});
  final int complejoId;
  @override
  State<EditorPlano> createState() => _EditorPlanoState();
}

class _EditorPlanoState extends State<EditorPlano> {
  final _vista = TransformationController();
  List<_Pieza> _piezas = [];
  List<Deporte> _deportes = [];
  String? _sel, _error;
  bool _cambios = false, _guardando = false, _moviendo = false, _cargando = true;
  // Origen del lienzo en metros (esquina superior izquierda de la pizarra)
  double _ox = 0, _oy = 0, _ancho = 400, _alto = 300;
  Size _pantalla = Size.zero;
  int _nuevoId = -1;

  @override
  void initState() { super.initState(); _cargar(); }

  @override
  void dispose() { _vista.dispose(); super.dispose(); }

  Future<void> _cargar() async {
    try {
      final c = ComplejoDetalle.json(await Api.i.get('/api/complejos/${widget.complejoId}'));
      final d = (await Api.i.get('/api/deportes') as List).map((x) => Deporte.json(x)).toList();
      setState(() {
        _deportes = d;
        _piezas = [
          for (final (i, e) in c.elementos.indexed)
            _Pieza(clave: 'e$i', nombre: e.etiqueta ?? (nombresElemento[e.tipo] ?? 'Otro'), tipo: e.tipo, x: e.x, y: e.y, w: e.ancho, h: e.alto),
          for (final k in c.canchas)
            _Pieza(clave: 'c${k.id}', canchaId: k.id, padreId: k.padreId, nombre: k.nombre, tipo: 'cancha', superficie: k.superficie, x: k.x, y: k.y, w: k.ancho, h: k.alto),
        ];
        _cambios = false; _cargando = false;
        _ajustarPizarra(compensar: false);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _encuadrar());
    } on ApiError catch (e) {
      setState(() { _error = e.mensaje; _cargando = false; });
    }
  }

  // ---------------------------------------------------------------- geometría

  ({double x, double y, double w, double h}) get _limites {
    if (_piezas.isEmpty) return (x: 0, y: 0, w: 60, h: 40);
    final x1 = _piezas.map((p) => p.x).reduce(math.min), y1 = _piezas.map((p) => p.y).reduce(math.min);
    final x2 = _piezas.map((p) => p.x + p.w).reduce(math.max), y2 = _piezas.map((p) => p.y + p.h).reduce(math.max);
    return (x: x1, y: y1, w: x2 - x1, h: y2 - y1);
  }

  /// La pizarra siempre deja [_margen] metros libres alrededor de lo dibujado: si algo se acerca al borde, crece.
  /// Si crece por arriba o por la izquierda se corrige la vista para que nada salte en la pantalla.
  void _ajustarPizarra({bool compensar = true}) {
    final l = _limites;
    if (!compensar) {
      _ox = l.x - _margen; _oy = l.y - _margen; _ancho = l.w + _margen * 2; _alto = l.h + _margen * 2;
      return;
    }
    final ox = math.min(_ox, l.x - _margen), oy = math.min(_oy, l.y - _margen);
    final dx = _ox - ox, dy = _oy - oy;
    _ox = ox; _oy = oy;
    _ancho = math.max(_ancho + dx, l.x + l.w + _margen - _ox);
    _alto = math.max(_alto + dy, l.y + l.h + _margen - _oy);
    if (dx != 0 || dy != 0) _vista.value = _vista.value.clone()..translateByDouble(-dx * _ppm, -dy * _ppm, 0, 1);
  }

  /// Encuadra todo lo dibujado en la pantalla.
  void _encuadrar() {
    if (_pantalla == Size.zero) return;
    final l = _limites;
    // Se deja aire arriba para la regla y los botones de zoom
    final s = math.min((_pantalla.width - 72) / (l.w * _ppm), (_pantalla.height - 120) / (l.h * _ppm)).clamp(.15, 4.0);
    final tx = (_pantalla.width - l.w * _ppm * s) / 2 - (l.x - _ox) * _ppm * s;
    final ty = 56 + (_pantalla.height - 56 - l.h * _ppm * s) / 2 - (l.y - _oy) * _ppm * s;
    _vista.value = Matrix4.identity()..translateByDouble(tx, ty, 0, 1)..scaleByDouble(s, s, 1, 1);
  }

  double get _zoom => _vista.value.getMaxScaleOnAxis();

  _Pieza? get _elegida => _piezas.where((p) => p.clave == _sel).firstOrNull;

  List<_Pieza> _hijas(_Pieza p) => p.canchaId == null ? [] : _piezas.where((h) => h.padreId == p.canchaId).expand((h) => [h, ..._hijas(h)]).toList();

  // ---------------------------------------------------------------- arrastre

  Offset? _inicio;
  ({double x, double y, double w, double h})? _original;
  Map<String, Offset> _origenHijas = {};

  /// Se toma la posición donde se apoyó el dedo (no donde arrancó el gesto) para no perder el primer tramo.
  void _apoyar(DragDownDetails d) => _inicio = d.globalPosition;

  void _empezar(_Pieza p, DragStartDetails d) {
    setState(() { _moviendo = true; _sel = p.clave; });
    _inicio ??= d.globalPosition;
    _original = (x: p.x, y: p.y, w: p.w, h: p.h);
    _origenHijas = {for (final h in _hijas(p)) h.clave: Offset(h.x, h.y)};
    HapticFeedback.selectionClick();
  }

  void _mover(_Pieza p, DragUpdateDetails d, {required bool tamano}) {
    final o = _original, i = _inicio;
    if (o == null || i == null) return;
    final m = (d.globalPosition - i) / (_zoom * _ppm);
    setState(() {
      if (tamano) {
        p.w = math.max(1, _redondear(o.w + m.dx));
        p.h = math.max(1, _redondear(o.h + m.dy));
      } else {
        p.x = _redondear(o.x + m.dx);
        p.y = _redondear(o.y + m.dy);
        final dx = p.x - o.x, dy = p.y - o.y;
        for (final h in _piezas.where((h) => _origenHijas.containsKey(h.clave))) {
          h.x = _origenHijas[h.clave]!.dx + dx;
          h.y = _origenHijas[h.clave]!.dy + dy;
        }
      }
      _cambios = true;
    });
  }

  void _soltar() => setState(() { _moviendo = false; _inicio = null; _ajustarPizarra(); });

  // ---------------------------------------------------------------- acciones

  Offset get _centroVista {
    final inv = Matrix4.inverted(_vista.value);
    final c = MatrixUtils.transformPoint(inv, Offset(_pantalla.width / 2, _pantalla.height / 2));
    return Offset(c.dx / _ppm + _ox, c.dy / _ppm + _oy);
  }

  void _agregarElemento(String tipo) {
    final grande = tipo == 'parqueo' || tipo == 'graderia' || tipo == 'area_verde';
    final w = grande ? 16.0 : 6.0, h = grande ? 10.0 : 6.0;
    final c = _centroVista;
    final p = _Pieza(clave: 'n${_nuevoId--}', nombre: nombresElemento[tipo] ?? 'Otro', tipo: tipo, x: _redondear(c.dx - w / 2), y: _redondear(c.dy - h / 2), w: w, h: h);
    setState(() { _piezas.insert(0, p); _sel = p.clave; _cambios = true; _ajustarPizarra(); });
  }

  void _quitar(_Pieza p) => setState(() { _piezas.remove(p); _sel = null; _cambios = true; });

  Future<void> _guardar({bool salir = false}) async {
    setState(() { _guardando = true; _error = null; });
    try {
      await Api.i.put('/api/admin/complejos/${widget.complejoId}/plano', {
        'canchas': [for (final p in _piezas.where((p) => p.esCancha)) {'id': p.canchaId, 'posX': p.x, 'posY': p.y, 'ancho': p.w, 'alto': p.h, 'rotacion': 0}],
        'elementos': [for (final p in _piezas.where((p) => !p.esCancha)) {'tipo': p.tipo, 'etiqueta': p.nombre, 'posX': p.x, 'posY': p.y, 'ancho': p.w, 'alto': p.h, 'rotacion': 0}],
      });
      setState(() => _cambios = false);
      if (mounted) avisar(context, 'Plano guardado. Así lo ven tus clientes.');
      if (salir && mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _nuevaCancha() async {
    final datos = await showModalBottomSheet<(String, int, double, String)>(
      context: context, isScrollControlled: true, showDragHandle: true, backgroundColor: Colors.white,
      builder: (_) => _HojaNuevaCancha(deportes: _deportes),
    );
    if (datos == null) return;
    try {
      if (_cambios) await _guardar();
      final r = await Api.i.post('/api/admin/complejos/${widget.complejoId}/canchas', {
        'nombre': datos.$1, 'padreId': null, 'superficie': datos.$4, 'techada': false, 'iluminacion': true,
        'deportes': [{'deporteId': datos.$2, 'precioBase': datos.$3}],
      });
      await _cargar();
      setState(() => _sel = 'c${r['cancha']['id']}');
      if (mounted) avisar(context, '${datos.$1} creada. Arrástrala a su lugar y guarda.');
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.mensaje, error: true);
    }
  }

  Future<void> _renombrar(_Pieza p) async {
    final t = TextEditingController(text: p.nombre);
    final nuevo = await showDialog<String>(context: context, builder: (_) => AlertDialog(
      title: const Text('Texto del elemento'),
      content: TextField(controller: t, autofocus: true, maxLength: 60),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(context, t.text.trim()), child: const Text('Listo'))],
    ));
    if (nuevo != null && nuevo.isNotEmpty) setState(() { p.nombre = nuevo; _cambios = true; });
  }

  Future<bool> _confirmarSalida() async {
    if (!_cambios) return true;
    final r = await showDialog<String>(context: context, builder: (_) => AlertDialog(
      title: const Text('¿Guardar el plano?'),
      content: const Text('Tienes cambios sin guardar.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, 'salir'), child: const Text('Descartar')),
        FilledButton(onPressed: () => Navigator.pop(context, 'guardar'), child: const Text('Guardar')),
      ],
    ));
    if (r == 'guardar') { await _guardar(); return !_cambios; }
    return r == 'salir';
  }

  // ---------------------------------------------------------------- interfaz

  @override
  Widget build(BuildContext context) {
    final p = _elegida;
    return PopScope(
      canPop: !_cambios,
      onPopInvokedWithResult: (hecho, _) async {
        if (hecho) return;
        if (await _confirmarSalida() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9F6),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF7F9F6),
          title: Text('Plano del complejo', style: titulo(20)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: AnimatedSwitcher(
                duration: Cy.rapido,
                child: FilledButton(
                  key: ValueKey(_cambios),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: _cambios && !_guardando ? _guardar : null,
                  child: Text(_guardando ? 'Guardando…' : _cambios ? 'Guardar' : 'Guardado'),
                ),
              ),
            ),
          ],
        ),
        body: _cargando
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Aviso(_error!)),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    _pantalla = Size(c.maxWidth, c.maxHeight);
                    return Stack(children: [
                      Positioned.fill(
                        child: InteractiveViewer(
                          transformationController: _vista,
                          constrained: false,
                          boundaryMargin: const EdgeInsets.all(double.infinity),
                          minScale: .1, maxScale: 5,
                          panEnabled: !_moviendo, scaleEnabled: !_moviendo,
                          onInteractionUpdate: (_) => setState(() {}),   // la escala de la regla
                          child: GestureDetector(
                            onTap: () => setState(() => _sel = null),
                            child: SizedBox(
                              width: _ancho * _ppm, height: _alto * _ppm,
                              child: CustomPaint(
                                painter: _Cuadricula(_ox, _oy),
                                child: Stack(children: [
                                  for (final x in _orden()) _pieza(x),
                                  // La cancha grande queda tapada por sus mitades: su etiqueta va encima para poder elegirla
                                  for (final m in _piezas.where((m) => m.esCancha && _piezas.any((h) => h.padreId == m.canchaId)))
                                    _chipMadre(m),
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Zoom y encuadre
                      Positioned(
                        right: 12, top: 12,
                        child: _Controles(children: [
                          _boton(Icons.add, 'Acercar', () => _zoomPor(1.3)),
                          _boton(Icons.remove, 'Alejar', () => _zoomPor(1 / 1.3)),
                          _boton(Icons.center_focus_strong_rounded, 'Encuadrar', _encuadrar),
                        ]),
                      ),
                      Positioned(left: 12, top: 12, child: _Regla(zoom: _zoom)),
                    ]);
                  }),
                ),
                _Barra(
                  pieza: p,
                  onCancha: _nuevaCancha,
                  onElemento: (t) => _agregarElemento(t),
                  onQuitar: p == null || p.esCancha ? null : () => _quitar(p),
                  onRenombrar: p == null || p.esCancha ? null : () => _renombrar(p),
                  onListo: () => setState(() => _sel = null),
                ),
              ]),
      ),
    );
  }

  /// Elementos abajo, canchas grandes después y sus divisiones encima; la elegida siempre arriba.
  List<_Pieza> _orden() {
    int peso(_Pieza p) => p.clave == _sel ? 3 : !p.esCancha ? 0 : p.padreId == null ? 1 : 2;
    return [..._piezas]..sort((a, b) => peso(a) - peso(b));
  }

  void _zoomPor(double f) {
    final c = Offset(_pantalla.width / 2, _pantalla.height / 2);
    final s = (_zoom * f).clamp(.1, 5.0) / _zoom;
    setState(() => _vista.value = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(s, s, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1)
      ..multiply(_vista.value));
  }

  Widget _boton(IconData i, String t, VoidCallback f) => IconButton(tooltip: t, onPressed: f, icon: Icon(i, size: 20), visualDensity: VisualDensity.compact);

  Widget _chipMadre(_Pieza m) {
    final elegida = m.clave == _sel;
    return Positioned(
      key: ValueKey('chip-${m.clave}'),
      left: (m.x + m.w - _ox) * _ppm - 8, top: (m.y + m.h - _oy) * _ppm - 8,
      child: FractionalTranslation(
        translation: const Offset(-1, -1),
        child: GestureDetector(
          onTap: () { HapticFeedback.selectionClick(); setState(() => _sel = m.clave); },
          onPanDown: elegida ? _apoyar : null,
          onPanStart: elegida ? (d) => _empezar(m, d) : null,
          onPanUpdate: elegida ? (d) => _mover(m, d, tamano: false) : null,
          onPanEnd: elegida ? (_) => _soltar() : null,
          child: AnimatedContainer(
            duration: Cy.rapido, curve: Cy.salida,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: elegida ? Cy.azul : Cy.tinta.withValues(alpha: .88), borderRadius: BorderRadius.circular(99),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(elegida ? Icons.open_with_rounded : Icons.crop_free_rounded, color: Colors.white, size: 13),
              const SizedBox(width: 5),
              Text('${m.nombre} completa', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pieza(_Pieza p) {
    final elegida = p.clave == _sel;
    final color = p.esCancha ? (Cy.superficie[p.superficie] ?? Cy.verde) : const Color(0xFFEEF2EE);
    final hija = p.padreId != null;
    return Positioned(
      key: ValueKey(p.clave),
      left: (p.x - _ox) * _ppm, top: (p.y - _oy) * _ppm, width: p.w * _ppm, height: p.h * _ppm,
      child: GestureDetector(
        onTap: () { HapticFeedback.selectionClick(); setState(() => _sel = p.clave); },
        // Solo la pieza elegida se arrastra; las demás dejan mover la pizarra
        onPanDown: elegida ? _apoyar : null,
        onPanStart: elegida ? (d) => _empezar(p, d) : null,
        onPanUpdate: elegida ? (d) => _mover(p, d, tamano: false) : null,
        onPanEnd: elegida ? (_) => _soltar() : null,
        onPanCancel: elegida ? () => _inicio = null : null,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160), curve: Cy.salida,
              decoration: BoxDecoration(
                color: hija ? color.withValues(alpha: .85) : color,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: elegida ? Cy.azul : p.esCancha ? Colors.white.withValues(alpha: .75) : const Color(0xFFC5D0C8), width: elegida ? 3 : 1.5),
                boxShadow: elegida && _moviendo ? const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 8))] : null,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: p.esCancha ? Alignment.topLeft : Alignment.center,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: p.esCancha
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(color: Cy.tinta.withValues(alpha: .78), borderRadius: BorderRadius.circular(6)),
                          child: Text(p.nombre, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        )
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(iconosElemento[p.tipo] ?? Icons.place_rounded, size: 18, color: Cy.suave),
                          Text(p.nombre, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Cy.suave)),
                        ]),
                ),
              ),
            ),
          ),
          if (elegida)
            Positioned(
              right: -14, bottom: -14,
              child: GestureDetector(
                onPanDown: _apoyar,
                onPanStart: (d) => _empezar(p, d),
                onPanUpdate: (d) => _mover(p, d, tamano: true),
                onPanEnd: (_) => _soltar(),
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Cy.azul, width: 2.5),
                      boxShadow: const [BoxShadow(color: Color(0x30000000), blurRadius: 6)]),
                  child: const Icon(Icons.open_in_full_rounded, size: 14, color: Cy.azul),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Cuadrícula de la pizarra: línea fina cada 1 m (solo con zoom), marcada cada 5 m y fuerte cada 25 m.
class _Cuadricula extends CustomPainter {
  _Cuadricula(this.ox, this.oy);
  final double ox, oy;
  @override
  void paint(Canvas c, Size s) {
    final fina = Paint()..color = const Color(0xFFE4EAE3)..strokeWidth = 1;
    final fuerte = Paint()..color = const Color(0xFFD3DCD2)..strokeWidth = 1.4;
    final x0 = (ox / 5).ceil() * 5.0, y0 = (oy / 5).ceil() * 5.0;
    for (var x = x0; (x - ox) * _ppm <= s.width; x += 5) {
      final px = (x - ox) * _ppm;
      c.drawLine(Offset(px, 0), Offset(px, s.height), x % 25 == 0 ? fuerte : fina);
    }
    for (var y = y0; (y - oy) * _ppm <= s.height; y += 5) {
      final py = (y - oy) * _ppm;
      c.drawLine(Offset(0, py), Offset(s.width, py), y % 25 == 0 ? fuerte : fina);
    }
  }
  @override
  bool shouldRepaint(_Cuadricula o) => o.ox != ox || o.oy != oy;
}

/// Regla que dice cuánto mide un cuadro a este zoom.
class _Regla extends StatelessWidget {
  const _Regla({required this.zoom});
  final double zoom;
  @override
  Widget build(BuildContext context) {
    final px = 5 * _ppm * zoom;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .92), borderRadius: BorderRadius.circular(10), border: Border.all(color: Cy.borde)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: px.clamp(6, 90), height: 6, decoration: const BoxDecoration(border: Border(left: BorderSide(color: Cy.suave, width: 1.5), right: BorderSide(color: Cy.suave, width: 1.5), bottom: BorderSide(color: Cy.suave, width: 1.5)))),
        const SizedBox(width: 6),
        const Text('5 m', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Cy.suave)),
      ]),
    );
  }
}

class _Controles extends StatelessWidget {
  const _Controles({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(14), border: Border.all(color: Cy.borde),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))]),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      );
}

/// Barra inferior: agregar piezas, o los datos de la pieza elegida.
class _Barra extends StatelessWidget {
  const _Barra({required this.pieza, required this.onCancha, required this.onElemento, this.onQuitar, this.onRenombrar, required this.onListo});
  final _Pieza? pieza;
  final VoidCallback onCancha, onListo;
  final ValueChanged<String> onElemento;
  final VoidCallback? onQuitar, onRenombrar;

  @override
  Widget build(BuildContext context) {
    final p = pieza;
    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Cy.borde)), boxShadow: [BoxShadow(color: Color(0x12000000), blurRadius: 16, offset: Offset(0, -4))]),
      child: SafeArea(
        top: false,
        child: AnimatedSize(
          duration: Cy.rapido, curve: Cy.salida,
          child: AnimatedSwitcher(
            duration: Cy.rapido,
            transitionBuilder: (h, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .15), end: Offset.zero).animate(a), child: h)),
            child: p == null
                ? Padding(
                    key: const ValueKey('agregar'),
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                      const Text('Toca una pieza para moverla · arrastra el fondo para recorrer · pellizca para acercar', style: TextStyle(fontSize: 12, color: Cy.suave)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 74,
                        child: ListView(scrollDirection: Axis.horizontal, children: [
                          _Ficha(icono: Icons.add_box_rounded, texto: 'Cancha', destacada: true, onTap: onCancha),
                          for (final t in nombresElemento.keys)
                            _Ficha(icono: iconosElemento[t] ?? Icons.place_rounded, texto: nombresElemento[t]!, onTap: () => onElemento(t)),
                        ]),
                      ),
                    ]),
                  )
                : Padding(
                    key: ValueKey(p.clave),
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(p.esCancha ? 'Cancha' : 'Elemento', style: const TextStyle(fontSize: 11, color: Cy.azul, fontWeight: FontWeight.w800, letterSpacing: .4)),
                        Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text('${_m(p.w)} × ${_m(p.h)} m', style: const TextStyle(color: Cy.suave, fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
                      ])),
                      if (onRenombrar != null) IconButton(tooltip: 'Cambiar texto', onPressed: onRenombrar, icon: const Icon(Icons.edit_rounded)),
                      if (onQuitar != null) IconButton(tooltip: 'Quitar', onPressed: onQuitar, icon: const Icon(Icons.delete_outline_rounded, color: Cy.rojo)),
                      const SizedBox(width: 4),
                      FilledButton.tonal(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: onListo, child: const Text('Listo')),
                    ]),
                  ),
          ),
        ),
      ),
    );
  }

  static String _m(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

class _Ficha extends StatelessWidget {
  const _Ficha({required this.icono, required this.texto, required this.onTap, this.destacada = false});
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  final bool destacada;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Presionable(
          onTap: onTap,
          child: Container(
            width: 76,
            decoration: BoxDecoration(
              color: destacada ? Cy.verde : const Color(0xFFF7F9F6),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: destacada ? Cy.verde : Cy.borde),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icono, color: destacada ? Colors.white : Cy.suave),
              const SizedBox(height: 4),
              Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: destacada ? Colors.white : Cy.tinta)),
            ]),
          ),
        ),
      );
}

const _superficies = {
  'cesped_sintetico': 'Césped sintético', 'cesped_natural': 'Césped natural', 'parquet': 'Parquet',
  'cemento': 'Cemento', 'arcilla': 'Arcilla', 'arena': 'Arena', 'goma': 'Goma',
};

class _HojaNuevaCancha extends StatefulWidget {
  const _HojaNuevaCancha({required this.deportes});
  final List<Deporte> deportes;
  @override
  State<_HojaNuevaCancha> createState() => _HojaNuevaCanchaState();
}

class _HojaNuevaCanchaState extends State<_HojaNuevaCancha> {
  final _nombre = TextEditingController();
  final _precio = TextEditingController(text: '150');
  late int _dep = widget.deportes.firstOrNull?.id ?? 0;
  String _sup = 'cesped_sintetico';
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Nueva cancha', style: titulo(24)),
          const SizedBox(height: 4),
          const Text('Los horarios y tarifas se completan después en "Canchas y precios".', style: TextStyle(color: Cy.suave)),
          const SizedBox(height: 16),
          TextField(controller: _nombre, autofocus: true, decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Cancha 4')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: DropdownButtonFormField<int>(
              initialValue: _dep, decoration: const InputDecoration(labelText: 'Deporte'),
              items: [for (final d in widget.deportes) DropdownMenuItem(value: d.id, child: Text(d.nombre))],
              onChanged: (v) => setState(() => _dep = v ?? _dep),
            )),
            const SizedBox(width: 10),
            SizedBox(width: 110, child: TextField(controller: _precio, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bs / hora'))),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _sup, decoration: const InputDecoration(labelText: 'Superficie'),
            items: [for (final e in _superficies.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _sup = v ?? _sup),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (_nombre.text.trim().length < 2) return;
              Navigator.pop(context, (_nombre.text.trim(), _dep, double.tryParse(_precio.text) ?? 0, _sup));
            },
            child: const Text('Crear y ubicar'),
          ),
        ]),
      );
}
