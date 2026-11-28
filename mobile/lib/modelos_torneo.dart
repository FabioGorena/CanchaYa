// Modelos de torneos (lo que devuelve /api/torneos).

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
DateTime? _t(dynamic v) => v == null ? null : DateTime.parse(v as String);

const nombresFormato = {'eliminacion': 'Eliminación directa', 'liga': 'Liga', 'grupos': 'Grupos y eliminación'};

/// Explicación sin jerga, para quien nunca organizó un torneo.
const explicacionFormato = {
  'eliminacion': (
    corta: 'El que pierde queda fuera. Los ganadores siguen hasta la final.',
    pasos: [
      'Se sortean los cruces: cada equipo juega contra otro.',
      'El que gana pasa a la siguiente ronda; el que pierde, se despide.',
      'Si empatan, se define por penales (o el desempate de ese deporte).',
      'Los dos últimos que quedan juegan la final.',
    ],
  ),
  'liga': (
    corta: 'Todos juegan contra todos. Gana el que suma más puntos.',
    pasos: [
      'Cada equipo juega una vez contra cada uno de los demás.',
      'Ganar da 3 puntos, empatar 1 y perder 0.',
      'La tabla de posiciones ordena a los equipos por puntos.',
      'Al final, el primero de la tabla es el campeón.',
    ],
  ),
  'grupos': (
    corta: 'Primero en grupos chicos; los mejores pasan a eliminación.',
    pasos: [
      'Se reparten los equipos en grupos (A, B…) de 3 o 4.',
      'Dentro de su grupo, todos juegan contra todos y suman puntos.',
      'Los 2 primeros de cada grupo pasan a la fase de eliminación.',
      'Desde ahí, el que pierde queda fuera, hasta la final. Como un mundial.',
    ],
  ),
};
const nombresEstadoTorneo = {
  'solicitado': 'Esperando al complejo', 'rechazado': 'No aceptado', 'inscripciones': 'Inscripciones abiertas',
  'en_curso': 'En juego', 'finalizado': 'Finalizado', 'cancelado': 'Cancelado',
};

class TorneoResumen {
  TorneoResumen.json(Map<String, dynamic> j)
      : id = j['id'], nombre = j['nombre'], deporteId = j['deporteId'], deporte = j['deporte'], formato = j['formato'],
        estado = j['estado'], publico = j['publico'] ?? true, complejoId = j['complejoId'], complejo = j['complejo'],
        complejoFoto = j['complejoFoto'], organizador = j['organizador'],
        fechaInicio = DateTime.parse(j['fechaInicio']), fechaFin = DateTime.parse(j['fechaFin']),
        cierre = _t(j['cierreInscripciones'])!, cupo = j['cupo'], inscritos = j['inscritos'], enEspera = j['enEspera'] ?? 0,
        precio = _d(j['precioInscripcion']), premio = j['premio'], campeon = j['campeon'], miEquipoId = j['miEquipoId'],
        soyOrganizador = j['soyOrganizador'] ?? false;
  final int id, deporteId, complejoId, cupo, inscritos, enEspera;
  final String nombre, deporte, formato, estado, complejo, organizador;
  final String? complejoFoto, premio, campeon;
  final bool publico, soyOrganizador;
  final DateTime fechaInicio, fechaFin, cierre;
  final double precio;
  final int? miEquipoId;
  bool get abierto => estado == 'inscripciones' && cierre.isAfter(DateTime.now());
  bool get lleno => inscritos >= cupo;
}

class MiembroT {
  MiembroT.json(Map<String, dynamic> j) : usuarioId = j['usuarioId'], nombre = j['nombre'], fotoUrl = j['fotoUrl'], esCapitan = j['esCapitan'] ?? false;
  final int usuarioId;
  final String nombre;
  final String? fotoUrl;
  final bool esCapitan;
}

class EquipoT {
  EquipoT.json(Map<String, dynamic> j)
      : id = j['id'], nombre = j['nombre'], color = j['color'], estado = j['estado'], grupo = (j['grupo'] as String?)?.trim(),
        capitanId = j['capitanId'], capitan = j['capitan'], codigo = (j['codigo'] as String?)?.trim(),
        miembros = (j['miembros'] as List).map((m) => MiembroT.json(m)).toList(),
        pagoEstado = j['pagoEstado'], pagoVence = _t(j['pagoVence']), comprobanteUrl = j['comprobanteUrl'], motivoPago = j['motivoPago'];
  final int id, capitanId;
  final String nombre, color, estado, capitan;
  final String? grupo, codigo;
  final List<MiembroT> miembros;
  /// null (gratis o en espera) · pendiente · revision · pagado · reembolso · reembolsado
  final String? pagoEstado, comprobanteUrl, motivoPago;
  final DateTime? pagoVence;

