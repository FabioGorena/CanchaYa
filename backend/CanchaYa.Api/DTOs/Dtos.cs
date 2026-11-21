using System.ComponentModel.DataAnnotations;

namespace CanchaYa.Api.DTOs;

// ===================== Autenticacion =====================

public record RegistroRequest(
    [Required, StringLength(100, MinimumLength = 3)] string Nombre,
    [Required, EmailAddress, StringLength(150)] string Email,
    [Required, StringLength(100, MinimumLength = 8)] string Password,
    [StringLength(20)] string? Telefono,
    // true si se registra como dueño de un complejo (rol admin)
    bool EsPropietario = false);

public record LoginRequest(
    [Required, EmailAddress] string Email,
    [Required] string Password);

public record UsuarioDto(long Id, string Nombre, string Email, string? Telefono, string Rol, int Inasistencias, string? FotoUrl);

public record PerfilRequest(
    [Required, StringLength(100, MinimumLength = 3)] string Nombre,
    [StringLength(20)] string? Telefono,
    [Url, StringLength(500)] string? FotoUrl);

public record AuthResponse(string Token, DateTime ExpiraEn, UsuarioDto Usuario);

// ===================== Deportes =====================

public record DeporteDto(long Id, string Nombre, string Icono, string Color);

public record DeporteRequest(
    [Required, StringLength(50)] string Nombre,
    [Required, StringLength(50)] string Icono,
    [Required, RegularExpression("^#[0-9A-Fa-f]{6}$", ErrorMessage = "El color debe tener el formato #RRGGBB.")] string Color);

// ===================== Complejos =====================

public record ComplejoResumenDto(
    long Id, string Nombre, string Direccion, decimal Latitud, decimal Longitud,
    string Estado, decimal? PrecioDesde, double? DistanciaKm, List<DeporteDto> Deportes,
    string? FotoUrl, string? Telefono, double? Calificacion, int Resenas);

public record ResenaDto(long Id, string Usuario, string? FotoUsuario, short Puntuacion, string? Comentario, DateTimeOffset Fecha, string Cancha);

public record ResenaRequest([Range(1, 5)] short Puntuacion, [StringLength(500)] string? Comentario);

public record CanchaDeporteDto(long DeporteId, string Deporte, string Color, decimal PrecioBase);

public record CanchaDto(
    long Id, long? PadreId, string Nombre, string Superficie, bool Techada, bool Iluminacion,
    float PosX, float PosY, float Ancho, float Alto, float Rotacion, List<CanchaDeporteDto> Deportes);

public record PlanoDto(string? ImagenUrl, int Ancho, int Alto);

public record ElementoPlanoDto(long Id, string Tipo, string? Etiqueta, float PosX, float PosY, float Ancho, float Alto, float Rotacion);

public record ComplejoDetalleDto(
    long Id, string Nombre, string? Descripcion, string Direccion, decimal Latitud, decimal Longitud,
    string? Telefono, string Estado, int HorasLimiteCancelacion, int PorcentajeAdelanto,
    string? QrPagoUrl, PlanoDto? Plano, List<CanchaDto> Canchas, List<string> Fotos, List<ElementoPlanoDto> Elementos,
    string? FotoUrl, double? Calificacion, int NumResenas, List<ResenaDto> Resenas,
    List<HorarioDto>? Horarios = null);

public record ComplejoRequest(
    [Required, StringLength(120, MinimumLength = 3)] string Nombre,
    [StringLength(2000)] string? Descripcion,
    [Required, StringLength(200)] string Direccion,
    [Range(-90, 90)] decimal Latitud,
    [Range(-180, 180)] decimal Longitud,
    [StringLength(20)] string? Telefono,
    [Range(0, 72)] int HorasLimiteCancelacion = 2,
    [Range(0, 100)] int PorcentajeAdelanto = 30,
    [Url, StringLength(500)] string? QrPagoUrl = null,
    [Url, StringLength(500)] string? FotoUrl = null);

// ===================== Plano =====================

public record CanchaPosicion(
    long Id,
    [Range(-5000, 5000)] float PosX,
    [Range(-5000, 5000)] float PosY,
    [Range(0.5, 1000)] float Ancho,
    [Range(0.5, 1000)] float Alto,
    [Range(-360, 360)] float Rotacion);

public record ElementoPlanoRequest(
    [Required, RegularExpression("^(entrada|parqueo|banos|cafeteria|graderia|vestuario|recepcion|area_verde|juegos|otro)$", ErrorMessage = "Tipo de elemento no válido.")] string Tipo,
    [StringLength(60)] string? Etiqueta,
    [Range(-5000, 5000)] float PosX, [Range(-5000, 5000)] float PosY,
    [Range(0.5, 1000)] float Ancho, [Range(0.5, 1000)] float Alto, float Rotacion);

