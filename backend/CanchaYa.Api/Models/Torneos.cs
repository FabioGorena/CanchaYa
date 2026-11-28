namespace CanchaYa.Api.Models;

public static class EstadosTorneo
{
    public const string Solicitado = "solicitado";       // lo propuso un usuario, el complejo debe aceptarlo
    public const string Rechazado = "rechazado";
    public const string Inscripciones = "inscripciones";
    public const string EnCurso = "en_curso";
    public const string Finalizado = "finalizado";
    public const string Cancelado = "cancelado";
}

public static class FormatosTorneo
{
    public const string Eliminacion = "eliminacion";
    public const string Liga = "liga";
    public const string Grupos = "grupos";
    public static readonly string[] Todos = [Eliminacion, Liga, Grupos];
}

/// <summary>Torneo en un complejo. Se juega por equipos.</summary>
public class Torneo
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    public long OrganizadorId { get; set; }
    public long DeporteId { get; set; }
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public string Formato { get; set; } = FormatosTorneo.Eliminacion;
    public string Estado { get; set; } = EstadosTorneo.Solicitado;
    public bool Publico { get; set; } = true;
    public int CupoEquipos { get; set; }
    public int MinEquipos { get; set; }
    public int JugadoresMin { get; set; }
    public int JugadoresMax { get; set; }
    public decimal PrecioInscripcion { get; set; }
    public string? Premio { get; set; }
    public decimal FondoPremio { get; set; }
    /// <summary>Días que se juega (bits: 1=dom, 2=lun … 64=sáb; 0 = todos los días del rango).</summary>
    public int DiasSemana { get; set; }
    public TimeOnly? HoraInicio { get; set; }
    public TimeOnly? HoraFin { get; set; }
    public int CanchasNecesarias { get; set; } = 1;
    public decimal GananciaOrganizador { get; set; }
    public DateTime? OrganizadorPagadoEn { get; set; }
    public DateTime? OrganizadorRecibidoEn { get; set; }
    public DateOnly FechaInicio { get; set; }
    public DateOnly FechaFin { get; set; }
    public DateTime CierreInscripciones { get; set; }
    public string? MotivoRechazo { get; set; }
    public long? CampeonId { get; set; }
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public Complejo Complejo { get; set; } = null!;
    public Usuario Organizador { get; set; } = null!;
    public Deporte Deporte { get; set; } = null!;
    public Equipo? Campeon { get; set; }
    public List<Equipo> Equipos { get; set; } = new();
    public List<Partido> Partidos { get; set; } = new();
}

public static class EstadosEquipo
{
    public const string Inscrito = "inscrito";
    public const string Espera = "espera";          // el cupo estaba lleno: entra si alguien se retira
    public const string Retirado = "retirado";
}

public class Equipo
{
    public long Id { get; set; }
    public long TorneoId { get; set; }
    public string Nombre { get; set; } = "";
    public long CapitanId { get; set; }
    public string Codigo { get; set; } = "";
    public string Color { get; set; } = "#15803D";
    public string Estado { get; set; } = EstadosEquipo.Inscrito;
    public string? Grupo { get; set; }
    public string? PagoEstado { get; set; }
    public DateTime? PagoVence { get; set; }
    public string? ComprobanteUrl { get; set; }
    public string? MotivoPago { get; set; }
    public DateTime? PagadoEn { get; set; }
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public Torneo Torneo { get; set; } = null!;
    public Usuario Capitan { get; set; } = null!;
    public List<EquipoMiembro> Miembros { get; set; } = new();
}

public class EquipoMiembro
{
    public long EquipoId { get; set; }
    public long UsuarioId { get; set; }
    public long TorneoId { get; set; }
    public bool EsCapitan { get; set; }
    public DateTime UnidoEn { get; set; } = DateTime.UtcNow;

    public Equipo Equipo { get; set; } = null!;
    public Usuario Usuario { get; set; } = null!;
}

public static class EstadosPago
{
    public const string Pendiente = "pendiente", Revision = "revision", Pagado = "pagado", Reembolso = "reembolso", Reembolsado = "reembolsado";
}

public static class EstadosInvitacion
{
    public const string Pendiente = "pendiente", Aceptada = "aceptada", Rechazada = "rechazada";
}

public class InvitacionEquipo
{
    public long Id { get; set; }
    public long EquipoId { get; set; }
    public long TorneoId { get; set; }
    public long UsuarioId { get; set; }
    public long InvitadoPor { get; set; }
    public string Estado { get; set; } = "pendiente";
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public Equipo Equipo { get; set; } = null!;
    public Usuario Usuario { get; set; } = null!;
    public Usuario Invitador { get; set; } = null!;
}

public static class FasesPartido
{
    public const string Liga = "liga";
    public const string Grupo = "grupo";
    public const string Eliminatoria = "eliminatoria";
}

public class Partido
{
    public long Id { get; set; }
    public long TorneoId { get; set; }
    public string Fase { get; set; } = FasesPartido.Eliminatoria;
    public string? Grupo { get; set; }
    public int Ronda { get; set; }
    public int Orden { get; set; }
    public long? LocalId { get; set; }
    public long? VisitaId { get; set; }
    public int? GolesLocal { get; set; }
    public int? GolesVisita { get; set; }
    public int? PenalesLocal { get; set; }
    public int? PenalesVisita { get; set; }
    public long? GanadorId { get; set; }
    public string Estado { get; set; } = "pendiente";   // pendiente, jugado, walkover
    public long? CanchaId { get; set; }
    public DateTime? Inicio { get; set; }
    public DateTime? Fin { get; set; }
    public long? BloqueoId { get; set; }
    public long? SiguienteId { get; set; }
    public string? SiguienteLado { get; set; }

    public Torneo Torneo { get; set; } = null!;
    public Equipo? Local { get; set; }
    public Equipo? Visita { get; set; }
    public Equipo? Ganador { get; set; }
    public Cancha? Cancha { get; set; }
    public Partido? Siguiente { get; set; }
}
