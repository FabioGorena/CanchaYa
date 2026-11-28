using System.Globalization;
using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Services;

/// <summary>
/// Cómo gana CanchaYa: cada reserva de la app confirmada deja una comisión (deuda del complejo).
/// El superadmin agrupa las comisiones en liquidaciones; el complejo paga al QR de CanchaYa,
/// sube el comprobante y el superadmin lo confirma.
/// </summary>
public class CobroService(CanchaYaDbContext db)
{
    // ----------------------------- lado del complejo -----------------------------

    public async Task<CuentaComplejoDto> CuentaAsync(long complejoId, long usuarioId, string rol)
    {
        var c = await db.Complejos.AsNoTracking().FirstOrDefaultAsync(x => x.Id == complejoId)
                ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        if (c.PropietarioId != usuarioId && rol != Roles.SuperAdmin)
            throw ErrorNegocio.Prohibido("Solo el dueño del complejo puede ver su cuenta.");

        var pendientes = db.Comisiones.Where(x => x.ComplejoId == complejoId && x.Estado == EstadosComision.Pendiente);
        var comisiones = await db.Comisiones.AsNoTracking().Include(x => x.Reserva).ThenInclude(r => r.Cancha)
            .Where(x => x.ComplejoId == complejoId).OrderByDescending(x => x.CreadaEn).Take(40).ToListAsync();
        var liquidaciones = await ConsultaLiquidaciones().Where(l => l.ComplejoId == complejoId).OrderByDescending(l => l.CreadaEn).Take(24).ToListAsync();
        var p = await ParametrosAsync();
        var lista = liquidaciones.Select(ADto).ToList();

        return new CuentaComplejoDto(
            c.ComisionPorcentaje,
            await pendientes.SumAsync(x => x.Monto),
            await pendientes.CountAsync(),
            lista.Where(l => l.Estado != EstadosLiquidacion.Pagada).Sum(l => l.Total),
            lista.Any(l => l.Vencida),
            p.QrPlataforma, p.DiasParaPagar,
            comisiones.Select(x => new ComisionDto(x.Id, x.Reserva.Codigo, x.Reserva.Cancha.Nombre, HoraBolivia.AOffset(x.Reserva.Inicio),
                x.Base, x.Porcentaje, x.Monto, x.Estado, HoraBolivia.AOffset(x.CreadaEn))).ToList(),
            lista);
    }

    /// <summary>El dueño sube el comprobante de pago de una liquidación; queda en revisión.</summary>
    public async Task<LiquidacionDto> EnviarComprobanteAsync(long liquidacionId, long usuarioId, string rol, string url)
    {
        var l = await db.Liquidaciones.Include(x => x.Complejo).FirstOrDefaultAsync(x => x.Id == liquidacionId)
                ?? throw ErrorNegocio.NoEncontrado("Liquidación no encontrada.");
        if (l.Complejo.PropietarioId != usuarioId && rol != Roles.SuperAdmin)
            throw ErrorNegocio.Prohibido("Esta liquidación no es de tu complejo.");
        if (l.Estado == EstadosLiquidacion.Pagada) throw ErrorNegocio.Invalido("Esta liquidación ya está pagada.");
        l.ComprobanteUrl = url;
        l.Estado = EstadosLiquidacion.EnRevision;
        await NotificarSuperadminsAsync("Pago de comisiones por revisar", $"{l.Complejo.Nombre} envió el comprobante de Bs {l.Total:0.00}.");
        await db.SaveChangesAsync();
        return ADto(await ConsultaLiquidaciones().FirstAsync(x => x.Id == l.Id));
    }

    // ----------------------------- lado del superadmin -----------------------------

