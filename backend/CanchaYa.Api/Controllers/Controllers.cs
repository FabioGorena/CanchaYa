using System.Security.Claims;
using CanchaYa.Api.Common;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using CanchaYa.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CanchaYa.Api.Controllers;

// ============================ AUTENTICACION ============================

[ApiController]
[Route("api/auth")]
[Tags("Autenticación")]
public class AuthController(IAuthService auth) : ControllerBase
{
    /// <summary>Registra un cliente, o un dueño de complejo si EsPropietario = true.</summary>
    [HttpPost("register")]
    [ProducesResponseType<AuthResponse>(StatusCodes.Status201Created)]
    public async Task<ActionResult<AuthResponse>> Registrar(RegistroRequest req)
    {
        var r = await auth.RegistrarAsync(req);
        return StatusCode(StatusCodes.Status201Created, r);
    }

    /// <summary>Inicia sesión y devuelve el token JWT.</summary>
    [HttpPost("login")]
    public Task<AuthResponse> Login(LoginRequest req) => auth.LoginAsync(req);

    /// <summary>Datos del usuario autenticado.</summary>
    [Authorize]
    [HttpGet("me")]
    public Task<UsuarioDto> Perfil() => auth.PerfilAsync(User.IdUsuario());

    /// <summary>Actualiza nombre, teléfono y foto de perfil.</summary>
    [Authorize]
    [HttpPut("me")]
    public Task<UsuarioDto> ActualizarPerfil(PerfilRequest req) => auth.ActualizarPerfilAsync(User.IdUsuario(), req);
}

// ============================ DEPORTES ============================

[ApiController]
[Route("api/deportes")]
[Tags("Deportes")]
public class DeportesController(IDeporteService deportes) : ControllerBase
{
    /// <summary>Catálogo de deportes (público).</summary>
    [HttpGet]
    public Task<List<DeporteDto>> Listar() => deportes.ListarAsync();

    [Authorize(Roles = Roles.SuperAdmin)]
    [HttpPost]
    public async Task<ActionResult<DeporteDto>> Crear(DeporteRequest req)
    {
        var d = await deportes.CrearAsync(req);
        return StatusCode(StatusCodes.Status201Created, d);
    }

    [Authorize(Roles = Roles.SuperAdmin)]
    [HttpPut("{id:long}")]
    public Task<DeporteDto> Actualizar(long id, DeporteRequest req) => deportes.ActualizarAsync(id, req);

    [Authorize(Roles = Roles.SuperAdmin)]
    [HttpDelete("{id:long}")]
    public async Task<IActionResult> Eliminar(long id)
    {
        await deportes.EliminarAsync(id);
        return NoContent();
    }
}

// ============================ COMPLEJOS (publico) ============================

[ApiController]
[Route("api/complejos")]
[Tags("Complejos")]
public class ComplejosController(IComplejoService complejos, ReservaService reservas) : ControllerBase
{
    /// <summary>
    /// Complejos aprobados para el mapa. Con lat/lng se ordenan por distancia.
    /// Filtros: deporte, radio en km, precio máximo por hora y, con fecha + hora (HH:mm), solo los que tienen una cancha libre.
    /// </summary>
    [HttpGet]
    public async Task<List<ComplejoResumenDto>> Buscar(
        [FromQuery] long? deporteId, [FromQuery] double? lat, [FromQuery] double? lng, [FromQuery] double? radioKm,
        [FromQuery] decimal? precioMax, [FromQuery] DateOnly? fecha, [FromQuery] TimeOnly? hora)
    {
        var lista = await complejos.BuscarAsync(deporteId, lat, lng, radioKm);
        if (precioMax is not null)
            lista = lista.Where(c => c.PrecioDesde is not null && c.PrecioDesde <= precioMax).ToList();
        if (fecha is not null && hora is not null && lista.Count > 0)
        {
            var libres = await reservas.ComplejosLibresAsync(lista.Select(c => c.Id).ToList(), fecha.Value, hora.Value, deporteId);
            lista = lista.Where(c => libres.Contains(c.Id)).ToList();
        }
        return lista;
    }

