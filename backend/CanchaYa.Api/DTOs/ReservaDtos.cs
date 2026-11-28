using System.ComponentModel.DataAnnotations;

namespace CanchaYa.Api.DTOs;

// ===================== Disponibilidad =====================

/// <summary>Un bloque de una hora. Estado: libre, ocupado o pasado.</summary>
public record BloqueDto(string Hora, DateTimeOffset Inicio, DateTimeOffset Fin, string Estado, decimal Precio);

public record DisponibilidadDto(
    long CanchaId, string Cancha, long DeporteId, string Deporte, DateOnly Fecha,
    bool Abierto, string? Apertura, string? Cierre, List<BloqueDto> Bloques);

/// <summary>Estado de cada cancha del plano a una hora: libre, parcial (cancha grande con una hija ocupada) u ocupada.</summary>
public record EstadoCanchaDto(long CanchaId, long? PadreId, string Nombre, string Estado);

public record EstadoPlanoDto(long ComplejoId, DateTimeOffset Inicio, DateTimeOffset Fin, List<EstadoCanchaDto> Canchas);

// ===================== Reservas =====================

public record ReservaRequest(
    [Range(1, long.MaxValue)] long CanchaId,
    [Range(1, long.MaxValue)] long DeporteId,
    DateTimeOffset Inicio,
    DateTimeOffset Fin);

public record ReservaManualRequest(
    [Range(1, long.MaxValue)] long CanchaId,
    [Range(1, long.MaxValue)] long DeporteId,
    DateTimeOffset Inicio,
    DateTimeOffset Fin,
    // Si el cliente tiene cuenta, se asocia a ella; si no, queda a nombre del personal que la registra
    [EmailAddress] string? ClienteEmail,
    [StringLength(100)] string? NombreCliente);

public record PagoDto(long Id, string Tipo, string Metodo, decimal Monto, string Estado, string? ComprobanteUrl, DateTimeOffset Fecha);

public record ReservaDto(
    long Id, string Codigo, string Estado,
    long ComplejoId, string Complejo, long CanchaId, string Cancha, long DeporteId, string Deporte,
    DateTimeOffset Inicio, DateTimeOffset Fin, decimal Total, decimal Adelanto,
    DateTimeOffset? ExpiraEn, string Origen, long UsuarioId, string Cliente, DateTimeOffset? CheckinEn,
    List<PagoDto> Pagos,
    // Para "Cómo llegar" y "Contactar al local"
    string Direccion, decimal Latitud, decimal Longitud, string? TelefonoComplejo,
    // Calificación: solo si el cliente llegó (check-in) y la hora ya pasó
    bool PuedeCalificar, short? MiPuntuacion);

public record AlternativaDto(long CanchaId, string Cancha, DateTimeOffset Inicio, DateTimeOffset Fin);

// ===================== Pagos =====================

public record ComprobanteRequest(
    [Required, Url, StringLength(500)] string ComprobanteUrl,
    [RegularExpression("^(qr|efectivo)$", ErrorMessage = "Método: qr o efectivo.")] string Metodo = "qr");

public record ValidarPagoRequest(bool Aprobar, [StringLength(200)] string? Motivo);

public record PagoPendienteDto(long PagoId, string Tipo, decimal Monto, string? ComprobanteUrl, DateTimeOffset Fecha, ReservaDto Reserva);

// ===================== Check-in y bloqueos =====================

public record CheckinRequest([Required, StringLength(12)] string Codigo);

public record BloqueoRequest(
    [Range(1, long.MaxValue)] long CanchaId,
    DateTimeOffset Inicio,
    DateTimeOffset Fin,
    [Required, StringLength(150, MinimumLength = 3)] string Motivo);

public record BloqueoDto(long Id, long CanchaId, string Cancha, DateTimeOffset Inicio, DateTimeOffset Fin, string Motivo, int ReservasCanceladas, bool DeTorneo = false);

public record ComplejoPersonalDto(long Id, string Nombre, string Estado, int PorcentajeAdelanto, int HorasLimiteCancelacion);
