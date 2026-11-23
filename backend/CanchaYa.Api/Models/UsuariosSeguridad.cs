namespace CanchaYa.Api.Models;

// ===== Grupo 1: Usuarios y seguridad =====

public static class Roles
{
    public const string Cliente = "cliente";
    public const string Admin = "admin";
    public const string Empleado = "empleado";
    public const string SuperAdmin = "superadmin";
}

public class Usuario
{
    public long Id { get; set; }
    public string Nombre { get; set; } = "";
    public string Email { get; set; } = "";
    public string? Telefono { get; set; }
    public string PasswordHash { get; set; } = "";
    public string Rol { get; set; } = Roles.Cliente;
    public int Inasistencias { get; set; }
    public string? FotoUrl { get; set; }
    public bool Activo { get; set; } = true;
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public List<Complejo> Complejos { get; set; } = new();          // como propietario
    public List<EmpleadoComplejo> Empleos { get; set; } = new();    // como empleado
    public List<RefreshToken> RefreshTokens { get; set; } = new();
    public List<Notificacion> Notificaciones { get; set; } = new();
    public List<Reserva> Reservas { get; set; } = new();
}

public class RefreshToken
{
    public long Id { get; set; }
    public long UsuarioId { get; set; }
    public string TokenHash { get; set; } = "";
    public DateTime ExpiraEn { get; set; }
    public bool Revocado { get; set; }
    public DateTime CreadoEn { get; set; } = DateTime.UtcNow;

    public Usuario Usuario { get; set; } = null!;
}

public class Notificacion
{
    public long Id { get; set; }
    public long UsuarioId { get; set; }
    public string Titulo { get; set; } = "";
    public string Mensaje { get; set; } = "";
    public bool Leida { get; set; }
    public DateTime Fecha { get; set; } = DateTime.UtcNow;

    public Usuario Usuario { get; set; } = null!;
}

public class EmpleadoComplejo
{
    public long UsuarioId { get; set; }
    public long ComplejoId { get; set; }
    public string Permiso { get; set; } = "recepcion";

    public Usuario Usuario { get; set; } = null!;
    public Complejo Complejo { get; set; } = null!;
}