    /// <summary>Reseñas del complejo (solo de clientes que jugaron ahí).</summary>
    [HttpGet("{id:long}/resenas")]
    public Task<List<ResenaDto>> Resenas(long id) => complejos.ResenasAsync(id, 50);

    /// <summary>Detalle del complejo con su plano y sus canchas (incluye canchas padre/hija y deportes).</summary>
    [HttpGet("{id:long}")]
    public Task<ComplejoDetalleDto> Detalle(long id)
    {
        long? usuarioId = User.Identity?.IsAuthenticated == true ? User.IdUsuario() : null;
        return complejos.DetalleAsync(id, usuarioId, User.FindFirst(ClaimTypes.Role)?.Value);
    }
}

// ============================ COMPLEJOS (administracion) ============================

[ApiController]
[Route("api/admin/complejos")]
[Tags("Administración de complejos")]
[Authorize(Roles = $"{Roles.Admin},{Roles.SuperAdmin}")]
public class AdminComplejosController(IComplejoService complejos) : ControllerBase
{
    /// <summary>Complejos del administrador autenticado (incluye pendientes).</summary>
    [HttpGet("mios")]
    public Task<List<ComplejoResumenDto>> Mios() => complejos.MisComplejosAsync(User.IdUsuario());

    /// <summary>Registra un complejo nuevo. Queda pendiente hasta que el superadmin lo apruebe.</summary>
    [HttpPost]
    public async Task<ActionResult<ComplejoDetalleDto>> Crear(ComplejoRequest req)
    {
        var c = await complejos.CrearAsync(User.IdUsuario(), req);
        return CreatedAtAction(nameof(ComplejosController.Detalle), "Complejos", new { id = c.Id }, c);
    }

    /// <summary>Modifica un complejo. Devuelve 403 si el complejo no es del usuario.</summary>
    [HttpPut("{id:long}")]
    public Task<ComplejoDetalleDto> Actualizar(long id, ComplejoRequest req) =>
        complejos.ActualizarAsync(id, User.IdUsuario(), (User.FindFirst(ClaimTypes.Role)?.Value ?? ""), req);

    /// <summary>Guarda las posiciones de las canchas dibujadas en el editor del plano.</summary>
    [HttpPut("{id:long}/plano")]
    public Task<ComplejoDetalleDto> GuardarPlano(long id, PlanoUpdateRequest req) =>
        complejos.GuardarPlanoAsync(id, User.IdUsuario(), User.FindFirst(ClaimTypes.Role)?.Value ?? "", req);

    /// <summary>Complejos esperando aprobación (solo superadmin).</summary>
    [Authorize(Roles = Roles.SuperAdmin)]
    [HttpGet("pendientes")]
    public Task<List<ComplejoResumenDto>> Pendientes() => complejos.PendientesAsync();

    /// <summary>Aprueba o suspende un complejo (solo superadmin). Valores: aprobado, suspendido, pendiente.</summary>
    [Authorize(Roles = Roles.SuperAdmin)]
    [HttpPatch("{id:long}/estado")]
    public async Task<IActionResult> CambiarEstado(long id, [FromQuery] string estado)
    {
        await complejos.CambiarEstadoAsync(id, estado);
        return NoContent();
    }
}

// ============================ CANCHAS Y EQUIPO (administracion) ============================

[ApiController]
[Route("api/admin")]
[Tags("Canchas y equipo")]
[Authorize(Roles = $"{Roles.Admin},{Roles.Empleado},{Roles.SuperAdmin}")]   // los cambios los valida el servicio: solo el dueño
public class AdminCanchasController(CanchaService canchas) : ControllerBase
{
    private string Rol => User.FindFirst(ClaimTypes.Role)?.Value ?? "";

    /// <summary>Datos de una cancha con su horario, tarifas especiales y cuántas reservas tiene por delante.</summary>
    [HttpGet("canchas/{id:long}")]
    public Task<CanchaAdminDto> Detalle(long id) => canchas.DetalleAsync(id, User.IdUsuario(), Rol);

    /// <summary>Crea una cancha (puede ser división de otra con padreId). Se le copia el horario de las demás.</summary>
    [HttpPost("complejos/{complejoId:long}/canchas")]
    public async Task<ActionResult<CanchaAdminDto>> Crear(long complejoId, CanchaRequest req)
    {
        var c = await canchas.CrearAsync(complejoId, User.IdUsuario(), Rol, req);
        return CreatedAtAction(nameof(Detalle), new { id = c.Cancha.Id }, c);
    }

