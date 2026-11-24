import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Dirección de la API. Se puede cambiar al compilar:
///   flutter run --dart-define=API=http://192.168.0.10:5159
/// Sin eso: en web se usa el mismo servidor que entrega la app; el emulador de Android llega a la PC por 10.0.2.2.
String get baseApi {
  const definida = String.fromEnvironment('API');
  if (definida.isNotEmpty) return definida;
  if (kIsWeb) return Uri.base.origin; // la versión web la sirve la misma API
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:5159';
  return 'http://localhost:5159';
}

class ApiError implements Exception {
  ApiError(this.mensaje, [this.status = 0, this.datos]);
  final String mensaje;
  final int status;
  final dynamic datos;
  @override
  String toString() => mensaje;
}

/// Cliente HTTP con el token JWT guardado en el teléfono.
class Api {
  Api._();
  static final Api i = Api._();

  String? _token;
  void Function()? alExpirar;

  Future<void> cargarToken() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString('cy_token');
  }

  Future<void> guardarToken(String? t) async {
    _token = t;
    final p = await SharedPreferences.getInstance();
    if (t == null) {
      await p.remove('cy_token');
    } else {
      await p.setString('cy_token', t);
    }
  }

  bool get tieneToken => _token != null;
  String? get token => _token;

  Map<String, String> get _cabeceras => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Future<dynamic> get(String ruta) => _enviar('GET', ruta);
  Future<dynamic> post(String ruta, [Object? cuerpo]) => _enviar('POST', ruta, cuerpo);
  Future<dynamic> patch(String ruta, [Object? cuerpo]) => _enviar('PATCH', ruta, cuerpo);
  Future<dynamic> put(String ruta, [Object? cuerpo]) => _enviar('PUT', ruta, cuerpo);
  Future<dynamic> delete(String ruta) => _enviar('DELETE', ruta);

  Future<dynamic> _enviar(String metodo, String ruta, [Object? cuerpo]) async {
    final uri = Uri.parse('$baseApi$ruta');
    http.Response r;
    try {
      final req = http.Request(metodo, uri)..headers.addAll(_cabeceras);
      if (cuerpo != null) req.body = jsonEncode(cuerpo);
      r = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 20)));
    } catch (_) {
      throw ApiError('No hay conexión con el servidor. Revisa tu internet.');
    }
    return _leer(r);
  }

  /// Sube una foto (comprobante) y devuelve su URL.
  Future<String> subirImagen(List<int> bytes, String nombre) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseApi/api/archivos'));
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    req.files.add(http.MultipartFile.fromBytes('archivo', bytes, filename: nombre));
    http.Response r;
    try {
      r = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 60)));
    } catch (_) {
      throw ApiError('No se pudo subir la imagen. Revisa tu internet.');
    }
    return (_leer(r) as Map<String, dynamic>)['url'] as String;
  }

  dynamic _leer(http.Response r) {
    final texto = utf8.decode(r.bodyBytes);
    final cuerpo = texto.isEmpty ? null : jsonDecode(texto);
    if (r.statusCode >= 200 && r.statusCode < 300) return cuerpo;
    if (r.statusCode == 401 && _token != null) alExpirar?.call();
    String mensaje = 'Algo salió mal (${r.statusCode}).';
    if (cuerpo is Map) {
      if (cuerpo['mensaje'] is String) {
        mensaje = cuerpo['mensaje'];
      } else if (cuerpo['errors'] is Map) {
        final errores = (cuerpo['errors'] as Map).values.expand((e) => e as List).toList();
        if (errores.isNotEmpty) mensaje = errores.first.toString();
      }
    }
    if (r.statusCode == 401) mensaje = 'Tu sesión terminó. Vuelve a entrar.';
    throw ApiError(mensaje, r.statusCode, cuerpo is Map ? cuerpo['datos'] : null);
  }
}

// ---------------- Hora de Bolivia (UTC-4 fijo, sin horario de verano) ----------------

const _offset = Duration(hours: -4);

/// Pasa un instante a "hora de pared" boliviana (en un DateTime UTC para no mezclar zonas).
DateTime aBolivia(DateTime t) => t.toUtc().add(_offset);

DateTime hoyBolivia() {
  final b = aBolivia(DateTime.now());
  return DateTime.utc(b.year, b.month, b.day);
}

String fechaIso(DateTime d) => '${d.year}-${_dos(d.month)}-${_dos(d.day)}';

/// "2026-11-27T19:00:00-04:00"
String isoBolivia(DateTime dia, int hora) => '${fechaIso(dia)}T${_dos(hora)}:00:00-04:00';

String hhmm(DateTime t) {
  final b = aBolivia(t);
  return '${_dos(b.hour)}:${_dos(b.minute)}';
}

const dias = ['Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb'];
const meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const diasLargos = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];

String fechaLarga(DateTime t) {
  final b = aBolivia(t);
  return '${diasLargos[b.weekday % 7]} ${b.day} de ${meses[b.month - 1]}';
}

String bs(num n) => 'Bs ${n % 1 == 0 ? n.toInt() : n.toStringAsFixed(2)}';

String _dos(int n) => n.toString().padLeft(2, '0');

/// Las imágenes subidas pueden venir como ruta (/subidas/x.png): se completan con el servidor.
String urlArchivo(String u) => u.startsWith('/') ? '$baseApi$u' : u;