    public async Task<CobrosResumenDto> ResumenAsync()
    {
        var complejos = await db.Complejos.AsNoTracking().OrderBy(c => c.Nombre).ToListAsync();
        var pendientes = await db.Comisiones.Where(x => x.Estado == EstadosComision.Pendiente)
            .GroupBy(x => x.ComplejoId).Select(g => new { g.Key, Monto = g.Sum(x => x.Monto), N = g.Count() }).ToListAsync();
        var abiertas = (await ConsultaLiquidaciones().Where(l => l.Estado != EstadosLiquidacion.Pagada).ToListAsync()).Select(ADto).ToList();

        var hoy = HoraBolivia.Hoy();
        var inicioMes = HoraBolivia.AUtc(new DateOnly(hoy.Year, hoy.Month, 1), TimeOnly.MinValue);
        var cobrado = await db.Liquidaciones.Where(l => l.Estado == EstadosLiquidacion.Pagada && l.PagadaEn >= inicioMes).SumAsync(l => (decimal?)l.Total) ?? 0;

        var filas = complejos.Select(c =>
        {
            var p = pendientes.FirstOrDefault(x => x.Key == c.Id);
            var mias = abiertas.Where(l => l.ComplejoId == c.Id).ToList();
            return new CuentaFilaDto(c.Id, c.Nombre, c.Estado, c.ComisionPorcentaje, p?.Monto ?? 0, p?.N ?? 0,
                mias.Sum(l => l.Total), mias.Any(l => l.Vencida), mias.Count(l => l.Estado == EstadosLiquidacion.EnRevision));
        }).ToList();

        return new CobrosResumenDto(filas.Sum(f => f.PorLiquidar), filas.Sum(f => f.Adeudado), cobrado, filas,
            abiertas.Where(l => l.Estado == EstadosLiquidacion.EnRevision).ToList());
    }

    /// <summary>
    /// Corte de cuenta: agrupa las comisiones pendientes hasta la fecha indicada (por defecto, ayer)
    /// en una liquidación por complejo. Sin complejoId, lo hace para todos.
    /// </summary>
    public async Task<List<LiquidacionDto>> GenerarAsync(GenerarLiquidacionRequest req)
    {
        var hasta = req.Hasta ?? HoraBolivia.Hoy().AddDays(-1);
        var limite = HoraBolivia.AUtc(hasta.AddDays(1), TimeOnly.MinValue);
        var p = await ParametrosAsync();

        var q = db.Comisiones.Include(x => x.Complejo)
            .Where(x => x.Estado == EstadosComision.Pendiente && x.CreadaEn < limite);
        if (req.ComplejoId is long id) q = q.Where(x => x.ComplejoId == id);
        var porComplejo = (await q.ToListAsync()).GroupBy(x => x.ComplejoId).ToList();
        if (porComplejo.Count == 0) throw ErrorNegocio.Invalido("No hay comisiones pendientes hasta esa fecha.");

        var nuevas = new List<Liquidacion>();
        foreach (var g in porComplejo)
        {
            var l = new Liquidacion
            {
                ComplejoId = g.Key,
                Desde = DateOnly.FromDateTime(HoraBolivia.ALocal(g.Min(x => x.CreadaEn))),
                Hasta = hasta,
                Reservas = g.Count(),
                Total = g.Sum(x => x.Monto),
                VenceEn = HoraBolivia.Hoy().AddDays(p.DiasParaPagar),
            };
            foreach (var cm in g) { cm.Estado = EstadosComision.Liquidada; cm.Liquidacion = l; }
            db.Liquidaciones.Add(l);
            nuevas.Add(l);
            var complejo = g.First().Complejo;
            db.Notificaciones.Add(new Notificacion
            {
                UsuarioId = complejo.PropietarioId, Titulo = "Nueva liquidación de CanchaYa",
                Mensaje = $"Comisiones de {l.Reservas} reservas: Bs {l.Total:0.00}. Paga hasta el {l.VenceEn:dd/MM/yyyy} y sube el comprobante en tu panel.",
            });
        }
        await db.SaveChangesAsync();
        var ids = nuevas.Select(n => n.Id).ToList();
        return (await ConsultaLiquidaciones().Where(l => ids.Contains(l.Id)).ToListAsync()).Select(ADto).ToList();
    }

