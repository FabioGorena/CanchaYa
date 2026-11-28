using System.Security.Claims;
using CanchaYa.Api.Common;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CanchaYa.Api.Controllers;

/// <summary>Torneos por equipos: inscripción abierta, llaves, liga y grupos.</summary>
[ApiController]
[Route("api/torneos")]
[Tags("Torneos")]
public class TorneosController(TorneoService torneos) : ControllerBase
{
    private long? Yo => User.Identity?.IsAuthenticated == true ? User.IdUsuario() : null;
    private string? MiRol => User.Identity?.IsAuthenticated == true ? User.Rol() : null;

    /// <summary>Torneos públicos (inscripciones abiertas, en juego y terminados hace poco).</summary>
    [HttpGet]
    public Task<List<TorneoResumenDto>> Listar([FromQuery] long? deporteId, [FromQuery] long? complejoId) =>
        torneos.ListarAsync(Yo, deporteId, complejoId);

    /// <summary>Los torneos que organizo y en los que juego.</summary>
    [Authorize]
    [HttpGet("mios")]
    public Task<List<TorneoResumenDto>> Mios() => torneos.MiosAsync(User.IdUsuario());

    /// <summary>Invitaciones a equipos que recibí y todavía no respondo.</summary>
    [Authorize]
    [HttpGet("invitaciones")]
    public Task<List<InvitacionDto>> Invitaciones() => torneos.MisInvitacionesAsync(User.IdUsuario());

    [Authorize]
    [HttpPost("invitaciones/{invitacionId:long}/responder")]
    public Task<TorneoDetalleDto> ResponderInvitacion(long invitacionId, ResponderInvitacionRequest req) =>
        torneos.ResponderInvitacionAsync(invitacionId, User.IdUsuario(), User.Rol(), req);

    /// <summary>Buscar jugadores para invitar a mi equipo (por nombre o correo exacto).</summary>
    [Authorize]
    [HttpGet("{id:long}/candidatos")]
    public Task<List<CandidatoDto>> Candidatos(long id, [FromQuery] string q) => torneos.CandidatosAsync(id, User.IdUsuario(), q);

    [Authorize]
    [HttpPost("{id:long}/invitar")]
    public Task<TorneoDetalleDto> Invitar(long id, InvitarRequest req) => torneos.InvitarAsync(id, User.IdUsuario(), User.Rol(), req);

    /// <summary>Detalle: equipos, fixture o llave y tabla de posiciones.</summary>
    [HttpGet("{id:long}")]
    public Task<TorneoDetalleDto> Detalle(long id) => torneos.DetalleAsync(id, Yo, MiRol);

    /// <summary>Crear (el complejo) o proponer (un usuario) un torneo.</summary>
    [Authorize]
    [HttpPost]
    public Task<TorneoDetalleDto> Crear(TorneoRequest req) => torneos.CrearAsync(User.IdUsuario(), User.Rol(), req);

    /// <summary>El complejo acepta o rechaza una propuesta de torneo.</summary>
    [Authorize]
    [HttpPost("{id:long}/responder")]
    public Task<TorneoDetalleDto> Responder(long id, ResponderTorneoRequest req) => torneos.ResponderAsync(id, User.IdUsuario(), User.Rol(), req);

    [Authorize]
    [HttpPost("{id:long}/cancelar")]
    public Task<TorneoDetalleDto> Cancelar(long id) => torneos.CancelarAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>Inscribe un equipo nuevo con el usuario como capitán. Si el cupo está lleno queda en lista de espera.</summary>
    [Authorize]
    [HttpPost("{id:long}/equipos")]
    public Task<TorneoDetalleDto> Inscribir(long id, EquipoRequest req) => torneos.InscribirAsync(id, User.IdUsuario(), User.Rol(), req);

    /// <summary>Se une a un equipo con el código de 6 letras que compartió el capitán.</summary>
    [Authorize]
    [HttpPost("unirse")]
    public Task<TorneoDetalleDto> Unirse(UnirseRequest req) => torneos.UnirseAsync(User.IdUsuario(), User.Rol(), req);

    [Authorize]
    [HttpPost("{id:long}/salir")]
    public Task<TorneoDetalleDto> Salir(long id) => torneos.SalirAsync(id, User.IdUsuario(), User.Rol());

