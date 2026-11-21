namespace CanchaYa.Api.Models;

public static class EstadosComision
{
    public const string Pendiente = "pendiente";
    public const string Liquidada = "liquidada";
    public const string Anulada = "anulada";
}

public static class EstadosLiquidacion
{
    public const string Pendiente = "pendiente";
    public const string EnRevision = "en_revision";
    public const string Pagada = "pagada";
}

/// <summary>Parámetro general del sistema (clave/valor).</summary>
public class Parametro
{
    public string Clave { get; set; } = "";
    public string? Valor { get; set; }
    public string? Descripcion { get; set; }
}

/// <summary>Lo que CanchaYa cobra por una reserva confirmada desde la app.</summary>
public class Comision
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    public long ReservaId { get; set; }
    public decimal Base { get; set; }
    public decimal Porcentaje { get; set; }
    public decimal Monto { get; set; }
    public string Estado { get; set; } = EstadosComision.Pendiente;
    public long? LiquidacionId { get; set; }
    public DateTime CreadaEn { get; set; } = DateTime.UtcNow;

    public Complejo Complejo { get; set; } = null!;
    public Reserva Reserva { get; set; } = null!;
    public Liquidacion? Liquidacion { get; set; }
}

/// <summary>Corte de cuenta: comisiones de un periodo que el complejo debe pagar a CanchaYa.</summary>
public class Liquidacion
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    public DateOnly Desde { get; set; }
    public DateOnly Hasta { get; set; }
    public int Reservas { get; set; }
    public decimal Total { get; set; }
    public string Estado { get; set; } = EstadosLiquidacion.Pendiente;
    public DateOnly VenceEn { get; set; }
    public string? ComprobanteUrl { get; set; }
    public DateTime? PagadaEn { get; set; }
    public DateTime CreadaEn { get; set; } = DateTime.UtcNow;

    public Complejo Complejo { get; set; } = null!;
    public List<Comision> Comisiones { get; set; } = new();
}