    /// <summary>Edita nombre, superficie, cancha madre y deportes con su precio base.</summary>
    [HttpPut("canchas/{id:long}")]
    public Task<CanchaAdminDto> Actualizar(long id, CanchaRequest req) => canchas.ActualizarAsync(id, User.IdUsuario(), Rol, req);

    /// <summary>Da de baja la cancha. Se rechaza si tiene divisiones o reservas futuras.</summary>
    [HttpDelete("canchas/{id:long}")]
    public async Task<IActionResult> Eliminar(long id)
    {
        await canchas.EliminarAsync(id, User.IdUsuario(), Rol);
        return NoContent();
    }

    /// <summary>Reemplaza el horario semanal (los días que no se envían quedan cerrados).</summary>
    [HttpPut("canchas/{id:long}/horarios")]
    public Task<CanchaAdminDto> Horarios(long id, List<HorarioDto> horarios, [FromQuery] bool aplicarATodas = false) =>
        canchas.GuardarHorariosAsync(id, User.IdUsuario(), Rol, horarios, aplicarATodas);

    /// <summary>Reemplaza las tarifas especiales por día y hora (noche, fin de semana, feriados).</summary>
    [HttpPut("canchas/{id:long}/tarifas")]
    public Task<CanchaAdminDto> Tarifas(long id, List<TarifaDto> tarifas) => canchas.GuardarTarifasAsync(id, User.IdUsuario(), Rol, tarifas);

    /// <summary>Personal del complejo.</summary>
    [HttpGet("complejos/{complejoId:long}/empleados")]
    public Task<List<EmpleadoDto>> Empleados(long complejoId) => canchas.EmpleadosAsync(complejoId, User.IdUsuario(), Rol);

    /// <summary>Agrega a una persona (que ya tiene cuenta) al personal del complejo.</summary>
    [HttpPost("complejos/{complejoId:long}/empleados")]
    public Task<EmpleadoDto> AgregarEmpleado(long complejoId, EmpleadoRequest req) => canchas.AgregarEmpleadoAsync(complejoId, User.IdUsuario(), Rol, req);

    /// <summary>Quita a una persona del personal.</summary>
    [HttpDelete("complejos/{complejoId:long}/empleados/{usuarioId:long}")]
    public async Task<IActionResult> QuitarEmpleado(long complejoId, long usuarioId)
    {
        await canchas.QuitarEmpleadoAsync(complejoId, usuarioId, User.IdUsuario(), Rol);
        return NoContent();
    }
}

// ============================ ARCHIVOS ============================

[ApiController]
[Route("api/archivos")]
[Tags("Archivos")]
[Authorize]
public class ArchivosController(IWebHostEnvironment env) : ControllerBase
{
    private const long MaxBytes = 5 * 1024 * 1024;

    /// <summary>
    /// Sube una imagen (comprobante de pago o QR de cobro) y devuelve su URL pública.
    /// Solo JPG, PNG o WEBP de hasta 5 MB; el tipo se verifica por el contenido, no por el nombre.
    /// </summary>
    [HttpPost]
    [RequestSizeLimit(MaxBytes + 1024)]
    public async Task<ActionResult<ArchivoDto>> Subir(IFormFile archivo)
    {
        if (archivo is null || archivo.Length == 0) throw ErrorNegocio.Invalido("Adjunta una imagen.");
        if (archivo.Length > MaxBytes) throw ErrorNegocio.Invalido("La imagen pesa más de 5 MB.");

        var cabecera = new byte[12];
        await using (var s = archivo.OpenReadStream()) _ = await s.ReadAsync(cabecera);
        var ext = cabecera switch
        {
            [0xFF, 0xD8, 0xFF, ..] => ".jpg",
            [0x89, 0x50, 0x4E, 0x47, ..] => ".png",
            [0x52, 0x49, 0x46, 0x46, _, _, _, _, 0x57, 0x45, 0x42, 0x50] => ".webp",
            _ => throw ErrorNegocio.Invalido("Solo se aceptan imágenes JPG, PNG o WEBP."),
        };

        var nombre = $"{Guid.NewGuid():N}{ext}";
        var ruta = Path.Combine(env.ContentRootPath, "wwwroot", "subidas", nombre);
        await using (var destino = System.IO.File.Create(ruta))
        await using (var origen = archivo.OpenReadStream())
            await origen.CopyToAsync(destino);

        return new ArchivoDto($"{Request.Scheme}://{Request.Host}/subidas/{nombre}");
    }
}

