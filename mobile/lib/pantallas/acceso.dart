import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../sesion.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import '../widgets/marca.dart';

class Acceso extends StatefulWidget {
  const Acceso({super.key});
  @override
  State<Acceso> createState() => _AccesoState();
}

class _AccesoState extends State<Acceso> {
  bool _registro = false;
  bool _ocupado = false;
  bool _verClave = false;
  bool _propietario = false;
  String? _error;
  int _intentoFallido = 0;
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _email = TextEditingController();
  final _clave = TextEditingController();
  final _telefono = TextEditingController();

  @override
  void dispose() {
    for (final c in [_nombre, _email, _clave, _telefono]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_form.currentState!.validate()) { setState(() => _intentoFallido++); return; }
    setState(() { _ocupado = true; _error = null; });
    try {
      if (_registro) {
        await Sesion.i.registrar(_nombre.text, _email.text, _clave.text, _telefono.text, propietario: _propietario);
      } else {
        await Sesion.i.entrar(_email.text, _clave.text);
      }
    } on ApiError catch (e) {
      setState(() { _error = e.mensaje; _intentoFallido++; });
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.of(context).size.height;
    return Scaffold(
      backgroundColor: Cy.noche,
      body: Stack(children: [
        // Collage de canchas arriba, se desliza despacio (decorativo)
        Positioned(top: 0, left: 0, right: 0, height: alto * .52, child: const _Collage()),
        Positioned(
          top: 0, left: 0, right: 0, height: alto * .52,
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [Cy.noche.withValues(alpha: .6), Cy.noche.withValues(alpha: .1), Cy.noche], stops: const [0, .42, 1]))),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(height: alto * .14),
                  Row(children: [
                    const LogoAnimado(tam: 42, retraso: Duration(milliseconds: 120)),
                    const SizedBox(width: 12),
                    Aparecer(retraso: const Duration(milliseconds: 260), child: const Wordmark(tam: 30)),
                  ]),
                  const SizedBox(height: 14),
                  Aparecer(
                    retraso: const Duration(milliseconds: 340),
                    child: AnimatedSwitcher(
                      duration: Cy.rapido,
                      layoutBuilder: (actual, previos) => Stack(alignment: Alignment.topLeft, children: [...previos, ?actual]),
                      child: _registro
                          ? Text('Crea tu cuenta y juega hoy', key: const ValueKey('r'), style: titulo(32, color: Colors.white))
                          : const _TituloDeporte(key: ValueKey('e')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Aparecer(
                    retraso: Duration(milliseconds: 420),
                    child: Text('Mira qué cancha está libre, reserva y paga el adelanto con QR.', style: TextStyle(color: Color(0xFFB9CEC0), fontSize: 15, height: 1.35)),
                  ),
                  const SizedBox(height: 22),
                  Aparecer(
                    retraso: const Duration(milliseconds: 500),
                    child: Temblor(
                      clave: _intentoFallido == 0 ? null : _intentoFallido,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 40, offset: Offset(0, 16))]),
                        child: _formulario(),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _formulario() {
    Widget entra(int i, Widget hijo) => Aparecer(key: ValueKey('$_registro-$i'), retraso: Duration(milliseconds: 40 * i), child: hijo);
    return Form(
      key: _form,
      child: AnimatedSize(
        duration: Cy.rapido,
        curve: Cy.salida,
        alignment: Alignment.topCenter,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Pestanas(registro: _registro, onCambio: (v) => setState(() { _registro = v; _error = null; })),
          const SizedBox(height: 16),
          if (_registro) ...[
            entra(0, TextFormField(
              controller: _nombre, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nombre y apellido', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().length < 3 ? 'Escribe tu nombre' : null,
            )),
            const SizedBox(height: 12),
          ],
          entra(1, TextFormField(
            controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Correo', prefixIcon: Icon(Icons.alternate_email)),
            validator: (v) => (v ?? '').contains('@') ? null : 'Escribe un correo válido',
          )),
          const SizedBox(height: 12),
          entra(2, TextFormField(
            controller: _clave, obscureText: !_verClave,
            decoration: InputDecoration(
              labelText: 'Contraseña', prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: AnimatedSwitcher(duration: Cy.rapido, child: Icon(_verClave ? Icons.visibility_off : Icons.visibility, key: ValueKey(_verClave))),
                onPressed: () => setState(() => _verClave = !_verClave), tooltip: 'Mostrar contraseña'),
            ),
            validator: (v) => _registro && (v ?? '').length < 8 ? 'Mínimo 8 caracteres' : (v ?? '').isEmpty ? 'Escribe tu contraseña' : null,
            onFieldSubmitted: (_) => _enviar(),
          )),
          if (_registro) ...[
            const SizedBox(height: 12),
            entra(3, TextFormField(controller: _telefono, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Celular (opcional)', prefixIcon: Icon(Icons.phone_outlined)))),
            const SizedBox(height: 8),
            entra(4, _Interruptor(
              valor: _propietario,
              onCambio: (v) => setState(() => _propietario = v),
              titulo: 'Tengo un complejo deportivo',
              texto: 'Publica tus canchas y recibe reservas',
            )),
          ],
          AnimatedSwitcher(
            duration: Cy.rapido,
            child: _error == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 12), child: Aviso(_error!, icono: Icons.error_outline)),
          ),
          const SizedBox(height: 16),
          BotonPrincipal(
            texto: _registro ? 'Crear cuenta' : 'Entrar',
            detalle: _registro ? (_propietario ? 'Como dueño de complejo' : 'Gratis, en 20 segundos') : null,
            cargando: _ocupado, onTap: _enviar,
          ),
          const SizedBox(height: 12),
          const Text('Prueba: cliente@canchaya.bo · admin@canchaya.bo · CanchaYa123', textAlign: TextAlign.center, style: TextStyle(color: Cy.suave, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Pestañas con un indicador que se desliza entre "Entrar" y "Crear cuenta".
class _Pestanas extends StatelessWidget {
  const _Pestanas({required this.registro, required this.onCambio});
  final bool registro;
  final ValueChanged<bool> onCambio;
  @override
  Widget build(BuildContext context) => Container(
        height: 46,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Cy.fondo, borderRadius: BorderRadius.circular(14)),
        child: Stack(children: [
          AnimatedAlign(
            alignment: registro ? Alignment.centerRight : Alignment.centerLeft,
            duration: const Duration(milliseconds: 260), curve: Cy.salida,
            child: FractionallySizedBox(
              widthFactor: .5, heightFactor: 1,
              child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11),
                  boxShadow: const [BoxShadow(color: Color(0x16000000), blurRadius: 8, offset: Offset(0, 2))])),
            ),
          ),
          Row(children: [
            for (final (i, t) in ['Entrar', 'Crear cuenta'].indexed)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onCambio(i == 1),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: Cy.rapido,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: (registro ? 1 : 0) == i ? Cy.tinta : Cy.suave),
                      child: Text(t),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      );
}

class _Interruptor extends StatelessWidget {
  const _Interruptor({required this.valor, required this.onCambio, required this.titulo, required this.texto});
  final bool valor;
  final ValueChanged<bool> onCambio;
  final String titulo, texto;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Cy.rapido, curve: Cy.salida,
        decoration: BoxDecoration(color: valor ? Cy.verdeClaro : Cy.fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: valor ? Cy.verde : Cy.borde)),
        child: SwitchListTile(
          value: valor, onChanged: onCambio,
          dense: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          secondary: Icon(Icons.storefront_rounded, color: valor ? Cy.verde : Cy.suave),
          title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(texto),
        ),
      );
}

const _deportesTitulo = ['fútbol', 'básquet', 'vóley', 'tenis', 'futsal', 'pádel'];

/// "Reserva tu cancha de ___" con el deporte que va rotando.
class _TituloDeporte extends StatefulWidget {
  const _TituloDeporte({super.key});
  @override
  State<_TituloDeporte> createState() => _TituloDeporteState();
}

class _TituloDeporteState extends State<_TituloDeporte> {
  int _i = 0;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 2200), (_) { if (mounted) setState(() => _i = (_i + 1) % _deportesTitulo.length); });
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final estilo = titulo(34, color: Colors.white);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Reserva tu cancha de', style: estilo),
      ClipRect(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Cy.salida, switchOutCurve: Curves.easeIn,
          layoutBuilder: (actual, previos) => Stack(alignment: Alignment.centerLeft, children: [...previos, ?actual]),
          transitionBuilder: (hijo, a) {
            final entrando = hijo.key == ValueKey(_i);
            final desde = entrando ? const Offset(0, .7) : const Offset(0, -.7);
            return FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: desde, end: Offset.zero).animate(a), child: hijo));
          },
          child: Text('${_deportesTitulo[_i]}.', key: ValueKey(_i), style: titulo(34, color: Cy.lima)),
        ),
      ),
    ]);
  }
}

