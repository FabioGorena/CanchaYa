import 'package:flutter/material.dart';

import 'pantallas/acceso.dart';
import 'pantallas/inicio.dart';
import 'pantallas/intro.dart';
import 'pantallas/staff/inicio_complejo.dart';
import 'pantallas/staff/inicio_super.dart';
import 'sesion.dart';
import 'tema.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Sesion.i.iniciar();
  runApp(const CanchaYaApp());
}

class CanchaYaApp extends StatefulWidget {
  const CanchaYaApp({super.key});
  @override
  State<CanchaYaApp> createState() => _CanchaYaAppState();
}

class _CanchaYaAppState extends State<CanchaYaApp> {
  // La entrada animada se ve una vez por apertura; mientras tanto la sesión carga por detrás
  bool _intro = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CanchaYa',
      debugShowCheckedModeBanner: false,
      theme: temaCanchaYa(),
      home: ListenableBuilder(
        listenable: Sesion.i,
        builder: (context, _) {
          final s = Sesion.i;
          final Widget pantalla = s.cargando
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : s.usuario == null
                  ? const Acceso()
                  : switch (s.modo) {
                      'complejo' => const InicioComplejo(),
                      'super' => const InicioSuper(),
                      _ => const Inicio(),
                    };
          // Cambio suave entre acceso e inicio (sin saltos)
          return AnimatedSwitcher(duration: Cy.rapido, switchInCurve: Cy.salida, child: KeyedSubtree(key: ValueKey('${s.usuario?.id ?? s.cargando}-${s.modo}'), child: pantalla));
        },
      ),
      builder: (context, hijo) => Stack(children: [
        // La app aparece con un leve acercamiento cuando termina la entrada
        AnimatedScale(scale: _intro ? .96 : 1, duration: const Duration(milliseconds: 420), curve: Cy.salida, child: hijo!),
        IgnorePointer(
          ignoring: !_intro,
          child: AnimatedOpacity(
            opacity: _intro ? 1 : 0, duration: const Duration(milliseconds: 380), curve: Curves.easeOut,
            child: Intro(alTerminar: () { if (_intro) setState(() => _intro = false); }),
          ),
        ),
      ]),
    );
  }
}
