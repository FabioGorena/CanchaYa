using CanchaYa.Api.Common;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using CanchaYa.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CanchaYa.Api.Controllers;

// ============================ DISPONIBILIDAD (público) ============================

[ApiController]
[Route("api")]
[Tags("Disponibilidad")]
public class DisponibilidadController(ReservaService reservas) : ControllerBase
{
    /// <summary>Bloques de una hora de la cancha en un día, con estado (libre, ocupado, pasado) y precio.</summary>
    /// <param name="id">Cancha</param>
    /// <param name="fecha">Día en hora de Bolivia, por ejemplo 2026-12-05. Por defecto, hoy.</param>
    /// <param name="deporteId">Deporte (para canchas polivalentes). Por defecto, el primero de la cancha.</param>
    [HttpGet("canchas/{id:long}/disponibilidad")]
    public Task<DisponibilidadDto> Disponibilidad(long id, [FromQuery] DateOnly? fecha, [FromQuery] long? deporteId) =>
        reservas.DisponibilidadAsync(id, fecha ?? HoraBolivia.Hoy(), deporteId);

    /// <summary>Estado de cada cancha del plano a una hora: libre, parcial u ocupada.</summary>
    /// <param name="id">Complejo</param>
    /// <param name="fecha">Día, por ejemplo 2026-12-05. Por defecto, hoy.</param>
    /// <param name="hora">Hora de inicio, por ejemplo 21:00.</param>
    [HttpGet("complejos/{id:long}/estado")]
    public Task<EstadoPlanoDto> EstadoPlano(long id, [FromQuery] DateOnly? fecha, [FromQuery] TimeOnly hora) =>
        reservas.EstadoPlanoAsync(id, fecha ?? HoraBolivia.Hoy(), new TimeOnly(hora.Hour, 0));
}

// ============================ RESERVAS (cliente) ============================

[ApiController]
[Route("api/reservas")]
[Tags("Reservas")]
[Authorize]
public class ReservasController(ReservaService reservas) : ControllerBase
{
    /// <summary>Reserva un horario. Queda Pendiente y retenido 10 minutos hasta que se suba el comprobante.</summary>
    /// <response code="409">El horario se ocupó; en "datos" vienen horarios o canchas alternativas.</response>
    [HttpPost]
    [ProducesResponseType<ReservaDto>(StatusCodes.Status201Created)]
    public async Task<ActionResult<ReservaDto>> Crear(ReservaRequest req)
    {
        var r = await reservas.CrearAsync(User.IdUsuario(), req);
        return CreatedAtAction(nameof(Detalle), new { id = r.Id }, r);
    }

    /// <summary>Mis reservas, de la más reciente a la más antigua.</summary>
    [HttpGet("mias")]
    public Task<List<ReservaDto>> Mias() => reservas.MiasAsync(User.IdUsuario());

    /// <summary>Detalle de una reserva (del cliente o del personal del complejo).</summary>
    [HttpGet("{id:long}")]
    public Task<ReservaDto> Detalle(long id) => reservas.DetalleParaAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>Cancela la reserva. El cliente puede hacerlo hasta el límite de horas del complejo; se registra el reembolso.</summary>
    [HttpPatch("{id:long}/cancelar")]
    public Task<ReservaDto> Cancelar(long id) => reservas.CancelarAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>Envía el comprobante del adelanto (URL de la imagen subida).</summary>
    /// <summary>Califica el complejo después de jugar (solo si llegaste y tu hora ya terminó).</summary>
    [HttpPost("{id:long}/resena")]
    public Task<ReservaDto> Calificar(long id, ResenaRequest req) => reservas.CalificarAsync(id, User.IdUsuario(), req);

    [HttpPost("{id:long}/pagos")]
    public Task<ReservaDto> SubirComprobante(long id, ComprobanteRequest req) =>
        reservas.SubirComprobanteAsync(id, User.IdUsuario(), req);
}

// ============================ OPERACIÓN DEL COMPLEJO (personal) ============================

[ApiController]
[Route("api/admin")]
[Tags("Operación del complejo")]
[Authorize(Roles = $"{Roles.Admin},{Roles.Empleado},{Roles.SuperAdmin}")]
public class OperacionController(ReservaService reservas) : ControllerBase
{
    /// <summary>Complejos en los que trabajo (para el selector del panel).</summary>
    [HttpGet("mis-complejos")]
    public Task<List<ComplejoPersonalDto>> MisComplejos() => reservas.ComplejosDelPersonalAsync(User.IdUsuario(), User.Rol());