    /// <summary>Confirma (o rechaza) el pago que subió el complejo.</summary>
    public async Task<LiquidacionDto> RevisarAsync(long liquidacionId, RevisarLiquidacionRequest req)
    {
        var l = await db.Liquidaciones.Include(x => x.Complejo).FirstOrDefaultAsync(x => x.Id == liquidacionId)
                ?? throw ErrorNegocio.NoEncontrado("Liquidación no encontrada.");
        if (l.Estado == EstadosLiquidacion.Pagada) throw ErrorNegocio.Invalido("Esta liquidación ya está pagada.");
        if (req.Aprobar)
        {
            l.Estado = EstadosLiquidacion.Pagada;
            l.PagadaEn = DateTime.UtcNow;
        }
        else
        {
            l.Estado = EstadosLiquidacion.Pendiente;
            l.ComprobanteUrl = null;
        }
        db.Notificaciones.Add(new Notificacion
        {
            UsuarioId = l.Complejo.PropietarioId,
            Titulo = req.Aprobar ? "Pago recibido" : "Comprobante rechazado",
            Mensaje = req.Aprobar ? $"Recibimos tu pago de Bs {l.Total:0.00}. ¡Gracias!" : $"No pudimos validar tu pago de Bs {l.Total:0.00}. {req.Motivo}",
        });
        await db.SaveChangesAsync();
        return ADto(await ConsultaLiquidaciones().FirstAsync(x => x.Id == l.Id));
    }

    public async Task CambiarComisionAsync(long complejoId, decimal porcentaje)
    {
        var c = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        c.ComisionPorcentaje = porcentaje;   // aplica a las reservas que se confirmen desde ahora
        await db.SaveChangesAsync();
    }

    public async Task<ParametrosDto> ParametrosAsync()
    {
        var p = await db.Parametros.AsNoTracking().ToDictionaryAsync(x => x.Clave, x => x.Valor);
        decimal.TryParse(p.GetValueOrDefault("comision_defecto"), NumberStyles.Number, CultureInfo.InvariantCulture, out var com);
        int.TryParse(p.GetValueOrDefault("dias_para_pagar"), out var dias);
        return new ParametrosDto(com, dias <= 0 ? 7 : dias, p.GetValueOrDefault("qr_plataforma"));
    }

    public async Task<ParametrosDto> GuardarParametrosAsync(ParametrosDto req)
    {
        async Task Poner(string clave, string? valor)
        {
            var p = await db.Parametros.FindAsync(clave);
            if (p is null) db.Parametros.Add(new Parametro { Clave = clave, Valor = valor });
            else p.Valor = valor;
        }
        await Poner("comision_defecto", req.ComisionDefecto.ToString(CultureInfo.InvariantCulture));
        await Poner("dias_para_pagar", req.DiasParaPagar.ToString(CultureInfo.InvariantCulture));
        await Poner("qr_plataforma", req.QrPlataforma);
        await db.SaveChangesAsync();
        return await ParametrosAsync();
    }

    // ----------------------------- auxiliares -----------------------------

    private IQueryable<Liquidacion> ConsultaLiquidaciones() => db.Liquidaciones.AsNoTracking().Include(l => l.Complejo);

    private static LiquidacionDto ADto(Liquidacion l) => new(
        l.Id, l.ComplejoId, l.Complejo.Nombre, l.Desde, l.Hasta, l.Reservas, l.Total, l.Estado, l.VenceEn,
        l.Estado == EstadosLiquidacion.Pendiente && l.VenceEn < HoraBolivia.Hoy(),
        l.ComprobanteUrl, l.PagadaEn is null ? null : HoraBolivia.AOffset(l.PagadaEn.Value));

    private async Task NotificarSuperadminsAsync(string titulo, string mensaje)
    {
        var ids = await db.Usuarios.Where(u => u.Rol == Roles.SuperAdmin).Select(u => u.Id).ToListAsync();
        foreach (var id in ids) db.Notificaciones.Add(new Notificacion { UsuarioId = id, Titulo = titulo, Mensaje = mensaje });
    }
}
