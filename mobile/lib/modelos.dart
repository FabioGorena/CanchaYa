// Modelos con los mismos campos que los DTO de la API (camelCase).

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
DateTime? _t(dynamic v) => v == null ? null : DateTime.parse(v as String);

class Usuario {
  Usuario(this.id, this.nombre, this.email, this.rol, this.inasistencias, this.telefono, this.fotoUrl);
  final int id;
  final String nombre, email, rol;
  final int inasistencias;
  final String? telefono, fotoUrl;
  String get iniciales => nombre.trim().split(RegExp(r'\s+')).take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
  factory Usuario.json(Map<String, dynamic> j) =>
      Usuario(j['id'], j['nombre'], j['email'], j['rol'], j['inasistencias'] ?? 0, j['telefono'], j['fotoUrl']);
}

class Deporte {
  Deporte(this.id, this.nombre, this.icono, this.color);
  final int id;
  final String nombre, icono, color;
  factory Deporte.json(Map<String, dynamic> j) => Deporte(j['id'], j['nombre'], j['icono'], j['color']);
}

class ComplejoResumen {
  ComplejoResumen(this.id, this.nombre, this.direccion, this.lat, this.lng, this.precioDesde, this.distanciaKm, this.deportes,
      this.fotoUrl, this.calificacion, this.resenas);
  final int id;
  final String nombre, direccion;
  final double lat, lng;
  final double? precioDesde, distanciaKm, calificacion;
  final List<Deporte> deportes;
  final String? fotoUrl;
  final int resenas;
  factory ComplejoResumen.json(Map<String, dynamic> j) => ComplejoResumen(
        j['id'], j['nombre'], j['direccion'], _d(j['latitud']), _d(j['longitud']),
        (j['precioDesde'] as num?)?.toDouble(), (j['distanciaKm'] as num?)?.toDouble(),
        (j['deportes'] as List).map((d) => Deporte.json(d)).toList(),
        j['fotoUrl'], (j['calificacion'] as num?)?.toDouble(), j['resenas'] ?? 0,
      );
}

class Resena {
  Resena(this.usuario, this.fotoUsuario, this.puntuacion, this.comentario, this.fecha, this.cancha);
  final String usuario, cancha;
  final String? fotoUsuario, comentario;
  final int puntuacion;
  final DateTime fecha;
  factory Resena.json(Map<String, dynamic> j) =>
      Resena(j['usuario'], j['fotoUsuario'], j['puntuacion'], j['comentario'], _t(j['fecha'])!, j['cancha']);
}

class CanchaDeporte {
  CanchaDeporte(this.deporteId, this.deporte, this.color, this.precioBase);
  final int deporteId;
  final String deporte, color;
  final double precioBase;
  factory CanchaDeporte.json(Map<String, dynamic> j) => CanchaDeporte(j['deporteId'], j['deporte'], j['color'], _d(j['precioBase']));
}

/// Algo que se dibuja en el plano: cancha (reservable) o elemento (entrada, baños...).
abstract class Caja {
  double get x;
  double get y;
  double get ancho;
  double get alto;
}

class Cancha implements Caja {
  Cancha(this.id, this.padreId, this.nombre, this.superficie, this.techada, this.iluminacion, this.x, this.y, this.ancho, this.alto, this.deportes);
  final int id;
  final int? padreId;
  final String nombre, superficie;
  final bool techada, iluminacion;
  @override
  final double x, y, ancho, alto;
  final List<CanchaDeporte> deportes;
  factory Cancha.json(Map<String, dynamic> j) => Cancha(
        j['id'], j['padreId'], j['nombre'], j['superficie'], j['techada'], j['iluminacion'],
        _d(j['posX']), _d(j['posY']), _d(j['ancho']), _d(j['alto']),
        (j['deportes'] as List).map((d) => CanchaDeporte.json(d)).toList(),
      );
}

class ElementoPlano implements Caja {
  ElementoPlano(this.tipo, this.etiqueta, this.x, this.y, this.ancho, this.alto);
  final String tipo;
  final String? etiqueta;
  @override
  final double x, y, ancho, alto;
  factory ElementoPlano.json(Map<String, dynamic> j) =>
      ElementoPlano(j['tipo'], j['etiqueta'], _d(j['posX']), _d(j['posY']), _d(j['ancho']), _d(j['alto']));
}

