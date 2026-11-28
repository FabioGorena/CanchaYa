using System.ComponentModel.DataAnnotations;

namespace CanchaYa.Api.DTOs;

public record TorneoResumenDto(
    long Id, string Nombre, long DeporteId, string Deporte, string Formato, string Estado, bool Publico,
    long ComplejoId, string Complejo, string? ComplejoFoto, string Organizador,
    DateOnly FechaInicio, DateOnly FechaFin, DateTimeOffset CierreInscripciones,
    int Cupo, int Inscritos, int EnEspera, decimal PrecioInscripcion, string? Premio, string? Campeon,
    long? MiEquipoId, bool SoyOrganizador);

public record MiembroDto(long UsuarioId, string Nombre, string? FotoUrl, bool EsCapitan);

/// <summary>El código de invitación solo lo ven los miembros del equipo y quienes gestionan el torneo.</summary>
public record EquipoDto(long Id, string Nombre, string Color, string Estado, string? Grupo, long CapitanId, string Capitan,
    string? Codigo, List<MiembroDto> Miembros,
    // Pago (el detalle solo lo ven el equipo y quien gestiona; los demás solo saben si está confirmado)
    string? PagoEstado, DateTimeOffset? PagoVence, string? ComprobanteUrl, string? MotivoPago);

/// <summary>Cómo se reparte cada inscripción. Canchas = lo que queda para el complejo (incluye la comisión de CanchaYa).</summary>
public record DesgloseDto(decimal Precio, decimal Canchas, decimal Premio, decimal Organizador);

/// <summary>La caja del torneo, para el complejo y el organizador.</summary>
public record CajaDto(int Pagados, int EnRevision, int Pendientes, decimal Recaudado, decimal ParaPremio, decimal ParaOrganizador,
    int Reembolsos, DateTimeOffset? OrganizadorPagadoEn, DateTimeOffset? OrganizadorRecibidoEn);

public record PartidoDto(
    long Id, string Fase, string? Grupo, int Ronda, int Orden,
    long? LocalId, string? Local, string? ColorLocal, long? VisitaId, string? Visita, string? ColorVisita,
    int? GolesLocal, int? GolesVisita, int? PenalesLocal, int? PenalesVisita, long? GanadorId, string Estado,
    long? CanchaId, string? Cancha, DateTimeOffset? Inicio, DateTimeOffset? Fin, long? SiguienteId);

public record FilaTablaDto(string? Grupo, int Posicion, long EquipoId, string Equipo, string Color,
    int Pj, int Pg, int Pe, int Pp, int Gf, int Gc, int Dg, int Pts);

public record TorneoDetalleDto(
    TorneoResumenDto Resumen, string? Descripcion, int MinEquipos, int JugadoresMin, int JugadoresMax,
    string? MotivoRechazo, bool PuedoGestionar, bool PuedoProgramar,
    string Direccion, decimal Latitud, decimal Longitud, string? TelefonoComplejo,
    EquipoDto? MiEquipo, List<EquipoDto> Equipos, List<PartidoDto> Partidos, List<FilaTablaDto> Tabla,
    List<InvitacionDto> MisInvitaciones, List<string> InvitadosPendientes,
    DesgloseDto Desglose, string? QrPago, CajaDto? Caja, bool OrganizadorEsComplejo,
    HorarioTorneoDto Horario);

/// <summary>Horario apartado del torneo. Canchas = las que ya quedaron reservadas (vacía si el complejo aún no las eligió).</summary>
public record HorarioTorneoDto(int DiasSemana, string? HoraInicio, string? HoraFin, int CanchasNecesarias, List<CanchaApartadaDto> Canchas, int Turnos);
public record CanchaApartadaDto(long Id, string Nombre);

/// <summary>Para elegir canchas: cuántos choques tendría cada una con ese horario.</summary>
public record CanchaDisponibleDto(long Id, string Nombre, int Choques, List<string> Detalle);

public record DisponibilidadRequest(
    [Range(1, long.MaxValue)] long ComplejoId, [Range(1, long.MaxValue)] long DeporteId,
    DateOnly FechaInicio, DateOnly FechaFin, [Range(0, 127)] int DiasSemana,
    [Required] string HoraInicio, [Required] string HoraFin, long? TorneoId);

public record HorarioRequest([MinLength(1)] List<long> CanchaIds);

/// <summary>Invitación a un equipo que recibió el usuario.</summary>
public record InvitacionDto(long Id, long TorneoId, string Torneo, string Deporte, long EquipoId, string Equipo, string Color, string InvitadoPor, DateTimeOffset Fecha);

/// <summary>Usuario que se puede invitar (solo nombre y foto: nada de correo ni teléfono).</summary>
public record CandidatoDto(long Id, string Nombre, string? FotoUrl, bool YaInvitado);

public record InvitarRequest([Range(1, long.MaxValue)] long UsuarioId);
public record ResponderInvitacionRequest(bool Aceptar);

public record TorneoRequest(
    [Range(1, long.MaxValue)] long ComplejoId,
    [Range(1, long.MaxValue)] long DeporteId,
    [Required, StringLength(80, MinimumLength = 4)] string Nombre,
    [StringLength(1500)] string? Descripcion,
    [Required] string Formato,
    bool Publico,
    [Range(3, 32)] int CupoEquipos,
    [Range(2, 32)] int MinEquipos,
    [Range(1, 30)] int JugadoresMin,
    [Range(1, 40)] int JugadoresMax,
    [Range(0, 100000)] decimal PrecioInscripcion,
    [StringLength(160)] string? Premio,
    [Range(0, 100000)] decimal FondoPremio,
    [Range(0, 127)] int DiasSemana,
    string? HoraInicio,
    string? HoraFin,
    [Range(1, 6)] int CanchasNecesarias,
    List<long>? CanchaIds,
    [Range(0, 100000)] decimal GananciaOrganizador,
    DateOnly FechaInicio,
    DateOnly FechaFin,
    DateTimeOffset CierreInscripciones);

public record ComprobanteInscripcionRequest([Required, Url, StringLength(500)] string ComprobanteUrl);
public record RevisarPagoRequest(bool Aprobar, [StringLength(200)] string? Motivo);

public record ResponderTorneoRequest(bool Aceptar, [StringLength(200)] string? Motivo, List<long>? CanchaIds = null);

public record EquipoRequest([Required, StringLength(40, MinimumLength = 3)] string Nombre, [RegularExpression("^#[0-9A-Fa-f]{6}$")] string? Color);

public record UnirseRequest([Required, StringLength(6, MinimumLength = 6)] string Codigo);

public record ProgramarPartidoRequest([Range(1, long.MaxValue)] long CanchaId, DateTimeOffset Inicio, [Range(20, 240)] int Minutos = 60);

/// <summary>Resultado. En la llave, si hay empate se definen los penales. Walkover: "local" o "visita" gana sin jugar.</summary>
public record ResultadoRequest([Range(0, 300)] int GolesLocal, [Range(0, 300)] int GolesVisita,
    [Range(0, 50)] int? PenalesLocal, [Range(0, 50)] int? PenalesVisita, string? Walkover);