    [Authorize]
    [HttpDelete("{id:long}/equipos/{equipoId:long}")]
    public Task<TorneoDetalleDto> Retirar(long id, long equipoId) => torneos.RetirarEquipoAsync(id, equipoId, User.IdUsuario(), User.Rol());

    /// <summary>El equipo sube el comprobante del pago de la inscripción (al QR del complejo).</summary>
    [Authorize]
    [HttpPost("{id:long}/equipos/{equipoId:long}/comprobante")]
    public Task<TorneoDetalleDto> Comprobante(long id, long equipoId, ComprobanteInscripcionRequest req) =>
        torneos.ComprobanteAsync(id, equipoId, User.IdUsuario(), User.Rol(), req);

    /// <summary>El complejo confirma o rechaza el pago de un equipo.</summary>
    [Authorize]
    [HttpPost("{id:long}/equipos/{equipoId:long}/pago")]
    public Task<TorneoDetalleDto> RevisarPago(long id, long equipoId, RevisarPagoRequest req) =>
        torneos.RevisarPagoAsync(id, equipoId, User.IdUsuario(), User.Rol(), req);

    /// <summary>El complejo marca que devolvió la inscripción.</summary>
    [Authorize]
    [HttpPost("{id:long}/equipos/{equipoId:long}/reembolsado")]
    public Task<TorneoDetalleDto> Reembolsado(long id, long equipoId) => torneos.ReembolsadoAsync(id, equipoId, User.IdUsuario(), User.Rol());

    /// <summary>El complejo marca que le pagó al organizador su parte.</summary>
    [Authorize]
    [HttpPost("{id:long}/pagar-organizador")]
    public Task<TorneoDetalleDto> PagarOrganizador(long id) => torneos.PagarOrganizadorAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>El organizador confirma que recibió su parte.</summary>
    [Authorize]
    [HttpPost("{id:long}/recibi-pago")]
    public Task<TorneoDetalleDto> RecibiPago(long id) => torneos.RecibiOrganizadorAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>Qué canchas están libres para un horario de torneo (para elegirlas al crear o aceptar).</summary>
    [Authorize]
    [HttpPost("disponibilidad")]
    public Task<List<CanchaDisponibleDto>> Disponibilidad(DisponibilidadRequest req) => torneos.DisponibilidadAsync(req);

    /// <summary>El complejo elige o cambia las canchas apartadas para el torneo.</summary>
    [Authorize]
    [HttpPut("{id:long}/horario")]
    public Task<TorneoDetalleDto> Horario(long id, HorarioRequest req) => torneos.CambiarHorarioAsync(id, User.IdUsuario(), User.Rol(), req);

    /// <summary>Cierra inscripciones, sortea y arma el fixture.</summary>
    [Authorize]
    [HttpPost("{id:long}/iniciar")]
    public Task<TorneoDetalleDto> Iniciar(long id) => torneos.IniciarAsync(id, User.IdUsuario(), User.Rol());

    /// <summary>El complejo asigna cancha y hora al partido (la cancha queda apartada).</summary>
    [Authorize]
    [HttpPut("{id:long}/partidos/{partidoId:long}/programar")]
    public Task<TorneoDetalleDto> Programar(long id, long partidoId, ProgramarPartidoRequest req) =>
        torneos.ProgramarAsync(id, partidoId, User.IdUsuario(), User.Rol(), req);

    /// <summary>Carga el resultado. En la llave el ganador pasa solo a la siguiente ronda.</summary>
    [Authorize]
    [HttpPut("{id:long}/partidos/{partidoId:long}/resultado")]
    public Task<TorneoDetalleDto> Resultado(long id, long partidoId, ResultadoRequest req) =>
        torneos.ResultadoAsync(id, partidoId, User.IdUsuario(), User.Rol(), req);
}

/// <summary>Torneos del complejo (incluye las solicitudes por responder).</summary>
[ApiController]
[Authorize]
[Route("api/admin/complejos/{complejoId:long}/torneos")]
[Tags("Torneos")]
public class TorneosComplejoController(TorneoService torneos) : ControllerBase
{
    [HttpGet]
    public Task<List<TorneoResumenDto>> Listar(long complejoId) => torneos.DelComplejoAsync(complejoId, User.IdUsuario(), User.Rol());
}