/// Rectángulo que envuelve todo lo dibujado en el plano (en metros).
({double x, double y, double w, double h}) limitesPlano(Iterable<Caja> cajas) {
  if (cajas.isEmpty) return (x: 0, y: 0, w: 60, h: 36);
  var x1 = double.infinity, y1 = double.infinity, x2 = -double.infinity, y2 = -double.infinity;
  for (final c in cajas) {
    if (c.x < x1) x1 = c.x;
    if (c.y < y1) y1 = c.y;
    if (c.x + c.ancho > x2) x2 = c.x + c.ancho;
    if (c.y + c.alto > y2) y2 = c.y + c.alto;
  }
  return (x: x1, y: y1, w: x2 - x1, h: y2 - y1);
}

class ComplejoDetalle {
  ComplejoDetalle(this.id, this.nombre, this.descripcion, this.direccion, this.lat, this.lng, this.telefono,
      this.horasLimiteCancelacion, this.porcentajeAdelanto, this.qrPagoUrl, this.canchas, this.elementos,
      this.fotoUrl, this.calificacion, this.numResenas, this.resenas, [this.horarios = const {}]);
  final int id;
  final String nombre, direccion;
  final String? descripcion, telefono, qrPagoUrl, fotoUrl;
  final double lat, lng;
  final double? calificacion;
  final int horasLimiteCancelacion, porcentajeAdelanto, numResenas;
  final List<Cancha> canchas;
  final List<ElementoPlano> elementos;
  final List<Resena> resenas;
  /// Día de la semana (0 = domingo) → (hora en que abre, hora en que cierra; 24 = medianoche).
  final Map<int, (int, int)> horarios;
  factory ComplejoDetalle.json(Map<String, dynamic> j) => ComplejoDetalle(
        j['id'], j['nombre'], j['descripcion'], j['direccion'], _d(j['latitud']), _d(j['longitud']), j['telefono'],
        j['horasLimiteCancelacion'], j['porcentajeAdelanto'], j['qrPagoUrl'],
        (j['canchas'] as List).map((c) => Cancha.json(c)).toList(),
        ((j['elementos'] as List?) ?? []).map((e) => ElementoPlano.json(e)).toList(),
        j['fotoUrl'], (j['calificacion'] as num?)?.toDouble(), j['numResenas'] ?? 0,
        ((j['resenas'] as List?) ?? []).map((r) => Resena.json(r)).toList(),
        {
          for (final h in (j['horarios'] as List?) ?? const [])
            (h['diaSemana'] as num).toInt(): _rangoHoras(h['apertura'] as String, h['cierre'] as String),
        },
      );

  static (int, int) _rangoHoras(String abre, String cierra) {
    final a = int.parse(abre.substring(0, 2));
    var c = int.parse(cierra.substring(0, 2));
    if (c <= a) c += 24; // cierra a medianoche o después
    return (a, c.clamp(a + 1, 24));
  }
}

class Bloque {
  Bloque(this.hora, this.inicio, this.fin, this.estado, this.precio);
  final String hora, estado;
  final DateTime inicio, fin;
  final double precio;
  bool get libre => estado == 'libre';
  factory Bloque.json(Map<String, dynamic> j) => Bloque(j['hora'], _t(j['inicio'])!, _t(j['fin'])!, j['estado'], _d(j['precio']));
}

class Disponibilidad {
  Disponibilidad(this.abierto, this.apertura, this.cierre, this.bloques);
  final bool abierto;
  final String? apertura, cierre;
  final List<Bloque> bloques;
  factory Disponibilidad.json(Map<String, dynamic> j) =>
      Disponibilidad(j['abierto'], j['apertura'], j['cierre'], (j['bloques'] as List).map((b) => Bloque.json(b)).toList());
}

class Pago {
  Pago(this.tipo, this.monto, this.estado);
  final String tipo, estado;
  final double monto;
  factory Pago.json(Map<String, dynamic> j) => Pago(j['tipo'], _d(j['monto']), j['estado']);
}

class Reserva {
  Reserva(this.id, this.codigo, this.estado, this.complejoId, this.complejo, this.cancha, this.deporte, this.inicio, this.fin,
      this.total, this.adelanto, this.expiraEn, this.checkinEn, this.pagos,
      this.direccion, this.lat, this.lng, this.telefonoComplejo, this.puedeCalificar, this.miPuntuacion);
  final int id, complejoId;
  final String codigo, estado, complejo, cancha, deporte;
  final DateTime inicio, fin;
  final DateTime? expiraEn, checkinEn;
  final double total, adelanto;
  final List<Pago> pagos;
  final String direccion;
  final double lat, lng;
  final String? telefonoComplejo;
  final bool puedeCalificar;
  final int? miPuntuacion;