/// <summary>Posiciones de las canchas y, si se envía, la lista completa de elementos (reemplaza los anteriores).</summary>
public record PlanoUpdateRequest(List<CanchaPosicion> Canchas, List<ElementoPlanoRequest>? Elementos = null);

// ===================== Canchas (administración) =====================

public record CanchaDeporteRequest(long DeporteId, [Range(0, 100000)] decimal PrecioBase);

public record CanchaRequest(
    [Required, StringLength(80, MinimumLength = 2)] string Nombre,
    long? PadreId,
    [Required, RegularExpression("^(cesped_sintetico|cesped_natural|parquet|cemento|arcilla|arena|goma)$", ErrorMessage = "Superficie no válida.")] string Superficie,
    bool Techada,
    bool Iluminacion,
    [Required, MinLength(1, ErrorMessage = "La cancha debe tener al menos un deporte.")] List<CanchaDeporteRequest> Deportes);

public record HorarioDto(short DiaSemana, TimeOnly Apertura, TimeOnly Cierre);

public record TarifaDto(long DeporteId, short DiaSemana, TimeOnly HoraInicio, TimeOnly HoraFin, decimal PrecioHora, bool AplicaFeriado);

public record CanchaAdminDto(CanchaDto Cancha, List<HorarioDto> Horarios, List<TarifaDto> Tarifas, int ReservasFuturas);

public record EmpleadoDto(long UsuarioId, string Nombre, string Email, string Permiso);

public record EmpleadoRequest([Required, EmailAddress] string Email,
    [RegularExpression("^(recepcion|gestion)$")] string Permiso = "recepcion");

public record ArchivoDto(string Url);

// ===================== Cobro de la plataforma =====================

public record ComisionDto(long Id, string Codigo, string Cancha, DateTimeOffset Inicio, decimal Base, decimal Porcentaje, decimal Monto, string Estado, DateTimeOffset Fecha);

public record LiquidacionDto(long Id, long ComplejoId, string Complejo, DateOnly Desde, DateOnly Hasta, int Reservas, decimal Total,
    string Estado, DateOnly VenceEn, bool Vencida, string? ComprobanteUrl, DateTimeOffset? PagadaEn);

/// <summary>Cuenta del complejo con CanchaYa: lo que se acumula, lo que ya se liquidó y dónde pagar.</summary>
public record CuentaComplejoDto(decimal Porcentaje, decimal PorLiquidar, int ReservasPorLiquidar, decimal Adeudado, bool TieneVencidas,
    string? QrPlataforma, int DiasParaPagar, List<ComisionDto> Comisiones, List<LiquidacionDto> Liquidaciones);

public record CuentaFilaDto(long ComplejoId, string Complejo, string Estado, decimal Porcentaje, decimal PorLiquidar, int ReservasPorLiquidar,
    decimal Adeudado, bool TieneVencidas, int EnRevision);

public record CobrosResumenDto(decimal TotalPorLiquidar, decimal TotalAdeudado, decimal CobradoEsteMes, List<CuentaFilaDto> Complejos, List<LiquidacionDto> PorRevisar);

public record GenerarLiquidacionRequest(long? ComplejoId, DateOnly? Hasta);

public record ComprobanteLiquidacionRequest([Required, Url, StringLength(500)] string ComprobanteUrl);

public record RevisarLiquidacionRequest(bool Aprobar, [StringLength(200)] string? Motivo);

public record ComisionRequest([Range(0, 30)] decimal Porcentaje);

public record ParametrosDto([Range(0, 30)] decimal ComisionDefecto, [Range(1, 60)] int DiasParaPagar, [Url, StringLength(500)] string? QrPlataforma);

// ===================== Reportes =====================

public record ResumenReporteDto(int Reservas, decimal Ingresos, decimal TicketPromedio, int Ocupacion, int Cancelaciones, int Inasistencias, int PorcentajeApp);
public record SerieDiaDto(DateOnly Fecha, int Reservas, decimal Ingresos);
public record SerieHoraDto(int Hora, int Reservas);
public record SerieNombreDto(string Nombre, int Reservas, decimal Ingresos);
public record OcupacionCanchaDto(long CanchaId, string Cancha, double HorasReservadas, double HorasAbiertas, int Ocupacion, decimal Ingresos);
public record ClienteFrecuenteDto(string Cliente, int Reservas, decimal Gastado, int Inasistencias, int Cancelaciones);
public record ReporteDto(DateOnly Desde, DateOnly Hasta, ResumenReporteDto Resumen, List<SerieDiaDto> PorDia, List<OcupacionCanchaDto> PorCancha,
    List<SerieHoraDto> PorHora, List<int> HorasPico, List<int> HorasMuertas, List<SerieNombreDto> PorDeporte, List<ClienteFrecuenteDto> Clientes);
