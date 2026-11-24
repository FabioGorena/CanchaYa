import 'package:flutter/foundation.dart';

import 'api.dart';
import 'modelos.dart';
import 'tiempo_real.dart';

/// Quién está usando la app. Las pantallas escuchan los cambios.
class Sesion extends ChangeNotifier {
  Sesion._();
  static final Sesion i = Sesion._();

  Usuario? usuario;
  bool cargando = true;

  /// El dueño o el personal pueden usar la app como cliente para reservar en otros complejos.
  bool modoCliente = false;

  /// Qué experiencia mostrar: 'cliente', 'complejo' (admin y empleado) o 'super'.
  String get modo {
    final r = usuario?.rol;
    if (r == null || r == 'cliente' || modoCliente) return 'cliente';
    return r == 'superadmin' ? 'super' : 'complejo';
  }

  void cambiarModoCliente(bool v) {
    modoCliente = v;
    notifyListeners();
  }

  Future<void> iniciar() async {
    Api.i.alExpirar = salir;
    await Api.i.cargarToken();
    if (Api.i.tieneToken) {
      try {
        usuario = Usuario.json(await Api.i.get('/api/auth/me'));
      } catch (_) {
        await Api.i.guardarToken(null);
      }
    }
    cargando = false;
    notifyListeners();
  }

  Future<void> entrar(String email, String password) async {
    final r = await Api.i.post('/api/auth/login', {'email': email.trim(), 'password': password});
    await _guardar(r);
  }

  Future<void> registrar(String nombre, String email, String password, String? telefono, {bool propietario = false}) async {
    final r = await Api.i.post('/api/auth/register', {
      'nombre': nombre.trim(), 'email': email.trim(), 'password': password, 'esPropietario': propietario,
      if (telefono != null && telefono.isNotEmpty) 'telefono': telefono.trim(),
    });
    await _guardar(r);
  }

  /// Cambia nombre, celular y foto de perfil.
  Future<void> actualizarPerfil({required String nombre, String? telefono, String? fotoUrl}) async {
    usuario = Usuario.json(await Api.i.put('/api/auth/me', {'nombre': nombre.trim(), 'telefono': telefono, 'fotoUrl': fotoUrl}));
    notifyListeners();
  }

  Future<void> refrescar() async {
    usuario = Usuario.json(await Api.i.get('/api/auth/me'));
    notifyListeners();
  }

  Future<void> _guardar(dynamic r) async {
    await Api.i.guardarToken(r['token'] as String);
    usuario = Usuario.json(r['usuario']);
    notifyListeners();
  }

  Future<void> salir() async {
    await TiempoReal.i.cerrar();
    await Api.i.guardarToken(null);
    usuario = null;
    modoCliente = false;
    notifyListeners();
  }
}
