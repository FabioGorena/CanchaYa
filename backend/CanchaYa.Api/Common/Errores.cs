using System.Security.Claims;

namespace CanchaYa.Api.Common;

/// <summary>Errores de negocio que se convierten en respuestas HTTP con un mensaje claro.</summary>
public class ErrorNegocio(int status, string mensaje, object? datos = null) : Exception(mensaje)
{
    public int Status { get; } = status;
    /// <summary>Información extra para el cliente (por ejemplo, horarios alternativos en un 409).</summary>
    public object? Datos { get; } = datos;

    public static ErrorNegocio NoEncontrado(string m) => new(StatusCodes.Status404NotFound, m);
    public static ErrorNegocio Prohibido(string m) => new(StatusCodes.Status403Forbidden, m);
    public static ErrorNegocio Conflicto(string m, object? datos = null) => new(StatusCodes.Status409Conflict, m, datos);
    public static ErrorNegocio Invalido(string m) => new(StatusCodes.Status400BadRequest, m);
    public static ErrorNegocio NoAutorizado(string m) => new(StatusCodes.Status401Unauthorized, m);
}

/// <summary>Middleware que captura los errores y responde { "mensaje": "...", "datos": ... }.</summary>
public class ManejoErroresMiddleware(RequestDelegate next, ILogger<ManejoErroresMiddleware> logger)
{
    public async Task InvokeAsync(HttpContext ctx)
    {
        try
        {
            await next(ctx);
        }
        catch (ErrorNegocio ex)
        {
            ctx.Response.StatusCode = ex.Status;
            if (ex.Datos is null)
                await ctx.Response.WriteAsJsonAsync(new { mensaje = ex.Message });
            else
                await ctx.Response.WriteAsJsonAsync(new { mensaje = ex.Message, datos = ex.Datos });
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Error no controlado");
            ctx.Response.StatusCode = StatusCodes.Status500InternalServerError;
            await ctx.Response.WriteAsJsonAsync(new { mensaje = "Ocurrió un error inesperado en el servidor." });
        }
    }
}

public static class ClaimsExtensions
{
    public static long IdUsuario(this ClaimsPrincipal user) =>
        long.Parse(user.FindFirst(ClaimTypes.NameIdentifier)?.Value
                   ?? throw ErrorNegocio.NoAutorizado("Token sin identificador de usuario."));

    public static string Rol(this ClaimsPrincipal user) =>
        user.FindFirst(ClaimTypes.Role)?.Value ?? "";
}

/// <summary>
/// Bolivia usa UTC-4 todo el año (sin horario de verano). En la base todo se guarda en UTC;
/// los horarios de atención y las tarifas están en hora local.
/// </summary>
public static class HoraBolivia
{
    public static readonly TimeSpan Offset = TimeSpan.FromHours(-4);

    /// <summary>Fecha y hora local de Bolivia → instante UTC.</summary>
    public static DateTime AUtc(DateOnly fecha, TimeOnly hora) =>
        DateTime.SpecifyKind(fecha.ToDateTime(hora) - Offset, DateTimeKind.Utc);

    /// <summary>Instante UTC → fecha y hora local (sin zona).</summary>
    public static DateTime ALocal(DateTime utc) =>
        DateTime.SpecifyKind(utc.ToUniversalTime() + Offset, DateTimeKind.Unspecified);

    /// <summary>Instante UTC → DateTimeOffset con -04:00, para las respuestas JSON.</summary>
    public static DateTimeOffset AOffset(DateTime utc) => new(ALocal(utc), Offset);

    public static DateTimeOffset? AOffset(DateTime? utc) => utc is null ? null : AOffset(utc.Value);

    public static DateOnly Hoy() => DateOnly.FromDateTime(ALocal(DateTime.UtcNow));
}