  bool get activa => estado == 'Pendiente' || estado == 'Confirmada';
  bool get comprobanteEnviado => pagos.any((p) => p.tipo == 'adelanto' && p.estado == 'pendiente');
  Pago? get rechazado => pagos.where((p) => p.tipo == 'adelanto' && p.estado == 'rechazado').lastOrNull;

  factory Reserva.json(Map<String, dynamic> j) => Reserva(
        j['id'], j['codigo'], j['estado'], j['complejoId'], j['complejo'], j['cancha'], j['deporte'],
        _t(j['inicio'])!, _t(j['fin'])!, _d(j['total']), _d(j['adelanto']), _t(j['expiraEn']), _t(j['checkinEn']),
        (j['pagos'] as List).map((p) => Pago.json(p)).toList(),
        j['direccion'] ?? '', _d(j['latitud']), _d(j['longitud']), j['telefonoComplejo'],
        j['puedeCalificar'] ?? false, j['miPuntuacion'],
      );
}

class Notificacion {
  Notificacion(this.titulo, this.mensaje, this.leida, this.fecha);
  final String titulo, mensaje;
  final bool leida;
  final DateTime fecha;
  factory Notificacion.json(Map<String, dynamic> j) => Notificacion(j['titulo'], j['mensaje'], j['leida'], _t(j['fecha'])!);
}

// ---------------- Personal del complejo ----------------

class ComplejoPersonal {
  ComplejoPersonal(this.id, this.nombre, this.estado);
  final int id;
  final String nombre, estado;
  factory ComplejoPersonal.json(Map<String, dynamic> j) => ComplejoPersonal(j['id'], j['nombre'], j['estado']);
}

/// Reserva vista por el personal (trae el nombre del cliente y la cancha).
class ReservaStaff {
  ReservaStaff(this.r, this.cliente, this.canchaId, this.origen);
  final Reserva r;
  final String cliente, origen;
  final int canchaId;
  factory ReservaStaff.json(Map<String, dynamic> j) => ReservaStaff(Reserva.json(j), j['cliente'], j['canchaId'], j['origen']);
}

class PagoPendiente {
  PagoPendiente(this.pagoId, this.tipo, this.monto, this.comprobanteUrl, this.reserva);
  final int pagoId;
  final String tipo;
  final double monto;
  final String? comprobanteUrl;
  final ReservaStaff reserva;
  factory PagoPendiente.json(Map<String, dynamic> j) =>
      PagoPendiente(j['pagoId'], j['tipo'], _d(j['monto']), j['comprobanteUrl'], ReservaStaff.json(j['reserva']));
}

class Liquidacion {
  Liquidacion(this.id, this.complejo, this.desde, this.hasta, this.reservas, this.total, this.estado, this.venceEn, this.vencida, this.comprobanteUrl);
  final int id, reservas;
  final String complejo, desde, hasta, estado, venceEn;
  final double total;
  final bool vencida;
  final String? comprobanteUrl;
  factory Liquidacion.json(Map<String, dynamic> j) => Liquidacion(j['id'], j['complejo'], j['desde'], j['hasta'], j['reservas'],
      _d(j['total']), j['estado'], j['venceEn'], j['vencida'], j['comprobanteUrl']);
}

class CuentaComplejo {
  CuentaComplejo(this.porcentaje, this.porLiquidar, this.reservasPorLiquidar, this.adeudado, this.tieneVencidas, this.qrPlataforma, this.liquidaciones);
  final double porcentaje, porLiquidar, adeudado;
  final int reservasPorLiquidar;
  final bool tieneVencidas;
  final String? qrPlataforma;
  final List<Liquidacion> liquidaciones;
  factory CuentaComplejo.json(Map<String, dynamic> j) => CuentaComplejo(_d(j['porcentaje']), _d(j['porLiquidar']), j['reservasPorLiquidar'],
      _d(j['adeudado']), j['tieneVencidas'], j['qrPlataforma'], (j['liquidaciones'] as List).map((l) => Liquidacion.json(l)).toList());
}