const _fotos = [('futbol', 'Fútbol'), ('basquet', 'Básquet'), ('tenis', 'Tenis'), ('voley', 'Vóley'), ('futsal', 'Futsal'), ('padel', 'Pádel')];

/// Tres columnas de canchas vistas desde arriba que se deslizan muy despacio en sentidos alternos.
class _Collage extends StatefulWidget {
  const _Collage();
  @override
  State<_Collage> createState() => _CollageState();
}

class _CollageState extends State<_Collage> with TickerProviderStateMixin {
  late final _deriva = AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat(reverse: true);

  @override
  void dispose() { _deriva.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final quieto = MediaQuery.of(context).disableAnimations;
    // Se dibuja más grande que su espacio (girado y ampliado) y se recorta. Las medidas son fijas, nunca infinitas.
    return ClipRect(
      child: LayoutBuilder(builder: (context, caja) {
        final ancho = caja.maxWidth * 1.3, alto = caja.maxHeight * 1.8;
        return OverflowBox(
          minWidth: ancho, maxWidth: ancho, minHeight: alto, maxHeight: alto,
          child: Transform.rotate(
            angle: -0.1,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var c = 0; c < 3; c++)
                Expanded(
                  child: AnimatedBuilder(
                    animation: _deriva,
                    builder: (_, hijo) {
                      final t = Curves.easeInOut.transform(_deriva.value);
                      final dy = quieto ? 0.0 : (c.isEven ? -t : t - 1) * 120 - c * 50;
                      return Transform.translate(offset: Offset(0, dy), child: hijo);
                    },
                    // La columna puede ser más alta que el espacio: se deja crecer y se recorta arriba
                    child: OverflowBox(
                      alignment: Alignment.topCenter, maxHeight: double.infinity,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (var k = 0; k < 5; k++)
                          _Foto(i: (c + k * 3) % _fotos.length, retraso: Duration(milliseconds: 60 * (c + k))),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        );
      }),
    );
  }
}

class _Foto extends StatelessWidget {
  const _Foto({required this.i, required this.retraso});
  final int i;
  final Duration retraso;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(6),
        child: Aparecer(
          retraso: retraso,
          child: AspectRatio(
            aspectRatio: 3 / 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(fit: StackFit.expand, children: [
                Image.asset('assets/fotos/${_fotos[i].$1}.jpg', fit: BoxFit.cover),
                Positioned(
                  left: 8, bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Cy.tinta.withValues(alpha: .6), borderRadius: BorderRadius.circular(99)),
                    child: Text(_fotos[i].$2, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}
