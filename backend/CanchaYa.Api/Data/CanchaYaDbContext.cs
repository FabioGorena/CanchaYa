using System.Text.RegularExpressions;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Data;

/// <summary>
/// Contexto de EF Core. La base se crea con database/01_esquema.sql (database-first),
/// porque el EXCLUDE anti-choques y los CHECK se definen directamente en PostgreSQL.
/// </summary>
public class CanchaYaDbContext(DbContextOptions<CanchaYaDbContext> options) : DbContext(options)
{
    // 1) Usuarios y seguridad
    public DbSet<Usuario> Usuarios => Set<Usuario>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<Notificacion> Notificaciones => Set<Notificacion>();
    public DbSet<EmpleadoComplejo> EmpleadosComplejo => Set<EmpleadoComplejo>();

    // 2) Complejos y canchas
    public DbSet<Complejo> Complejos => Set<Complejo>();
    public DbSet<PlanoComplejo> PlanosComplejo => Set<PlanoComplejo>();
    public DbSet<Deporte> Deportes => Set<Deporte>();
    public DbSet<Cancha> Canchas => Set<Cancha>();
    public DbSet<CanchaDeporte> CanchasDeporte => Set<CanchaDeporte>();
    public DbSet<Foto> Fotos => Set<Foto>();
    public DbSet<ElementoPlano> ElementosPlano => Set<ElementoPlano>();

    // 3) Horarios y precios
    public DbSet<HorarioAtencion> HorariosAtencion => Set<HorarioAtencion>();
    public DbSet<Tarifa> Tarifas => Set<Tarifa>();
    public DbSet<Feriado> Feriados => Set<Feriado>();

    // 4) Reservas y pagos
    public DbSet<SerieReserva> SeriesReserva => Set<SerieReserva>();
    public DbSet<Reserva> Reservas => Set<Reserva>();
    public DbSet<Bloqueo> Bloqueos => Set<Bloqueo>();
    public DbSet<Ocupacion> Ocupaciones => Set<Ocupacion>();
    public DbSet<Pago> Pagos => Set<Pago>();
    public DbSet<Resena> Resenas => Set<Resena>();
    public DbSet<Parametro> Parametros => Set<Parametro>();
    public DbSet<Comision> Comisiones => Set<Comision>();
    public DbSet<Liquidacion> Liquidaciones => Set<Liquidacion>();

    // 6) Torneos
    public DbSet<Torneo> Torneos => Set<Torneo>();
    public DbSet<Equipo> Equipos => Set<Equipo>();
    public DbSet<EquipoMiembro> EquiposMiembro => Set<EquipoMiembro>();
    public DbSet<Partido> Partidos => Set<Partido>();
    public DbSet<InvitacionEquipo> Invitaciones => Set<InvitacionEquipo>();