    /// <summary>Reservas de un día en el complejo (calendario del panel).</summary>
    [HttpGet("complejos/{id:long}/reservas")]
    public Task<List<ReservaDto>> DelDia(long id, [FromQuery] DateOnly? fecha) =>
        reservas.DelDiaAsync(id, fecha ?? HoraBolivia.Hoy(), User.IdUsuario(), User.Rol());

    /// <summary>Bloqueos de un día en el complejo.</summary>
    [HttpGet("complejos/{id:long}/bloqueos")]
    public Task<List<BloqueoDto>> BloqueosDelDia(long id, [FromQuery] DateOnly? fecha) =>
        reservas.BloqueosDelDiaAsync(id, fecha ?? HoraBolivia.Hoy(), User.IdUsuario(), User.Rol());

    /// <summary>Reserva manual (cliente que llamó o vino en persona). Queda Confirmada.</summary>
    [HttpPost("reservas")]
    public async Task<ActionResult<ReservaDto>> CrearManual(ReservaManualRequest req)
    {
        var r = await reservas.CrearManualAsync(User.IdUsuario(), User.Rol(), req);
        return StatusCode(StatusCodes.Status201Created, r);
    }

    /// <summary>Pagos esperando revisión (comprobantes y reembolsos).</summary>
    [HttpGet("complejos/{id:long}/pagos/pendientes")]
    public Task<List<PagoPendienteDto>> PagosPendientes(long id) =>
        reservas.PagosPendientesAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>Aprueba o rechaza un comprobante. Al aprobar, la reserva pasa a Confirmada.</summary>
    [HttpPatch("pagos/{id:long}/validar")]
    public Task<ReservaDto> ValidarPago(long id, ValidarPagoRequest req) =>
        reservas.ValidarPagoAsync(id, User.IdUsuario(), User.Rol(), req);

    /// <summary>Check-in con el código del ticket (desde 30 min antes). La reserva pasa a Completada.</summary>
    [HttpPost("checkin")]
    public Task<ReservaDto> Checkin(CheckinRequest req) => reservas.CheckinAsync(req.Codigo, User.IdUsuario(), User.Rol());

    /// <summary>Bloquea una cancha. Cancela las reservas que se crucen, con reembolso y aviso al cliente.</summary>
    [HttpPost("bloqueos")]
    public async Task<ActionResult<BloqueoDto>> Bloquear(BloqueoRequest req)
    {
        var b = await reservas.BloquearAsync(User.IdUsuario(), User.Rol(), req);
        return StatusCode(StatusCodes.Status201Created, b);
    }

    /// <summary>Quita un bloqueo: la cancha vuelve a estar libre (los de torneo se liberan desde el torneo).</summary>
    [HttpDelete("bloqueos/{id:long}")]
    public async Task<IActionResult> QuitarBloqueo(long id)
    {
        await reservas.QuitarBloqueoAsync(id, User.IdUsuario(), User.Rol());
        return NoContent();
    }
}

// ============================ NOTIFICACIONES ============================

[ApiController]
[Route("api/notificaciones")]
[Tags("Notificaciones")]
[Authorize]
public class NotificacionesController(CanchaYa.Api.Data.CanchaYaDbContext db) : ControllerBase
{
    public record NotificacionDto(long Id, string Titulo, string Mensaje, bool Leida, DateTimeOffset Fecha);

    /// <summary>Mis últimas 50 notificaciones.</summary>
    [HttpGet]
    public async Task<List<NotificacionDto>> Mias()
    {
        var id = User.IdUsuario();
        var lista = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions.ToListAsync(
            db.Notificaciones.Where(n => n.UsuarioId == id).OrderByDescending(n => n.Fecha).Take(50));
        return lista.Select(n => new NotificacionDto(n.Id, n.Titulo, n.Mensaje, n.Leida, HoraBolivia.AOffset(n.Fecha))).ToList();
    }

    /// <summary>Marca todas mis notificaciones como leídas.</summary>
    [HttpPatch("leer")]
    public async Task<IActionResult> LeerTodas()
    {
        var id = User.IdUsuario();
        var pendientes = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions.ToListAsync(
            db.Notificaciones.Where(n => n.UsuarioId == id && !n.Leida));
        foreach (var n in pendientes) n.Leida = true;
        await db.SaveChangesAsync();
        return NoContent();
    }
}
