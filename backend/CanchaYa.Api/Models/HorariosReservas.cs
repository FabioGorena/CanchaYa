using NpgsqlTypes;

namespace CanchaYa.Api.Models;

// ===== Grupo 3: Horarios y precios =====

public class HorarioAtencion
{
    public long Id { get; set; }
    public long CanchaId { get; set; }
    /// <summary>0 = domingo ... 6 = sabado</summary>
    public short DiaSemana { get; set; }
    public TimeOnly HoraApertura { get; set; }
    public TimeOnly HoraCierre { get; set; }

    public Cancha Cancha { get; set; } = null!;
}

public class Tarifa
{
    public long Id { get; set; }
    public long CanchaId { get; set; }
    public long DeporteId { get; set; }
    public short DiaSemana { get; set; }
    public TimeOnly HoraInicio { get; set; }
    public TimeOnly HoraFin { get; set; }
    public decimal PrecioHora { get; set; }
    public bool AplicaFeriado { get; set; }

    public Cancha Cancha { get; set; } = null!;
    public Deporte Deporte { get; set; } = null!;
}

public class Feriado
{
    public long Id { get; set; }
    public DateOnly Fecha { get; set; }
    public string Descripcion { get; set; } = "";
}

// ===== Grupo 4: Reservas y pagos =====

public static class EstadosReserva
{
    public const string Pendiente = "Pendiente";
    public const string Confirmada = "Confirmada";
    public const string Completada = "Completada";
    public const string Cancelada = "Cancelada";
    public const string NoAsistio = "NoAsistio";
    public const string Expirada = "Expirada";
}

public class SerieReserva
{
    public long Id { get; set; }
    public long UsuarioId { get; set; }
    public long CanchaId { get; set; }
    public long DeporteId { get; set; }
    public short DiaSemana { get; set; }
    public TimeOnly HoraInicio { get; set; }
    public TimeOnly HoraFin { get; set; }
    public DateOnly FechaDesde { get; set; }
    public DateOnly FechaHasta { get; set; }
    public string Estado { get; set; } = "activa";

    public Usuario Usuario { get; set; } = null!;
    public Cancha Cancha { get; set; } = null!;
    public Deporte Deporte { get; set; } = null!;
    public List<Reserva> Reservas { get; set; } = new();
}

public class Reserva
{
    public long Id { get; set; }
    public string Codigo { get; set; } = "";
    public long UsuarioId { get; set; }
    public long CanchaId { get; set; }
    public long DeporteId { get; set; }
    public long? SerieId { get; set; }
    public DateTime Inicio { get; set; }
    public DateTime Fin { get; set; }
    public decimal Total { get; set; }
    /// <summary>Monto que el cliente debe pagar para confirmar (porcentaje del complejo, 100% con 3 inasistencias).</summary>
    public decimal Adelanto { get; set; }
    public string Estado { get; set; } = EstadosReserva.Pendiente;
    public DateTime? ExpiraEn { get; set; }
    public string Origen { get; set; } = "app";
    /// <summary>Nombre del cliente en reservas manuales sin cuenta (quien llama o viene al complejo).</summary>
    public string? NombreCliente { get; set; }
    public DateTime? CheckinEn { get; set; }
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public Usuario Usuario { get; set; } = null!;
    public Cancha Cancha { get; set; } = null!;
    public Deporte Deporte { get; set; } = null!;
    public SerieReserva? Serie { get; set; }
    public List<Ocupacion> Ocupaciones { get; set; } = new();
    public List<Pago> Pagos { get; set; } = new();
    public Resena? Resena { get; set; }
}

public class Bloqueo
{
    public long Id { get; set; }
    public long CanchaId { get; set; }
    public DateTime Inicio { get; set; }
    public DateTime Fin { get; set; }
    public string Motivo { get; set; } = "";
    public long CreadoPor { get; set; }
    /// <summary>Si lo apartó un torneo (su horario o un partido).</summary>
    public long? TorneoId { get; set; }

    public Cancha Cancha { get; set; } = null!;
    public Usuario Creador { get; set; } = null!;
    public List<Ocupacion> Ocupaciones { get; set; } = new();
}

/// <summary>
/// Rango de tiempo ocupado en una cancha. La base de datos tiene un
/// EXCLUDE USING gist (cancha_id WITH =, rango WITH &amp;&amp;) que impide choques.
/// </summary>
public class Ocupacion
{
    public long Id { get; set; }
    public long CanchaId { get; set; }
    public long? ReservaId { get; set; }
    public long? BloqueoId { get; set; }
    public NpgsqlRange<DateTime> Rango { get; set; }

    public Cancha Cancha { get; set; } = null!;
    public Reserva? Reserva { get; set; }
    public Bloqueo? Bloqueo { get; set; }
}

public class Pago
{
    public long Id { get; set; }
    public long ReservaId { get; set; }
    public string Tipo { get; set; } = "adelanto";
    public string Metodo { get; set; } = "qr";
    public decimal Monto { get; set; }
    public string? ComprobanteUrl { get; set; }
    public string Estado { get; set; } = "pendiente";
    public long? RevisadoPor { get; set; }
    public DateTime Fecha { get; set; } = DateTime.UtcNow;

    public Reserva Reserva { get; set; } = null!;
}

public class Resena
{
    public long Id { get; set; }
    public long ReservaId { get; set; }
    public long UsuarioId { get; set; }
    public long ComplejoId { get; set; }
    public short Puntuacion { get; set; }
    public string? Comentario { get; set; }
    public DateTime Fecha { get; set; } = DateTime.UtcNow;

    public Reserva Reserva { get; set; } = null!;
    public Usuario Usuario { get; set; } = null!;
    public Complejo Complejo { get; set; } = null!;
}
