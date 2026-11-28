import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api.dart';
import '../../modelos.dart';
import '../../modelos_torneo.dart';
import '../../sesion.dart';
import '../../tema.dart';
import '../../widgets/celebracion.dart';
import '../../widgets/comunes.dart';
import '../../widgets/desglose.dart';
import 'elegir_canchas.dart';
import 'torneos.dart' show rangoFechas;

/// Crear (si eres del complejo) o proponer (si eres jugador) un torneo, en 4 pasos.
/// Devuelve el id del torneo creado.
class CrearTorneo extends StatefulWidget {
  const CrearTorneo({super.key, this.complejoId});
  final int? complejoId;
  @override
  State<CrearTorneo> createState() => _CrearTorneoState();
}

class _CrearTorneoState extends State<CrearTorneo> {
  final _pagina = PageController();
  int _paso = 0;
  bool _enviando = false;
  String? _error;

  List<Deporte> _deportes = [];
  List<ComplejoResumen> _complejos = [];
  Set<int> _mios = {};

  // Datos del torneo
  int? _deporte;
  final _nombre = TextEditingController();
  String _formato = 'eliminacion';
  int _cupo = 8, _min = 4, _jMin = 5, _jMax = 10;
  int? _complejo;
  late DateTime _inicio = hoyBolivia().add(const Duration(days: 7));
  late DateTime _fin = _inicio;
  int _diasCierre = 1; // cierran las inscripciones N días antes del inicio
  // Horario que se aparta: días de la semana (bits 1=dom … 64=sáb), horas y canchas
  int _dias = 127;
  RangeValues _horas = const RangeValues(9, 13);
  int _canchasN = 1;
  Set<int> _canchas = {};

  /// Días de la semana que caen entre las fechas (para no ofrecer los que no existen)
  Set<int> get _diasPosibles => {for (var d = _inicio; !d.isAfter(_fin) && d.difference(_inicio).inDays < 7; d = d.add(const Duration(days: 1))) d.weekday % 7};
  int get _mascara => _diasPosibles.fold(0, (m, i) => _dias & (1 << i) != 0 ? m | (1 << i) : m);
  int get _diasDeJuego {
    var n = 0;
    for (var d = _inicio; !d.isAfter(_fin); d = d.add(const Duration(days: 1))) { if (_mascara & (1 << (d.weekday % 7)) != 0) n++; }
    return n;
  }
  final _precio = TextEditingController(text: '0');
  final _fondo = TextEditingController(text: '0');
  final _ganancia = TextEditingController(text: '0');

