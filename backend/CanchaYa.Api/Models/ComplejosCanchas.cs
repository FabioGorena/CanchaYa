namespace CanchaYa.Api.Models;

// ===== Grupo 2: Complejos y canchas =====

public static class EstadosComplejo
{
    public const string Pendiente = "pendiente";
    public const string Aprobado = "aprobado";
    public const string Suspendido = "suspendido";
}

public class Complejo
{
    public long Id { get; set; }
    public long PropietarioId { get; set; }
    public string Nombre { get; set; } = "";
    public string? Descripcion { get; set; }
    public string Direccion { get; set; } = "";
    public decimal Latitud { get; set; }
    public decimal Longitud { get; set; }
    public string? Telefono { get; set; }
    /// <summary>Imagen del QR de cobro donde los clientes pagan el adelanto.</summary>
    public string? QrPagoUrl { get; set; }
    /// <summary>Foto de portada o logo del complejo.</summary>
    public string? FotoUrl { get; set; }
    public string Estado { get; set; } = EstadosComplejo.Pendiente;
    public int HorasLimiteCancelacion { get; set; } = 2;
    public int PorcentajeAdelanto { get; set; } = 30;
    /// <summary>Porcentaje del total de cada reserva de la app que se cobra como comisión de CanchaYa.</summary>
    public decimal ComisionPorcentaje { get; set; } = 5;
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public Usuario Propietario { get; set; } = null!;
    public PlanoComplejo? Plano { get; set; }
    public List<Cancha> Canchas { get; set; } = new();
    public List<Foto> Fotos { get; set; } = new();
    public List<ElementoPlano> Elementos { get; set; } = new();
    public List<EmpleadoComplejo> Empleados { get; set; } = new();
    public List<Resena> Resenas { get; set; } = new();
}

public class PlanoComplejo
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    public string? ImagenUrl { get; set; }
    public int Ancho { get; set; } = 1000;
    public int Alto { get; set; } = 600;

    public Complejo Complejo { get; set; } = null!;
}

public class Deporte
{
    public long Id { get; set; }
    public string Nombre { get; set; } = "";
    public string Icono { get; set; } = "";
    public string Color { get; set; } = "#2E7D32";

    public List<CanchaDeporte> Canchas { get; set; } = new();
}

public class Cancha
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    /// <summary>Cancha que la contiene (canchas divisibles). Null si es una cancha principal.</summary>
    public long? PadreId { get; set; }
    public string Nombre { get; set; } = "";
    public string Superficie { get; set; } = "cesped_sintetico";
    public bool Techada { get; set; }
    public bool Iluminacion { get; set; } = true;
    // Posición en el plano, en metros (el plano es libre: crece con lo que se dibuja)
    public float PosX { get; set; }
    public float PosY { get; set; }
    public float Ancho { get; set; } = 20f;
    public float Alto { get; set; } = 20f;
    public float Rotacion { get; set; }
    public bool Activa { get; set; } = true;

    public Complejo Complejo { get; set; } = null!;
    public Cancha? Padre { get; set; }
    public List<Cancha> Hijas { get; set; } = new();
    public List<CanchaDeporte> Deportes { get; set; } = new();
    public List<HorarioAtencion> Horarios { get; set; } = new();
    public List<Tarifa> Tarifas { get; set; } = new();
}

/// <summary>Tabla intermedia N:M: canchas polivalentes.</summary>
public class CanchaDeporte
{
    public long CanchaId { get; set; }
    public long DeporteId { get; set; }
    public decimal PrecioBase { get; set; }

    public Cancha Cancha { get; set; } = null!;
    public Deporte Deporte { get; set; } = null!;
}

/// <summary>Algo que se dibuja en el plano pero no se reserva (entrada, parqueo, baños...).</summary>
public class ElementoPlano
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    public string Tipo { get; set; } = "otro";
    public string? Etiqueta { get; set; }
    public float PosX { get; set; }
    public float PosY { get; set; }
    public float Ancho { get; set; } = 8f;
    public float Alto { get; set; } = 8f;
    public float Rotacion { get; set; }

    public Complejo Complejo { get; set; } = null!;
}

public class Foto
{
    public long Id { get; set; }
    public long ComplejoId { get; set; }
    public long? CanchaId { get; set; }
    public string Url { get; set; } = "";
    public int Orden { get; set; }

    public Complejo Complejo { get; set; } = null!;
    public Cancha? Cancha { get; set; }
}