// ============================ COBRO DE LA PLATAFORMA ============================

[ApiController]
[Route("api/admin")]
[Tags("Cuenta con CanchaYa")]
[Authorize(Roles = $"{Roles.Admin},{Roles.SuperAdmin}")]
public class CuentaComplejoController(CobroService cobros) : ControllerBase
{
    private string Rol => User.FindFirst(ClaimTypes.Role)?.Value ?? "";

    /// <summary>Comisiones acumuladas, liquidaciones y QR de CanchaYa para pagar.</summary>
    [HttpGet("complejos/{complejoId:long}/cuenta")]
    public Task<CuentaComplejoDto> Cuenta(long complejoId) => cobros.CuentaAsync(complejoId, User.IdUsuario(), Rol);

    /// <summary>Sube el comprobante del pago de una liquidación.</summary>
    [HttpPost("liquidaciones/{id:long}/comprobante")]
    public Task<LiquidacionDto> Comprobante(long id, ComprobanteLiquidacionRequest req) =>
        cobros.EnviarComprobanteAsync(id, User.IdUsuario(), Rol, req.ComprobanteUrl);
}

[ApiController]
[Route("api/super")]
[Tags("Cobros (superadmin)")]
[Authorize(Roles = Roles.SuperAdmin)]
public class CobrosController(CobroService cobros) : ControllerBase
{
    /// <summary>Lo que debe cada complejo y los pagos por revisar.</summary>
    [HttpGet("cobros")]
    public Task<CobrosResumenDto> Resumen() => cobros.ResumenAsync();

    /// <summary>Hace el corte: agrupa las comisiones pendientes en liquidaciones (de un complejo o de todos).</summary>
    [HttpPost("liquidaciones")]
    public Task<List<LiquidacionDto>> Generar(GenerarLiquidacionRequest req) => cobros.GenerarAsync(req);

    /// <summary>Confirma o rechaza el pago de una liquidación.</summary>
    [HttpPatch("liquidaciones/{id:long}")]
    public Task<LiquidacionDto> Revisar(long id, RevisarLiquidacionRequest req) => cobros.RevisarAsync(id, req);

    /// <summary>Cambia el porcentaje de comisión de un complejo (aplica a las próximas reservas).</summary>
    [HttpPut("complejos/{id:long}/comision")]
    public async Task<IActionResult> Comision(long id, ComisionRequest req)
    {
        await cobros.CambiarComisionAsync(id, req.Porcentaje);
        return NoContent();
    }

    [HttpGet("parametros")]
    public Task<ParametrosDto> Parametros() => cobros.ParametrosAsync();

    [HttpPut("parametros")]
    public Task<ParametrosDto> GuardarParametros(ParametrosDto req) => cobros.GuardarParametrosAsync(req);
}

// ============================ REPORTES ============================

[ApiController]
[Route("api/admin/complejos/{complejoId:long}/reportes")]
[Tags("Reportes")]
[Authorize(Roles = $"{Roles.Admin},{Roles.SuperAdmin}")]
public class ReportesController(ReporteService reportes) : ControllerBase
{
    /// <summary>Ingresos, ocupación por cancha, horas pico y muertas, deportes y clientes frecuentes en un rango de fechas.</summary>
    [HttpGet]
    public Task<ReporteDto> Get(long complejoId, [FromQuery] DateOnly? desde, [FromQuery] DateOnly? hasta)
    {
        var h = hasta ?? HoraBolivia.Hoy();
        return reportes.GenerarAsync(complejoId, User.IdUsuario(), User.FindFirst(ClaimTypes.Role)?.Value ?? "", desde ?? h.AddDays(-29), h);
    }
}