  double _num(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
  double get _precioV => _num(_precio);
  double get _fondoV => _num(_fondo);
  double get _gananciaV => _soyStaff ? 0 : _num(_ganancia);
  final _premio = TextEditingController();
  final _descripcion = TextEditingController();
  bool _publico = true;

  bool get _soyStaff => _complejo != null && _mios.contains(_complejo);

  @override
  void initState() {
    super.initState();
    _complejo = widget.complejoId;
    _nombre.addListener(() => setState(() {}));
    for (final c in [_precio, _fondo, _ganancia]) { c.addListener(() => setState(() {})); }
    Api.i.get('/api/deportes').then((d) => setState(() => _deportes = (d as List).map((x) => Deporte.json(x)).toList())).catchError((_) {});
    Api.i.get('/api/complejos').then((d) => setState(() => _complejos = (d as List).map((x) => ComplejoResumen.json(x)).toList())).catchError((_) {});
    if (Sesion.i.usuario?.rol != 'cliente') {
      Api.i.get('/api/admin/mis-complejos').then((d) => setState(() => _mios = (d as List).map((x) => ComplejoPersonal.json(x).id).toSet())).catchError((_) {});
    }
  }

  Deporte? get _dep => _deportes.where((d) => d.id == _deporte).firstOrNull;

  void _elegirDeporte(Deporte d) {
    final n = d.nombre.toLowerCase();
    // Jugadores por equipo sugeridos según el deporte
    final (a, b) = n.contains('11') ? (11, 18) : n.contains('7') ? (7, 12) : n.contains('futsal') || n.contains('5') ? (5, 10)
        : n.contains('basq') ? (5, 10) : n.contains('vol') ? (6, 10) : n.contains('tenis') || n.contains('pádel') || n.contains('padel') ? (2, 2) : (5, 10);
    setState(() { _deporte = d.id; _canchas = {}; _jMin = a; _jMax = b; if (_complejo != null && !_complejos.any((c) => c.id == _complejo && c.deportes.any((x) => x.id == d.id))) _complejo = null; });
  }

  String? get _faltante => switch (_paso) {
        0 => _deporte == null ? 'Elige el deporte' : _nombre.text.trim().length < 4 ? 'Ponle un nombre (mínimo 4 letras)' : null,
        1 => _formato == 'grupos' && _min < 6 ? 'Grupos y eliminación necesita al menos 6 equipos' : null,
        2 => _complejo == null ? 'Elige el complejo'
            : _mascara == 0 ? 'Elige al menos un día de juego'
            : _soyStaff && _canchas.length != _canchasN ? 'Elige $_canchasN ${_canchasN == 1 ? 'cancha' : 'canchas'} libres para apartar'
            : null,
        3 => _gananciaV > _precioV * .2 ? 'Tu ganancia puede ser como mucho el 20 % de la inscripción (${bs(_precioV * .2)})'
            : _fondoV + _gananciaV > _precioV ? 'El premio y tu ganancia no pueden sumar más que la inscripción'
            : null,
        _ => null,
      };

  void _seguir() {
    FocusScope.of(context).unfocus();
    if (_faltante != null) { setState(() => _error = _faltante); return; }
    setState(() => _error = null);
    if (_paso == 3) { _enviar(); return; }
    setState(() => _paso++);
    _pagina.animateToPage(_paso, duration: const Duration(milliseconds: 360), curve: Cy.salida);
  }

  void _atras() {
    if (_paso == 0) { Navigator.pop(context); return; }
    setState(() { _paso--; _error = null; });
    _pagina.animateToPage(_paso, duration: const Duration(milliseconds: 360), curve: Cy.salida);
  }

  Future<void> _enviar() async {
    setState(() { _enviando = true; _error = null; });
    final cierre = DateTime(_inicio.year, _inicio.month, _inicio.day).subtract(Duration(days: _diasCierre));
    final cierreIso = _diasCierre == 0 ? '${fechaIso(_inicio)}T08:00:00-04:00' : '${fechaIso(cierre)}T23:59:00-04:00';
    try {
      final r = TorneoDetalle.json(await Api.i.post('/api/torneos', {
        'complejoId': _complejo, 'deporteId': _deporte, 'nombre': _nombre.text.trim(),
        'descripcion': _descripcion.text.trim().isEmpty ? null : _descripcion.text.trim(),
        'formato': _formato, 'publico': _publico, 'cupoEquipos': _cupo, 'minEquipos': _min,
        'jugadoresMin': _jMin, 'jugadoresMax': _jMax,
        'precioInscripcion': _precioV, 'fondoPremio': _precioV > 0 ? _fondoV : 0, 'gananciaOrganizador': _precioV > 0 ? _gananciaV : 0,
        'premio': _premio.text.trim().isEmpty ? null : _premio.text.trim(),
        'fechaInicio': fechaIso(_inicio), 'fechaFin': fechaIso(_fin), 'cierreInscripciones': cierreIso,
        'diasSemana': _mascara == (_diasPosibles.fold<int>(0, (m, i) => m | (1 << i))) ? 0 : _mascara,
        'horaInicio': '${_horas.start.round().toString().padLeft(2, '0')}:00', 'horaFin': '${_horas.end.round().toString().padLeft(2, '0')}:00',
        'canchasNecesarias': _canchasN, if (_soyStaff) 'canchaIds': _canchas.toList(),
      }));
      if (!mounted) return;
      celebrar(context);
      avisar(context, r.r.estado == 'solicitado' ? 'Propuesta enviada. Te avisamos cuando el complejo responda.' : '¡Torneo publicado! Ya se pueden inscribir equipos.');
      Navigator.pop(context, r.r.id);
    } on ApiError catch (e) {
      setState(() { _error = e.mensaje; _enviando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    const titulos = ['El torneo', 'Formato', 'Dónde y cuándo', 'Últimos detalles'];
    return PopScope(
      canPop: _paso == 0,
      onPopInvokedWithResult: (hecho, _) { if (!hecho) _atras(); },
      child: Scaffold(
        backgroundColor: Cy.fondo,
        appBar: AppBar(
          leading: IconButton(icon: Icon(_paso == 0 ? Icons.close_rounded : Icons.arrow_back_rounded), onPressed: _atras),
          title: Text(Sesion.i.usuario?.rol == 'cliente' ? 'Organizar torneo' : 'Crear torneo'),
        ),
        body: Ancho(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(child: AnimatedContainer(
                      duration: const Duration(milliseconds: 360), curve: Cy.salida,
                      height: 5, margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                      decoration: BoxDecoration(color: i <= _paso ? Cy.tinta : Cy.borde, borderRadius: BorderRadius.circular(9)),
                    )),
                ]),
                const SizedBox(height: 14),
                Text('PASO ${_paso + 1} DE 4', style: const TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w800, color: Cy.suave)),
                AnimatedSwitcher(
                  duration: Cy.rapido,
                  child: Text(titulos[_paso], key: ValueKey(_paso), style: titulo(30)),
                ),
              ]),
            ),
            Expanded(
              child: PageView(
                controller: _pagina, physics: const NeverScrollableScrollPhysics(),
                children: [_paso1(), _paso2(), _paso3(), _paso4()].map((w) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), child: w)).toList(),
              ),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Temblor(clave: _error!, child: Aviso(_error!))),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: BotonPrincipal(
                  texto: _paso < 3 ? 'Siguiente' : _soyStaff ? 'Publicar torneo' : 'Enviar solicitud',
                  detalle: _paso == 3 && !_soyStaff ? 'El complejo la revisa' : null,
                  icono: _paso < 3 ? Icons.arrow_forward_rounded : _soyStaff ? Icons.campaign_rounded : Icons.send_rounded,
                  cargando: _enviando, onTap: _seguir,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ paso 1: deporte y nombre
  Widget _paso1() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Etiqueta('DEPORTE'),
        if (_deportes.isEmpty) const LinearProgressIndicator() else GridView.count(
          crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .95,
          children: [
            for (final (i, d) in _deportes.indexed)
              Aparecer(
                retraso: Duration(milliseconds: 30 * i),
                child: Presionable(
                  onTap: () { HapticFeedback.selectionClick(); _elegirDeporte(d); },
                  child: AnimatedContainer(
                    duration: Cy.rapido, curve: Cy.salida,
                    decoration: BoxDecoration(
                      color: _deporte == d.id ? Cy.tinta : Colors.white, borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _deporte == d.id ? Cy.tinta : Cy.borde),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      AnimatedScale(
                        scale: _deporte == d.id ? 1.15 : 1, duration: Cy.rapido, curve: Curves.easeOutBack,
                        child: PelotaDeporte(d.nombre, tam: 30, color: _deporte == d.id ? Cy.lima : Cy.tinta),
                      ),
                      const SizedBox(height: 8),
                      Text(d.nombre, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: _deporte == d.id ? Colors.white : Cy.tinta)),
                    ]),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 22),
        const _Etiqueta('NOMBRE DEL TORNEO'),
        TextField(controller: _nombre, maxLength: 80, textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(helperText: 'Obligatorio · mínimo 4 letras. Es lo que verán los jugadores.')),
      ]);