  bool get pagado => pagoEstado == null || pagoEstado == 'pagado';
}

/// Cómo se reparte cada inscripción (todo lo paga el equipo al complejo).
class Desglose {
  Desglose.json(Map<String, dynamic>? j)
      : precio = _d(j?['precio']), canchas = _d(j?['canchas']), premio = _d(j?['premio']), organizador = _d(j?['organizador']);
  final double precio, canchas, premio, organizador;
}

/// La caja del torneo (para el complejo y el organizador).
class Caja {
  Caja.json(Map<String, dynamic> j)
      : pagados = j['pagados'], enRevision = j['enRevision'], pendientes = j['pendientes'], reembolsos = j['reembolsos'],
        recaudado = _d(j['recaudado']), paraPremio = _d(j['paraPremio']), paraOrganizador = _d(j['paraOrganizador']),
        organizadorPagadoEn = _t(j['organizadorPagadoEn']), organizadorRecibidoEn = _t(j['organizadorRecibidoEn']);
  final int pagados, enRevision, pendientes, reembolsos;
  final double recaudado, paraPremio, paraOrganizador;
  final DateTime? organizadorPagadoEn, organizadorRecibidoEn;
}

class PartidoT {
  PartidoT.json(Map<String, dynamic> j)
      : id = j['id'], fase = j['fase'], grupo = j['grupo'], ronda = j['ronda'], orden = j['orden'],
        localId = j['localId'], local = j['local'], colorLocal = j['colorLocal'],
        visitaId = j['visitaId'], visita = j['visita'], colorVisita = j['colorVisita'],
        golesLocal = j['golesLocal'], golesVisita = j['golesVisita'], penalesLocal = j['penalesLocal'], penalesVisita = j['penalesVisita'],
        ganadorId = j['ganadorId'], estado = j['estado'], canchaId = j['canchaId'], cancha = j['cancha'],
        inicio = _t(j['inicio']), fin = _t(j['fin']), siguienteId = j['siguienteId'];
  final int id, ronda, orden;
  final String fase, estado;
  final String? grupo, local, visita, colorLocal, colorVisita, cancha;
  final int? localId, visitaId, golesLocal, golesVisita, penalesLocal, penalesVisita, ganadorId, canchaId, siguienteId;
  final DateTime? inicio, fin;
  bool get jugado => estado != 'pendiente';
  bool get listo => localId != null && visitaId != null;
  /// Pasó directo por no tener rival
  bool get bye => estado == 'walkover' && (localId == null || visitaId == null);
}

class FilaTabla {
  FilaTabla.json(Map<String, dynamic> j)
      : grupo = j['grupo'], posicion = j['posicion'], equipoId = j['equipoId'], equipo = j['equipo'], color = j['color'],
        pj = j['pj'], pg = j['pg'], pe = j['pe'], pp = j['pp'], gf = j['gf'], gc = j['gc'], dg = j['dg'], pts = j['pts'];
  final String? grupo;
  final int posicion, equipoId, pj, pg, pe, pp, gf, gc, dg, pts;
  final String equipo, color;
}

class TorneoDetalle {
  TorneoDetalle.json(Map<String, dynamic> j)
      : r = TorneoResumen.json(j['resumen']), descripcion = j['descripcion'], minEquipos = j['minEquipos'],
        jugadoresMin = j['jugadoresMin'], jugadoresMax = j['jugadoresMax'], motivoRechazo = j['motivoRechazo'],
        puedoGestionar = j['puedoGestionar'] ?? false, puedoProgramar = j['puedoProgramar'] ?? false,
        direccion = j['direccion'], lat = _d(j['latitud']), lng = _d(j['longitud']), telefono = j['telefonoComplejo'],
        miEquipo = j['miEquipo'] == null ? null : EquipoT.json(j['miEquipo']),
        equipos = (j['equipos'] as List).map((e) => EquipoT.json(e)).toList(),
        partidos = (j['partidos'] as List).map((p) => PartidoT.json(p)).toList(),
        tabla = (j['tabla'] as List).map((f) => FilaTabla.json(f)).toList(),
        invitaciones = ((j['misInvitaciones'] as List?) ?? []).map((i) => InvitacionT.json(i)).toList(),
        invitadosPendientes = ((j['invitadosPendientes'] as List?) ?? []).cast<String>(),
        desglose = Desglose.json(j['desglose']), qrPago = j['qrPago'],
        caja = j['caja'] == null ? null : Caja.json(j['caja']), organizadorEsComplejo = j['organizadorEsComplejo'] ?? true,
        horario = HorarioT.json(j['horario']);
  final TorneoResumen r;
  final String? descripcion, motivoRechazo, telefono;
  final int minEquipos, jugadoresMin, jugadoresMax;
  final bool puedoGestionar, puedoProgramar;
  final String direccion;
  final double lat, lng;
  final EquipoT? miEquipo;
  final List<EquipoT> equipos;
  final List<PartidoT> partidos;
  final List<FilaTabla> tabla;
  final List<InvitacionT> invitaciones;
  final List<String> invitadosPendientes;
  final Desglose desglose;
  final String? qrPago;
  final Caja? caja;
  final bool organizadorEsComplejo;
  final HorarioT horario;

