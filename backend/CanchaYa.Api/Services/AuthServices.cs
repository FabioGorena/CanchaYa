using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;

namespace CanchaYa.Api.Services;

public class JwtOptions
{
    public string Key { get; set; } = "";
    public string Issuer { get; set; } = "CanchaYa";
    public string Audience { get; set; } = "CanchaYa";
    public int MinutosExpiracion { get; set; } = 120;
}

public interface ITokenService
{
    (string token, DateTime expira) Generar(Usuario usuario);
}

public class TokenService(IOptions<JwtOptions> opciones) : ITokenService
{
    private readonly JwtOptions _op = opciones.Value;

    public (string token, DateTime expira) Generar(Usuario usuario)
    {
        var expira = DateTime.UtcNow.AddMinutes(_op.MinutosExpiracion);
        var claims = new[]
        {
            new Claim(ClaimTypes.NameIdentifier, usuario.Id.ToString()),
            new Claim(ClaimTypes.Email, usuario.Email),
            new Claim(ClaimTypes.Name, usuario.Nombre),
            new Claim(ClaimTypes.Role, usuario.Rol),
        };
        var credenciales = new SigningCredentials(
            new SymmetricSecurityKey(Encoding.UTF8.GetBytes(_op.Key)), SecurityAlgorithms.HmacSha256);

        var jwt = new JwtSecurityToken(_op.Issuer, _op.Audience, claims,
            expires: expira, signingCredentials: credenciales);
        return (new JwtSecurityTokenHandler().WriteToken(jwt), expira);
    }
}

public interface IAuthService
{
    Task<AuthResponse> RegistrarAsync(RegistroRequest req);
    Task<AuthResponse> LoginAsync(LoginRequest req);
    Task<UsuarioDto> PerfilAsync(long usuarioId);
    Task<UsuarioDto> ActualizarPerfilAsync(long usuarioId, PerfilRequest req);
}

public class AuthService(CanchaYaDbContext db, ITokenService tokens) : IAuthService
{
    public async Task<AuthResponse> RegistrarAsync(RegistroRequest req)
    {
        var email = req.Email.Trim().ToLowerInvariant();
        if (await db.Usuarios.AnyAsync(u => u.Email == email))
            throw ErrorNegocio.Conflicto("Ya existe una cuenta con ese correo.");

        var usuario = new Usuario
        {
            Nombre = req.Nombre.Trim(),
            Email = email,
            Telefono = req.Telefono,
            PasswordHash = BCrypt.Net.BCrypt.HashPassword(req.Password, workFactor: 11),
            // Nadie puede registrarse como superadmin o empleado desde la API publica
            Rol = req.EsPropietario ? Roles.Admin : Roles.Cliente,
        };
        db.Usuarios.Add(usuario);
        await db.SaveChangesAsync();
        return Respuesta(usuario);
    }

    public async Task<AuthResponse> LoginAsync(LoginRequest req)
    {
        var email = req.Email.Trim().ToLowerInvariant();
        var usuario = await db.Usuarios.FirstOrDefaultAsync(u => u.Email == email);

        // Mismo mensaje en ambos casos para no revelar que correos existen
        if (usuario is null || !BCrypt.Net.BCrypt.Verify(req.Password, usuario.PasswordHash))
            throw ErrorNegocio.NoAutorizado("Correo o contraseña incorrectos.");
        if (!usuario.Activo)
            throw ErrorNegocio.Prohibido("La cuenta está desactivada.");

        return Respuesta(usuario);
    }

    public async Task<UsuarioDto> PerfilAsync(long usuarioId)
    {
        var u = await db.Usuarios.FindAsync(usuarioId)
                ?? throw ErrorNegocio.NoEncontrado("Usuario no encontrado.");
        return ADto(u);
    }

    public async Task<UsuarioDto> ActualizarPerfilAsync(long usuarioId, PerfilRequest req)
    {
        var u = await db.Usuarios.FindAsync(usuarioId)
                ?? throw ErrorNegocio.NoEncontrado("Usuario no encontrado.");
        u.Nombre = req.Nombre.Trim();
        u.Telefono = string.IsNullOrWhiteSpace(req.Telefono) ? null : req.Telefono.Trim();
        u.FotoUrl = string.IsNullOrWhiteSpace(req.FotoUrl) ? null : req.FotoUrl;
        await db.SaveChangesAsync();
        return ADto(u);
    }

    private AuthResponse Respuesta(Usuario u)
    {
        var (token, expira) = tokens.Generar(u);
        return new AuthResponse(token, expira, ADto(u));
    }

    private static UsuarioDto ADto(Usuario u) =>
        new(u.Id, u.Nombre, u.Email, u.Telefono, u.Rol, u.Inasistencias, u.FotoUrl);
}
