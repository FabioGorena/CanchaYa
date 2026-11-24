using CanchaYa.Api.Data;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Services;

/// <summary>
/// Proceso en segundo plano que corre cada 30 segundos:
/// 1) Libera las reservas Pendientes cuya retención venció (pasan a Expirada).
/// 2) Marca como "NoAsistio" las reservas Confirmadas que terminaron sin check-in y suma la inasistencia al cliente.
/// 3) El día 1 de cada mes hace el corte de comisiones del mes anterior (liquidaciones).
/// 4) Cancela los torneos que cerraron inscripciones sin el mínimo de equipos.
/// </summary>
public class TareasAutomaticas(IServiceScopeFactory scopes, ILogger<TareasAutomaticas> logger) : BackgroundService
{
    private static readonly TimeSpan Intervalo = TimeSpan.FromSeconds(30);
    /// <summary>Margen después del fin de la reserva antes de marcar la inasistencia.</summary>
    private static readonly TimeSpan Tolerancia = TimeSpan.FromMinutes(15);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(Intervalo);
        do
        {
            try
            {
                await EjecutarAsync(stoppingToken);
                await CorteMensualAsync();
                using (var scope = scopes.CreateScope())
                {
                    var bd = scope.ServiceProvider.GetRequiredService<CanchaYaDbContext>();
                    await TorneoService.VencerPagosAsync(bd, stoppingToken);
                    await TorneoService.CancelarSinCupoAsync(bd, stoppingToken);
                }
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                logger.LogWarning(ex, "Falló la tarea automática de reservas; se reintenta en {Segundos}s", Intervalo.TotalSeconds);
            }
        } while (await timer.WaitForNextTickAsync(stoppingToken));
    }

    /// <summary>El 1 de cada mes (hora de Bolivia) genera las liquidaciones de todo lo pendiente hasta ayer. Solo una vez.</summary>
    private async Task CorteMensualAsync()
    {
        var hoy = Common.HoraBolivia.Hoy();
        if (hoy.Day != 1) return;
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CanchaYaDbContext>();
        var marca = $"corte_{hoy:yyyy_MM}";
        if (await db.Parametros.AnyAsync(p => p.Clave == marca)) return;
        db.Parametros.Add(new Parametro { Clave = marca, Valor = "hecho", Descripcion = "Corte mensual automático realizado" });
        await db.SaveChangesAsync();
        var hayPendientes = await db.Comisiones.AnyAsync(c => c.Estado == EstadosComision.Pendiente);
        if (hayPendientes)
        {
            var cobros = scope.ServiceProvider.GetRequiredService<CobroService>();
            var nuevas = await cobros.GenerarAsync(new DTOs.GenerarLiquidacionRequest(null, hoy.AddDays(-1)));
            logger.LogInformation("Corte mensual: {N} liquidaciones generadas", nuevas.Count);
        }
    }

    public async Task EjecutarAsync(CancellationToken ct = default)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CanchaYaDbContext>();
        var ahora = DateTime.UtcNow;

        // 1) Retenciones vencidas
        var vencidas = await db.Reservas
            .Where(r => r.Estado == EstadosReserva.Pendiente && r.ExpiraEn != null && r.ExpiraEn < ahora)
            .ToListAsync(ct);
        if (vencidas.Count > 0)
        {
            var ids = vencidas.Select(r => r.Id).ToList();
            db.Ocupaciones.RemoveRange(await db.Ocupaciones.Where(o => o.ReservaId != null && ids.Contains(o.ReservaId.Value)).ToListAsync(ct));
            // Un comprobante que nadie revisó a tiempo queda rechazado
            foreach (var p in await db.Pagos.Where(p => ids.Contains(p.ReservaId) && p.Estado == "pendiente" && p.Tipo == "adelanto").ToListAsync(ct))
                p.Estado = "rechazado";
            foreach (var r in vencidas)
            {
                r.Estado = EstadosReserva.Expirada;
                r.ExpiraEn = null;
                db.Notificaciones.Add(new Notificacion
                {
                    UsuarioId = r.UsuarioId,
                    Titulo = "Reserva expirada",
                    Mensaje = $"La reserva {r.Codigo} no se confirmó a tiempo y el horario se liberó.",
                });
            }
        }

        // 2) Inasistencias
        var limite = ahora - Tolerancia;
        var faltas = await db.Reservas.Include(r => r.Usuario)
            .Where(r => r.Estado == EstadosReserva.Confirmada && r.CheckinEn == null && r.Fin < limite)
            .ToListAsync(ct);
        foreach (var r in faltas)
        {
            r.Estado = EstadosReserva.NoAsistio;
            // Solo cuenta para el cliente si reservó él mismo desde la app
            if (r.Origen == "app") r.Usuario.Inasistencias++;
        }

        if (vencidas.Count > 0 || faltas.Count > 0)
        {
            await db.SaveChangesAsync(ct);
            logger.LogInformation("Tareas automáticas: {Expiradas} expiradas, {Faltas} inasistencias", vencidas.Count, faltas.Count);
        }
    }
}