    protected override void OnModelCreating(ModelBuilder mb)
    {
        mb.Entity<Usuario>().HasIndex(u => u.Email).IsUnique();

        // Torneos: hay varias relaciones entre las mismas tablas, se dicen explícitas
        mb.Entity<Torneo>().HasMany(t => t.Equipos).WithOne(e => e.Torneo).HasForeignKey(e => e.TorneoId);
        mb.Entity<Torneo>().HasOne(t => t.Campeon).WithMany().HasForeignKey(t => t.CampeonId);
        mb.Entity<Torneo>().HasMany(t => t.Partidos).WithOne(p => p.Torneo).HasForeignKey(p => p.TorneoId);
        mb.Entity<Torneo>().HasOne(t => t.Organizador).WithMany().HasForeignKey(t => t.OrganizadorId);
        mb.Entity<Equipo>().HasOne(e => e.Capitan).WithMany().HasForeignKey(e => e.CapitanId);
        mb.Entity<Equipo>().Property(e => e.Codigo).IsFixedLength();
        mb.Entity<Equipo>().Property(e => e.Grupo).IsFixedLength();
        mb.Entity<InvitacionEquipo>().HasOne(i => i.Equipo).WithMany().HasForeignKey(i => i.EquipoId);
        mb.Entity<InvitacionEquipo>().HasOne(i => i.Usuario).WithMany().HasForeignKey(i => i.UsuarioId);
        mb.Entity<InvitacionEquipo>().HasOne(i => i.Invitador).WithMany().HasForeignKey(i => i.InvitadoPor);
        mb.Entity<EquipoMiembro>().HasKey(m => new { m.EquipoId, m.UsuarioId });
        mb.Entity<EquipoMiembro>().HasOne(m => m.Equipo).WithMany(e => e.Miembros).HasForeignKey(m => m.EquipoId);
        mb.Entity<EquipoMiembro>().HasOne(m => m.Usuario).WithMany().HasForeignKey(m => m.UsuarioId);
        mb.Entity<Partido>().HasOne(p => p.Local).WithMany().HasForeignKey(p => p.LocalId);
        mb.Entity<Partido>().HasOne(p => p.Visita).WithMany().HasForeignKey(p => p.VisitaId);
        mb.Entity<Partido>().HasOne(p => p.Ganador).WithMany().HasForeignKey(p => p.GanadorId);
        mb.Entity<Partido>().HasOne(p => p.Siguiente).WithMany().HasForeignKey(p => p.SiguienteId);
        mb.Entity<Partido>().Property(p => p.Grupo).IsFixedLength();

        mb.Entity<Complejo>()
            .HasOne(c => c.Propietario).WithMany(u => u.Complejos)
            .HasForeignKey(c => c.PropietarioId);

        mb.Entity<Complejo>()
            .HasOne(c => c.Plano).WithOne(p => p.Complejo)
            .HasForeignKey<PlanoComplejo>(p => p.ComplejoId);

        mb.Entity<EmpleadoComplejo>().HasKey(e => new { e.UsuarioId, e.ComplejoId });
        mb.Entity<EmpleadoComplejo>()
            .HasOne(e => e.Usuario).WithMany(u => u.Empleos).HasForeignKey(e => e.UsuarioId);
        mb.Entity<EmpleadoComplejo>()
            .HasOne(e => e.Complejo).WithMany(c => c.Empleados).HasForeignKey(e => e.ComplejoId);

        mb.Entity<Parametro>().HasKey(p => p.Clave);
        mb.Entity<Comision>().HasOne(x => x.Reserva).WithMany().HasForeignKey(x => x.ReservaId);
        mb.Entity<Comision>().HasOne(x => x.Complejo).WithMany().HasForeignKey(x => x.ComplejoId);
        mb.Entity<Comision>().HasOne(x => x.Liquidacion).WithMany(l => l.Comisiones).HasForeignKey(x => x.LiquidacionId);
        mb.Entity<Liquidacion>().HasOne(x => x.Complejo).WithMany().HasForeignKey(x => x.ComplejoId);
        mb.Entity<Complejo>().Property(x => x.ComisionPorcentaje).HasColumnType("numeric(5,2)");

        mb.Entity<ElementoPlano>()
            .HasOne(e => e.Complejo).WithMany(c => c.Elementos).HasForeignKey(e => e.ComplejoId);

        // Canchas divisibles: autorrelacion padre -> hijas
        mb.Entity<Cancha>()
            .HasOne(c => c.Padre).WithMany(c => c.Hijas)
            .HasForeignKey(c => c.PadreId).OnDelete(DeleteBehavior.SetNull);

        // Canchas polivalentes: N:M con precio base
        mb.Entity<CanchaDeporte>().HasKey(cd => new { cd.CanchaId, cd.DeporteId });
        mb.Entity<CanchaDeporte>()
            .HasOne(cd => cd.Cancha).WithMany(c => c.Deportes).HasForeignKey(cd => cd.CanchaId);
        mb.Entity<CanchaDeporte>()
            .HasOne(cd => cd.Deporte).WithMany(d => d.Canchas).HasForeignKey(cd => cd.DeporteId);

        mb.Entity<Bloqueo>()
            .HasOne(b => b.Creador).WithMany().HasForeignKey(b => b.CreadoPor);

        mb.Entity<Reserva>()
            .HasOne(r => r.Resena).WithOne(r => r.Reserva)
            .HasForeignKey<Resena>(r => r.ReservaId);
        mb.Entity<Reserva>()
            .HasOne(r => r.Serie).WithMany(s => s.Reservas).HasForeignKey(r => r.SerieId);
        mb.Entity<Reserva>().HasIndex(r => r.Codigo).IsUnique();

        mb.Entity<Ocupacion>().Property(o => o.Rango).HasColumnType("tstzrange");

        mb.Entity<Deporte>().Property(d => d.Color).HasColumnType("char(7)");
        foreach (var p in new[] { "Latitud", "Longitud" })
            mb.Entity<Complejo>().Property(p).HasColumnType("numeric(9,6)");

        AplicarSnakeCase(mb);
    }

    /// <summary>Usuario -> usuario, PasswordHash -> password_hash, etc. (nombres del script SQL).</summary>
    private static void AplicarSnakeCase(ModelBuilder mb)
    {
        foreach (var entidad in mb.Model.GetEntityTypes())
        {
            entidad.SetTableName(ASnake(entidad.ClrType.Name));
            foreach (var prop in entidad.GetProperties())
                prop.SetColumnName(ASnake(prop.Name));
        }
    }

    private static string ASnake(string nombre) =>
        Regex.Replace(nombre, "([a-z0-9])([A-Z])", "$1_$2").ToLowerInvariant();
}
