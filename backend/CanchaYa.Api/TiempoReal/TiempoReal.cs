using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace CanchaYa.Api.TiempoReal;

/// <summary>
/// Canal en tiempo real (SignalR). La web y la app se conectan a /hub y reciben el evento
/// "cambio" { tipo, complejoId } cuando algo cambia; con eso recargan solo lo que les toca.
/// Grupos: u-{usuario} (lo suyo), p-{complejo} (disponibilidad pública), c-{complejo} (personal).
/// </summary>
[Authorize]
public class CanalHub(CanchaYaDbContext db) : Hub
{
    public override async Task OnConnectedAsync()
    {
        var id = Context.User!.IdUsuario();
        await Groups.AddToGroupAsync(Context.ConnectionId, $"u-{id}");
        if (Context.User!.Rol() == Roles.SuperAdmin) await Groups.AddToGroupAsync(Context.ConnectionId, "super");
        await base.OnConnectedAsync();
    }

    /// <summary>Empieza a escuchar un complejo. El personal recibe además los cambios internos (pagos, cuenta).</summary>
    public async Task Seguir(long complejoId)
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, $"p-{complejoId}");
        var uid = Context.User!.IdUsuario();
        var esPersonal = Context.User!.Rol() == Roles.SuperAdmin
            || await db.Complejos.AnyAsync(c => c.Id == complejoId && c.PropietarioId == uid)
            || await db.EmpleadosComplejo.AnyAsync(e => e.ComplejoId == complejoId && e.UsuarioId == uid);
        if (esPersonal) await Groups.AddToGroupAsync(Context.ConnectionId, $"c-{complejoId}");
    }

    public async Task Dejar(long complejoId)
    {
        await Groups.RemoveFromGroupAsync(Context.ConnectionId, $"p-{complejoId}");
        await Groups.RemoveFromGroupAsync(Context.ConnectionId, $"c-{complejoId}");
    }
}

/// <summary>
/// Mira cada SaveChanges: anota qué se tocó (reservas, pagos, canchas, notificaciones...) y, cuando
/// se guarda bien, avisa por SignalR a quien corresponda. Así ningún servicio tiene que acordarse de avisar.
/// </summary>
public class AvisoCambios(IServiceScopeFactory scopes, IHubContext<CanalHub> hub, ILogger<AvisoCambios> log) : SaveChangesInterceptor
{
    private sealed record Pendiente(HashSet<long> Canchas, HashSet<long> Reservas, HashSet<long> Complejos, HashSet<long> Usuarios,
        HashSet<string> Tipos, bool Cobros);

    private readonly AsyncLocal<Pendiente?> _pendiente = new();

    public override ValueTask<InterceptionResult<int>> SavingChangesAsync(DbContextEventData e, InterceptionResult<int> r, CancellationToken ct = default)
    {
        Anotar(e.Context);
        return base.SavingChangesAsync(e, r, ct);
    }

    public override InterceptionResult<int> SavingChanges(DbContextEventData e, InterceptionResult<int> r)
    {
        Anotar(e.Context);
        return base.SavingChanges(e, r);
    }

    // Sin async a propósito: así el reinicio de _pendiente vuelve al flujo que llamó a SaveChanges
    public override ValueTask<int> SavedChangesAsync(SaveChangesCompletedEventData e, int resultado, CancellationToken ct = default)
    {
        var p = _pendiente.Value;
        _pendiente.Value = null;
        if (p is not null) _ = Task.Run(() => EnviarAsync(p));   // no demora la respuesta de la API
        return base.SavedChangesAsync(e, resultado, ct);
    }

    public override void SaveChangesFailed(DbContextErrorEventData e) { _pendiente.Value = null; base.SaveChangesFailed(e); }

    public override Task SaveChangesFailedAsync(DbContextErrorEventData e, CancellationToken ct = default)
    {
        _pendiente.Value = null;
        return base.SaveChangesFailedAsync(e, ct);
    }

    public override int SavedChanges(SaveChangesCompletedEventData e, int resultado)
    {
        var p = _pendiente.Value;
        _pendiente.Value = null;
        if (p is not null) _ = Task.Run(() => EnviarAsync(p));
        return base.SavedChanges(e, resultado);
    }