  List<PartidoT> get llave => partidos.where((p) => p.fase == 'eliminatoria').toList();
  List<EquipoT> get inscritos => equipos.where((e) => e.estado == 'inscrito').toList();
  List<EquipoT> get enEspera => equipos.where((e) => e.estado == 'espera').toList();
}

/// Nombre de la ronda de la llave según cuántas quedan: final, semifinal, cuartos...
String nombreRonda(int ronda, int total) {
  final faltan = total - ronda;
  return switch (faltan) { 0 => 'Final', 1 => 'Semifinal', 2 => 'Cuartos', 3 => 'Octavos', _ => 'Ronda $ronda' };
}


/// Invitación directa a un equipo.
class InvitacionT {
  InvitacionT.json(Map<String, dynamic> j)
      : id = j['id'], torneoId = j['torneoId'], torneo = j['torneo'], deporte = j['deporte'],
        equipoId = j['equipoId'], equipo = j['equipo'], color = j['color'], invitadoPor = j['invitadoPor'];
  final int id, torneoId, equipoId;
  final String torneo, deporte, equipo, color, invitadoPor;
}

/// Jugador que se puede invitar.
class CandidatoT {
  CandidatoT.json(Map<String, dynamic> j) : id = j['id'], nombre = j['nombre'], fotoUrl = j['fotoUrl'], yaInvitado = j['yaInvitado'] ?? false;
  final int id;
  final String nombre;
  final String? fotoUrl;
  final bool yaInvitado;
}


/// Días de la semana como bits (igual que la API): 1=dom, 2=lun … 64=sáb. 0 = todos.
const diasCortos = ['Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb'];
bool diaEnMascara(int mascara, DateTime d) => mascara == 0 || mascara & (1 << (d.weekday % 7)) != 0;

/// "Sáb y Dom", "Lun a Vie", "Todos los días"
String textoDias(int mascara) {
  if (mascara == 0 || mascara == 127) return 'Todos los días';
  if (mascara == 62) return 'Lun a Vie';
  if (mascara == 65) return 'Sáb y Dom';
  final orden = [1, 2, 3, 4, 5, 6, 0]; // lunes primero
  final l = [for (final i in orden) if (mascara & (1 << i) != 0) diasCortos[i]];
  return l.length == 1 ? '${l.first}' : '${l.sublist(0, l.length - 1).join(', ')} y ${l.last}';
}

class HorarioT {
  HorarioT.json(Map<String, dynamic>? j)
      : diasSemana = j?['diasSemana'] ?? 0, horaInicio = j?['horaInicio'], horaFin = j?['horaFin'], canchasNecesarias = j?['canchasNecesarias'] ?? 1,
        canchas = ((j?['canchas'] as List?) ?? []).map((c) => (id: c['id'] as int, nombre: c['nombre'] as String)).toList(),
        turnos = j?['turnos'] ?? 0;
  final int diasSemana, canchasNecesarias, turnos;
  final String? horaInicio, horaFin;
  final List<({int id, String nombre})> canchas;

  bool get definido => horaInicio != null;
  int get desde => int.tryParse(horaInicio?.split(':').first ?? '') ?? 8;
  int get hasta => int.tryParse(horaFin?.split(':').first ?? '') ?? 22;
  String get texto => definido ? '${textoDias(diasSemana)} · $horaInicio–$horaFin' : 'Por definir';
}

/// Una cancha y cuántos choques tendría con el horario del torneo.
class CanchaDisponible {
  CanchaDisponible.json(Map<String, dynamic> j)
      : id = j['id'], nombre = j['nombre'], choques = j['choques'], detalle = (j['detalle'] as List).cast<String>();
  final int id, choques;
  final String nombre;
  final List<String> detalle;
  bool get libre => choques == 0;
}