  // ------------------------------------------------------------ paso 2: formato, cupo y jugadores
  Widget _paso2() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Etiqueta('FORMATO'),
        const Text('Cómo se decide quién gana. Toca uno para ver cómo funciona.', style: TextStyle(color: Cy.suave, fontSize: 13)),
        const SizedBox(height: 10),
        for (final (v, icono, ideal) in const [
          ('eliminacion', Icons.account_tree_rounded, 'Ideal para 1 o 2 días'),
          ('liga', Icons.format_list_numbered_rounded, 'Ideal para varias semanas'),
          ('grupos', Icons.grid_view_rounded, 'Ideal con 6 equipos o más'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Presionable(
              onTap: () => setState(() { _formato = v; if (v == 'grupos' && _min < 6) { _min = 6; if (_cupo < 8) _cupo = 8; } }),
              child: AnimatedContainer(
                duration: Cy.rapido, padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _formato == v ? Cy.tinta : Colors.white, borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _formato == v ? Cy.tinta : Cy.borde),
                ),
                child: Row(children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(color: _formato == v ? Cy.lima : Cy.fondo, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icono, color: Cy.tinta),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(nombresFormato[v]!, style: titulo(16, color: _formato == v ? Colors.white : Cy.tinta)),
                    const SizedBox(height: 2),
                    Text(explicacionFormato[v]!.corta, style: TextStyle(fontSize: 12.5, height: 1.3, color: _formato == v ? const Color(0xFFB9CEC0) : Cy.suave)),
                    const SizedBox(height: 4),
                    Text(ideal, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _formato == v ? Cy.lima : Cy.verde)),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 260), curve: Cy.salida, alignment: Alignment.topCenter,
                      child: _formato != v ? const SizedBox(width: double.infinity) : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final (i, paso) in explicacionFormato[v]!.pasos.indexed)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('${i + 1}. $paso', style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.3)),
                            ),
                        ]),
                      ),
                    ),
                  ])),
                  AnimatedOpacity(opacity: _formato == v ? 1 : 0, duration: Cy.rapido, child: const Icon(Icons.check_circle_rounded, color: Cy.lima)),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 10),
        _Contador(etiqueta: 'Cupo de equipos', detalle: 'Los que pasen el cupo quedan en lista de espera', valor: _cupo, min: 3, max: 32,
            onCambio: (v) => setState(() { _cupo = v; if (_min > v) _min = v; })),
        _Contador(etiqueta: 'Mínimo para jugarse', detalle: 'Si no se llega al cierre, se cancela solo y avisamos a todos', valor: _min, min: _formato == 'grupos' ? 6 : 3, max: _cupo,
            onCambio: (v) => setState(() => _min = v)),
        _Contador(etiqueta: 'Jugadores mínimos por equipo', valor: _jMin, min: 1, max: 30, onCambio: (v) => setState(() { _jMin = v; if (_jMax < v) _jMax = v; })),
        _Contador(etiqueta: 'Jugadores máximos (con suplentes)', valor: _jMax, min: _jMin, max: 30, onCambio: (v) => setState(() => _jMax = v)),
      ]);

  // ------------------------------------------------------------ paso 3: complejo y fechas
  Widget _paso3() {
    final lista = _complejos.where((c) => _deporte == null || c.deportes.any((d) => d.id == _deporte)).toList()
      ..sort((a, b) => (_mios.contains(b.id) ? 1 : 0) - (_mios.contains(a.id) ? 1 : 0));
    final hoy = hoyBolivia();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _Etiqueta('COMPLEJO'),
      if (_complejos.isEmpty) const LinearProgressIndicator()
      else if (lista.isEmpty) const Aviso('Ningún complejo tiene canchas de ese deporte todavía.', tipo: 'gris')
      else for (final c in lista)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Presionable(
            onTap: () => setState(() { _complejo = c.id; _canchas = {}; }),
            child: AnimatedContainer(
              duration: Cy.rapido, padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _complejo == c.id ? Cy.tinta : Cy.borde, width: _complejo == c.id ? 2 : 1)),
              child: Row(children: [
                ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(width: 56, height: 56, child: FotoComplejo(url: c.fotoUrl, deporte: _dep?.nombre))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.nombre, style: titulo(15)),
                  Text(c.direccion, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cy.suave, fontSize: 12.5)),
                  if (_mios.contains(c.id)) const Text('Tu complejo · se publica al instante', style: TextStyle(color: Cy.verde, fontSize: 12, fontWeight: FontWeight.w700)),
                ])),
                Icon(_complejo == c.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: _complejo == c.id ? Cy.tinta : Cy.borde),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 14),
      const _Etiqueta('FECHAS'),
      Row(children: [
        Expanded(child: _Fecha(etiqueta: 'Empieza', valor: _inicio, onTap: () async {
          final d = await showDatePicker(context: context, initialDate: _inicio, firstDate: hoy, lastDate: hoy.add(const Duration(days: 180)));
          if (d != null) setState(() { _inicio = d; if (_fin.isBefore(d)) _fin = d; _canchas = {}; });
        })),
        const SizedBox(width: 10),
        Expanded(child: _Fecha(etiqueta: 'Termina', valor: _fin, onTap: () async {
          final d = await showDatePicker(context: context, initialDate: _fin, firstDate: _inicio, lastDate: _inicio.add(const Duration(days: 120)));
          if (d != null) setState(() { _fin = d; _canchas = {}; });
        })),
      ]),
      const SizedBox(height: 18),
      const _Etiqueta('DÍAS DE JUEGO'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final i in const [1, 2, 3, 4, 5, 6, 0])
          if (_diasPosibles.contains(i))
            FichaCy(
              texto: diasCortos[i], elegida: _dias & (1 << i) != 0,
              onTap: () => setState(() { _dias ^= 1 << i; _canchas = {}; }),
            ),
      ]),
      const SizedBox(height: 18),
      Row(children: [
        const Expanded(child: _Etiqueta('HORARIO DE CADA DÍA')),
        Text('${_horas.start.round().toString().padLeft(2, '0')}:00 – ${_horas.end.round().toString().padLeft(2, '0')}:00',
            style: titulo(16)),
      ]),
      RangeSlider(
        values: _horas, min: 7, max: 23, divisions: 16,
        onChanged: (v) { if (v.end - v.start >= 1) setState(() => _horas = v); },
        onChangeEnd: (_) => setState(() => _canchas = {}),
      ),
      _Contador(etiqueta: 'Canchas a la vez', detalle: 'Más canchas = más partidos al mismo tiempo', valor: _canchasN, min: 1, max: 6,
          onCambio: (v) => setState(() { _canchasN = v; _canchas = {}; })),
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          const Icon(Icons.lock_clock_rounded, color: Cy.lima, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(
            'Se apartan $_diasDeJuego ${_diasDeJuego == 1 ? 'día' : 'días'} × ${(_horas.end - _horas.start).round()} h en $_canchasN ${_canchasN == 1 ? 'cancha' : 'canchas'}. '
            'Nadie podrá reservarlas en ese horario.',
            style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3),
          )),
        ]),
      ),
      if (_complejo != null && _deporte != null && _mascara != 0) ...[
        _Etiqueta(_soyStaff ? 'CANCHAS A APARTAR' : 'DISPONIBILIDAD'),
        ElegirCanchas(
          complejoId: _complejo!, deporteId: _deporte!, desde: _inicio, hasta: _fin, dias: _mascara,
          horaInicio: _horas.start.round(), horaFin: _horas.end.round(), necesarias: _canchasN,
          elegidas: _canchas, onCambio: (v) => setState(() => _canchas = v), soloMirar: !_soyStaff,
        ),
        const SizedBox(height: 16),
      ],
      const _Etiqueta('CIERRE DE INSCRIPCIONES'),
      Segmentado<int>(
        opciones: const [(0, 'El mismo día'), (1, '1 día antes'), (3, '3 días antes')],
        valor: _diasCierre,
        habilitada: (v) => !DateTime(_inicio.year, _inicio.month, _inicio.day).subtract(Duration(days: v)).isBefore(hoy),
        onCambio: (v) => setState(() => _diasCierre = v),
      ),
    ]);
  }

  // ------------------------------------------------------------ paso 4: precio, premio, descripción y resumen
  Widget _paso4() {
    final c = _complejos.where((x) => x.id == _complejo).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _precio, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Inscripción por equipo', prefixText: 'Bs ', helperText: 'Cada equipo la paga al QR del complejo · 0 = gratis')),
      AnimatedSize(
        duration: const Duration(milliseconds: 260), curve: Cy.salida, alignment: Alignment.topCenter,
        child: _precioV <= 0 ? const SizedBox(width: double.infinity) : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: TextField(controller: _fondo, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Para el premio', prefixText: 'Bs ', helperText: 'Por equipo'))),
              if (!_soyStaff) ...[
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _ganancia, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Tu ganancia', prefixText: 'Bs ', helperText: 'Máx. ${bs(_precioV * .2)} (20 %)'))),
              ],
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Cy.borde)),
              child: BarraDesglose(
                d: Desglose.json({'precio': _precioV, 'canchas': (_precioV - _fondoV - _gananciaV).clamp(0, _precioV), 'premio': _fondoV, 'organizador': _gananciaV}),
                encabezado: 'Así se reparte cada inscripción',
              ),
            ),
            if (!_soyStaff && _gananciaV > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Con 8 equipos ganarías ${bs(_gananciaV * 8)}. Te lo paga el complejo cuando termine el torneo.', style: const TextStyle(color: Cy.suave, fontSize: 12.5)),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      TextField(controller: _premio, maxLength: 120, decoration: const InputDecoration(labelText: 'Premio (opcional)', hintText: 'Bs 1.000 + trofeo y medallas', prefixIcon: Icon(Icons.emoji_events_outlined))),
      const SizedBox(height: 4),
      TextField(controller: _descripcion, maxLength: 1500, minLines: 3, maxLines: 6,
          decoration: const InputDecoration(labelText: 'Reglas y descripción (opcional)', hintText: 'Partidos de 2 tiempos de 20 min. Se juega con tarjetas. Traer pechera...')),
      SwitchListTile(
        contentPadding: EdgeInsets.zero, value: _publico, onChanged: (v) => setState(() => _publico = v),
        title: const Text('Torneo abierto', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(_publico ? 'Cualquiera lo ve en la app y puede inscribir su equipo.' : 'Privado: solo entran los que tengan el enlace o un código.'),
      ),
      const SizedBox(height: 10),
      // Resumen tipo "boleto"
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Cy.tinta, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (_dep != null) PelotaDeporte(_dep!.nombre, tam: 18, color: Cy.lima),
            const SizedBox(width: 6),
            Text((_dep?.nombre ?? '').toUpperCase(), style: const TextStyle(color: Cy.lima, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8)),
          ]),
          const SizedBox(height: 6),
          Text(_nombre.text.isEmpty ? 'Tu torneo' : _nombre.text, style: titulo(24, color: Colors.white)),
          const SizedBox(height: 14),
          for (final (k, v) in [
            ('Formato', nombresFormato[_formato] ?? ''),
            ('Equipos', '$_min a $_cupo · $_jMin–$_jMax jugadores'),
            ('Dónde', c?.nombre ?? '—'),
            ('Cuándo', rangoFechas(_inicio, _fin)),
            ('Horario', '${textoDias(_mascara == (_diasPosibles.fold<int>(0, (m, i) => m | (1 << i))) ? 0 : _mascara)} · ${_horas.start.round()}:00–${_horas.end.round()}:00'),
            ('Inscripción', _precioV <= 0 ? 'Gratis' : '${bs(_precioV)} por equipo'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                SizedBox(width: 80, child: Text(k, style: const TextStyle(color: Color(0xFF9DB0A3), fontSize: 13))),
                Expanded(child: Text(v, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
              ]),
            ),
          if (!_soyStaff) ...[
            const SizedBox(height: 8),
            const Text('Le llega como solicitud al complejo. Cuando la acepte, se abren las inscripciones y tú quedas como organizador.',
                style: TextStyle(color: Color(0xFFB9CEC0), fontSize: 12.5, height: 1.35)),
          ],
        ]),
      ),
    ]);
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t, style: const TextStyle(fontSize: 11, letterSpacing: .9, fontWeight: FontWeight.w800, color: Cy.suave)),
      );
}