    private void Anotar(DbContext? ctx)
    {
        if (ctx is null) return;
        var p = _pendiente.Value ?? new Pendiente([], [], [], [], [], false);
        var cobros = p.Cobros;
        foreach (var en in ctx.ChangeTracker.Entries().Where(x => x.State is EntityState.Added or EntityState.Modified or EntityState.Deleted))
        {
            switch (en.Entity)
            {
                case Reserva x: p.Canchas.Add(x.CanchaId); p.Usuarios.Add(x.UsuarioId); p.Tipos.Add("reservas"); break;
                case Ocupacion x: p.Canchas.Add(x.CanchaId); p.Tipos.Add("reservas"); break;
                case Bloqueo x: p.Canchas.Add(x.CanchaId); p.Tipos.Add("reservas"); break;
                case Pago x: p.Reservas.Add(x.ReservaId); p.Tipos.Add("pagos"); break;
                case Notificacion x: p.Usuarios.Add(x.UsuarioId); p.Tipos.Add("notificaciones"); break;
                case Cancha x: p.Complejos.Add(x.ComplejoId); p.Tipos.Add("catalogo"); break;
                case ElementoPlano x: p.Complejos.Add(x.ComplejoId); p.Tipos.Add("catalogo"); break;
                case Complejo x: p.Complejos.Add(x.Id); p.Tipos.Add("catalogo"); break;
                case HorarioAtencion x: p.Canchas.Add(x.CanchaId); p.Tipos.Add("catalogo"); break;
                case Tarifa x: p.Canchas.Add(x.CanchaId); p.Tipos.Add("catalogo"); break;
                case Comision x: p.Complejos.Add(x.ComplejoId); p.Tipos.Add("cuenta"); cobros = true; break;
                case Liquidacion x: p.Complejos.Add(x.ComplejoId); p.Tipos.Add("cuenta"); cobros = true; break;
                case Resena x: p.Complejos.Add(x.ComplejoId); p.Usuarios.Add(x.UsuarioId); p.Tipos.Add("resenas"); break;
                case Torneo or Equipo or EquipoMiembro or Partido or InvitacionEquipo: p.Tipos.Add("torneos"); break;
            }
        }
        _pendiente.Value = p with { Cobros = cobros };
    }

    private async Task EnviarAsync(Pendiente p)
    {
        try
        {
            using var scope = scopes.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<CanchaYaDbContext>();
            var complejos = new HashSet<long>(p.Complejos);
            if (p.Reservas.Count > 0)
                foreach (var (c, u) in await db.Reservas.AsNoTracking().Where(r => p.Reservas.Contains(r.Id))
                             .Select(r => new ValueTuple<long, long>(r.Cancha.ComplejoId, r.UsuarioId)).ToListAsync())
                { complejos.Add(c); p.Usuarios.Add(u); }
            if (p.Canchas.Count > 0)
                complejos.UnionWith(await db.Canchas.AsNoTracking().Where(c => p.Canchas.Contains(c.Id)).Select(c => c.ComplejoId).ToListAsync());

            // Los torneos son públicos: todos los que miran un torneo o la lista se actualizan
            if (p.Tipos.Remove("torneos")) await hub.Clients.All.SendAsync("cambio", new { tipo = "torneos", complejoId = (long?)null });
            foreach (var tipo in p.Tipos)
            {
                foreach (var c in complejos)
                {
                    var evento = new { tipo, complejoId = c };
                    // Pagos y cuenta son internos del complejo; reservas y catálogo también los ve el público
                    if (tipo is "reservas" or "catalogo") await hub.Clients.Group($"p-{c}").SendAsync("cambio", evento);
                    else await hub.Clients.Group($"c-{c}").SendAsync("cambio", evento);
                    if (tipo is "reservas" or "pagos" or "catalogo") await hub.Clients.Group($"c-{c}").SendAsync("cambio", evento);
                }
                if (tipo is "reservas" or "pagos" or "notificaciones")
                    foreach (var u in p.Usuarios)
                        await hub.Clients.Group($"u-{u}").SendAsync("cambio", new { tipo, complejoId = (long?)null });
            }
            if (p.Cobros) await hub.Clients.Group("super").SendAsync("cambio", new { tipo = "cobros", complejoId = (long?)null });
        }
        catch (Exception ex)
        {
            log.LogWarning(ex, "No se pudo enviar el aviso en tiempo real");
        }
    }
}