class _Contador extends StatelessWidget {
  const _Contador({required this.etiqueta, this.detalle, required this.valor, required this.min, required this.max, required this.onCambio});
  final String etiqueta;
  final String? detalle;
  final int valor, min, max;
  final ValueChanged<int> onCambio;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Cy.borde)),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(etiqueta, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (detalle != null) Text(detalle!, style: const TextStyle(color: Cy.suave, fontSize: 12)),
          ])),
          IconButton(onPressed: valor > min ? () { HapticFeedback.selectionClick(); onCambio(valor - 1); } : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
          SizedBox(
            width: 34,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (h, a) => ScaleTransition(scale: Tween(begin: .7, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: h)),
              child: Text('$valor', key: ValueKey(valor), textAlign: TextAlign.center, style: titulo(20)),
            ),
          ),
          IconButton(onPressed: valor < max ? () { HapticFeedback.selectionClick(); onCambio(valor + 1); } : null, icon: const Icon(Icons.add_circle_rounded)),
        ]),
      );
}

class _Fecha extends StatelessWidget {
  const _Fecha({required this.etiqueta, required this.valor, required this.onTap});
  final String etiqueta;
  final DateTime valor;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Presionable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Cy.borde)),
          child: Row(children: [
            const Icon(Icons.event_rounded, size: 20),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(etiqueta.toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: .7, fontWeight: FontWeight.w800, color: Cy.suave)),
              Text('${dias[valor.weekday % 7]} ${valor.day} ${meses[valor.month - 1]}', style: titulo(16)),
            ]),
          ]),
        ),
      );
}
