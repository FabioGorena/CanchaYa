using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Services;

// ============================ DEPORTES ============================

public interface IDeporteService
{
    Task<List<DeporteDto>> ListarAsync();
    Task<DeporteDto> CrearAsync(DeporteRequest req);
    Task<DeporteDto> ActualizarAsync(long id, DeporteRequest req);
    Task EliminarAsync(long id);
}

public class DeporteService(CanchaYaDbContext db) : IDeporteService
{
    public Task<List<DeporteDto>> ListarAsync() =>
        db.Deportes.AsNoTracking().OrderBy(d => d.Nombre)
          .Select(d => new DeporteDto(d.Id, d.Nombre, d.Icono, d.Color)).ToListAsync();

    public async Task<DeporteDto> CrearAsync(DeporteRequest req)
    {
        if (await db.Deportes.AnyAsync(d => d.Nombre == req.Nombre.Trim()))
            throw ErrorNegocio.Conflicto("Ya existe un deporte con ese nombre.");
        var d = new Deporte { Nombre = req.Nombre.Trim(), Icono = req.Icono, Color = req.Color.ToUpperInvariant() };
        db.Deportes.Add(d);
        await db.SaveChangesAsync();
        return new DeporteDto(d.Id, d.Nombre, d.Icono, d.Color);
    }

    public async Task<DeporteDto> ActualizarAsync(long id, DeporteRequest req)
    {
        var d = await db.Deportes.FindAsync(id) ?? throw ErrorNegocio.NoEncontrado("Deporte no encontrado.");
        if (await db.Deportes.AnyAsync(x => x.Id != id && x.Nombre == req.Nombre.Trim()))
            throw ErrorNegocio.Conflicto("Ya existe un deporte con ese nombre.");
        d.Nombre = req.Nombre.Trim();
        d.Icono = req.Icono;
        d.Color = req.Color.ToUpperInvariant();
        await db.SaveChangesAsync();
        return new DeporteDto(d.Id, d.Nombre, d.Icono, d.Color);
    }

    public async Task EliminarAsync(long id)
    {
        var d = await db.Deportes.FindAsync(id) ?? throw ErrorNegocio.NoEncontrado("Deporte no encontrado.");
        if (await db.CanchasDeporte.AnyAsync(cd => cd.DeporteId == id))
            throw ErrorNegocio.Conflicto("No se puede eliminar: hay canchas que usan este deporte.");
        db.Deportes.Remove(d);
        await db.SaveChangesAsync();
    }
}

// ============================ COMPLEJOS ============================

public interface IComplejoService
{
    Task<List<ComplejoResumenDto>> BuscarAsync(long? deporteId, double? lat, double? lng, double? radioKm);
    Task<ComplejoDetalleDto> DetalleAsync(long id, long? usuarioId, string? rol);
    Task<List<ComplejoResumenDto>> MisComplejosAsync(long propietarioId);
    Task<ComplejoDetalleDto> CrearAsync(long propietarioId, ComplejoRequest req);
    Task<ComplejoDetalleDto> ActualizarAsync(long id, long usuarioId, string rol, ComplejoRequest req);
    Task<List<ComplejoResumenDto>> PendientesAsync();
    Task CambiarEstadoAsync(long id, string estado);
    Task<ComplejoDetalleDto> GuardarPlanoAsync(long id, long usuarioId, string rol, PlanoUpdateRequest req);
    Task<List<ResenaDto>> ResenasAsync(long complejoId, int max);
}

public class ComplejoService(CanchaYaDbContext db) : IComplejoService
{
    /// <summary>Complejos aprobados para el mapa, con filtro por deporte y por distancia.</summary>
    public async Task<List<ComplejoResumenDto>> BuscarAsync(long? deporteId, double? lat, double? lng, double? radioKm)
    {
        var q = ConsultaResumen().Where(c => c.Estado == EstadosComplejo.Aprobado);
        if (deporteId is not null)
            q = q.Where(c => c.Canchas.Any(ca => ca.Activa && ca.Deportes.Any(cd => cd.DeporteId == deporteId)));

        var filas = await q.ToListAsync();
        var notas = await CalificacionesAsync(filas.Select(c => c.Id).ToList());
        var lista = filas.Select(c => AResumen(c, lat, lng, notas)).ToList();

        if (lat is not null && lng is not null)
        {
            if (radioKm is not null)
                lista = lista.Where(c => c.DistanciaKm <= radioKm).ToList();
            lista = lista.OrderBy(c => c.DistanciaKm).ToList();
        }
        return lista;
    }

    public async Task<ComplejoDetalleDto> DetalleAsync(long id, long? usuarioId, string? rol)
    {
        var c = await db.Complejos.AsNoTracking()
            .Include(x => x.Plano)
            .Include(x => x.Fotos)
            .Include(x => x.Elementos)
            .Include(x => x.Canchas.Where(ca => ca.Activa)).ThenInclude(ca => ca.Deportes).ThenInclude(cd => cd.Deporte)
            .Include(x => x.Canchas.Where(ca => ca.Activa)).ThenInclude(ca => ca.Horarios)
            .AsSplitQuery()
            .FirstOrDefaultAsync(x => x.Id == id)
            ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");

        // Un complejo no aprobado solo lo ve su dueño o el superadmin
        if (c.Estado != EstadosComplejo.Aprobado && c.PropietarioId != usuarioId && rol != Roles.SuperAdmin)
            throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");

        var notas = await CalificacionesAsync([c.Id]);
        return ADetalle(c, notas, await ResenasAsync(c.Id, 20));
    }

    public async Task<List<ResenaDto>> ResenasAsync(long complejoId, int max) =>
        (await db.Resenas.AsNoTracking()
            .Where(r => r.ComplejoId == complejoId)
            .OrderByDescending(r => r.Fecha).Take(max)
            .Select(r => new { r.Id, r.Usuario.Nombre, r.Usuario.FotoUrl, r.Puntuacion, r.Comentario, r.Fecha, Cancha = r.Reserva.Cancha.Nombre })
            .ToListAsync())
        .Select(r => new ResenaDto(r.Id, r.Nombre, r.FotoUrl, r.Puntuacion, r.Comentario, HoraBolivia.AOffset(r.Fecha), r.Cancha))
        .ToList();

    /// <summary>Promedio y cantidad de reseñas por complejo.</summary>
    private async Task<Dictionary<long, (double promedio, int cantidad)>> CalificacionesAsync(List<long> ids) =>
        (await db.Resenas.AsNoTracking().Where(r => ids.Contains(r.ComplejoId))
            .GroupBy(r => r.ComplejoId)
            .Select(g => new { g.Key, Prom = g.Average(r => (double)r.Puntuacion), N = g.Count() })
            .ToListAsync())
        .ToDictionary(x => x.Key, x => (Math.Round(x.Prom, 1), x.N));

    public async Task<List<ComplejoResumenDto>> MisComplejosAsync(long propietarioId)
    {
        var filas = await ConsultaResumen().Where(c => c.PropietarioId == propietarioId).ToListAsync();
        var notas = await CalificacionesAsync(filas.Select(c => c.Id).ToList());
        return filas.Select(c => AResumen(c, null, null, notas)).ToList();
    }

    public async Task<ComplejoDetalleDto> CrearAsync(long propietarioId, ComplejoRequest req)
    {
        var c = new Complejo
        {
            PropietarioId = propietarioId,
            Estado = EstadosComplejo.Pendiente,     // lo aprueba el superadmin
            Plano = new PlanoComplejo(),            // plano vacio, se dibuja despues en el panel
        };
        Copiar(req, c);
        var defecto = await db.Parametros.Where(x => x.Clave == "comision_defecto").Select(x => x.Valor).FirstOrDefaultAsync();
        if (decimal.TryParse(defecto, System.Globalization.CultureInfo.InvariantCulture, out var pct)) c.ComisionPorcentaje = pct;
        db.Complejos.Add(c);
        await db.SaveChangesAsync();
        return ADetalle(c, new(), []);
    }

    public async Task<ComplejoDetalleDto> ActualizarAsync(long id, long usuarioId, string rol, ComplejoRequest req)
    {
        var c = await db.Complejos.Include(x => x.Plano).FirstOrDefaultAsync(x => x.Id == id)
                ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");

        // Autorizacion por recurso: solo el dueño (o el superadmin) puede modificarlo
        if (c.PropietarioId != usuarioId && rol != Roles.SuperAdmin)
            throw ErrorNegocio.Prohibido("No puedes modificar un complejo que no es tuyo.");

        Copiar(req, c);
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    public async Task<List<ComplejoResumenDto>> PendientesAsync() =>
        (await ConsultaResumen().Where(c => c.Estado == EstadosComplejo.Pendiente).ToListAsync())
            .Select(c => AResumen(c, null, null, new())).ToList();

    public async Task CambiarEstadoAsync(long id, string estado)
    {
        if (estado is not (EstadosComplejo.Aprobado or EstadosComplejo.Suspendido or EstadosComplejo.Pendiente))
            throw ErrorNegocio.Invalido("Estado no válido. Usa: aprobado, suspendido o pendiente.");
        var c = await db.Complejos.FindAsync(id) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        c.Estado = estado;
        await db.SaveChangesAsync();
    }

    /// <summary>Guarda la posición de cada cancha en el plano (valores de 0 a 1).</summary>
    public async Task<ComplejoDetalleDto> GuardarPlanoAsync(long id, long usuarioId, string rol, PlanoUpdateRequest req)
    {
        var c = await db.Complejos.Include(x => x.Canchas).Include(x => x.Elementos).FirstOrDefaultAsync(x => x.Id == id)
                ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        if (c.PropietarioId != usuarioId && rol != Roles.SuperAdmin)
            throw ErrorNegocio.Prohibido("No puedes modificar un complejo que no es tuyo.");

        foreach (var p in req.Canchas)
        {
            var cancha = c.Canchas.FirstOrDefault(x => x.Id == p.Id)
                         ?? throw ErrorNegocio.Invalido($"La cancha {p.Id} no pertenece a este complejo.");
            cancha.PosX = p.PosX;
            cancha.PosY = p.PosY;
            cancha.Ancho = p.Ancho;
            cancha.Alto = p.Alto;
            cancha.Rotacion = p.Rotacion;
        }
        if (req.Elementos is not null)
        {
            if (req.Elementos.Count > 60) throw ErrorNegocio.Invalido("El plano admite hasta 60 elementos.");
            db.ElementosPlano.RemoveRange(c.Elementos);
            c.Elementos = req.Elementos.Select(e => new ElementoPlano
            {
                Tipo = e.Tipo, Etiqueta = string.IsNullOrWhiteSpace(e.Etiqueta) ? null : e.Etiqueta.Trim(),
                PosX = e.PosX, PosY = e.PosY, Ancho = e.Ancho, Alto = e.Alto, Rotacion = e.Rotacion,
            }).ToList();
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    // ----------------------------- auxiliares -----------------------------

    private IQueryable<Complejo> ConsultaResumen() =>
        db.Complejos.AsNoTracking()
          .Include(c => c.Canchas.Where(ca => ca.Activa)).ThenInclude(ca => ca.Deportes).ThenInclude(cd => cd.Deporte);

    private static void Copiar(ComplejoRequest req, Complejo c)
    {
        c.Nombre = req.Nombre.Trim();
        c.Descripcion = req.Descripcion;
        c.Direccion = req.Direccion.Trim();
        c.Latitud = req.Latitud;
        c.Longitud = req.Longitud;
        c.Telefono = req.Telefono;
        c.HorasLimiteCancelacion = req.HorasLimiteCancelacion;
        c.PorcentajeAdelanto = req.PorcentajeAdelanto;
        c.QrPagoUrl = req.QrPagoUrl;
        c.FotoUrl = req.FotoUrl;
    }

    private static ComplejoResumenDto AResumen(Complejo c, double? lat, double? lng, Dictionary<long, (double promedio, int cantidad)> notas)
    {
        var deportesCancha = c.Canchas.SelectMany(ca => ca.Deportes).ToList();
        var deportes = deportesCancha
            .GroupBy(cd => cd.DeporteId)
            .Select(g => g.First().Deporte)
            .OrderBy(d => d.Nombre)
            .Select(d => new DeporteDto(d.Id, d.Nombre, d.Icono, d.Color))
            .ToList();
        decimal? desde = deportesCancha.Count > 0 ? deportesCancha.Min(cd => cd.PrecioBase) : null;
        double? distancia = lat is not null && lng is not null
            ? Math.Round(Haversine(lat.Value, lng.Value, (double)c.Latitud, (double)c.Longitud), 2)
            : null;
        var nota = notas.TryGetValue(c.Id, out var n) ? n : (promedio: 0d, cantidad: 0);
        return new ComplejoResumenDto(c.Id, c.Nombre, c.Direccion, c.Latitud, c.Longitud,
            c.Estado, desde, distancia, deportes, c.FotoUrl, c.Telefono,
            nota.cantidad > 0 ? nota.promedio : null, nota.cantidad);
    }

    private static ComplejoDetalleDto ADetalle(Complejo c, Dictionary<long, (double promedio, int cantidad)> notas, List<ResenaDto> resenas) => new(
        c.Id, c.Nombre, c.Descripcion, c.Direccion, c.Latitud, c.Longitud, c.Telefono, c.Estado,
        c.HorasLimiteCancelacion, c.PorcentajeAdelanto, c.QrPagoUrl,
        c.Plano is null ? null : new PlanoDto(c.Plano.ImagenUrl, c.Plano.Ancho, c.Plano.Alto),
        c.Canchas.OrderBy(ca => ca.Id).Select(ca => new CanchaDto(
            ca.Id, ca.PadreId, ca.Nombre, ca.Superficie, ca.Techada, ca.Iluminacion,
            ca.PosX, ca.PosY, ca.Ancho, ca.Alto, ca.Rotacion,
            ca.Deportes.Select(cd => new CanchaDeporteDto(cd.DeporteId, cd.Deporte.Nombre, cd.Deporte.Color, cd.PrecioBase)).ToList()
        )).ToList(),
        c.Fotos.OrderBy(f => f.Orden).Select(f => f.Url).ToList(),
        c.Elementos.OrderBy(e => e.Id).Select(e => new ElementoPlanoDto(e.Id, e.Tipo, e.Etiqueta, e.PosX, e.PosY, e.Ancho, e.Alto, e.Rotacion)).ToList(),
        c.FotoUrl,
        notas.TryGetValue(c.Id, out var n) ? n.promedio : null,
        notas.TryGetValue(c.Id, out var m) ? m.cantidad : 0,
        resenas,
        HorarioDelComplejo(c));

    /// <summary>
    /// Horario del complejo por día de la semana: abre con la cancha que abre primero y cierra con la que cierra última.
    /// La app lo usa para la barra de "hora de llegada" (antes estaba fija de 08:00 a 22:00).
    /// </summary>
    private static List<HorarioDto> HorarioDelComplejo(Complejo c)
    {
        var lista = new List<HorarioDto>();
        for (short dia = 0; dia < 7; dia++)
        {
            var delDia = c.Canchas.SelectMany(ca => ca.Horarios).Where(h => h.DiaSemana == dia).ToList();
            if (delDia.Count == 0) continue;
            var abre = delDia.Min(h => h.HoraApertura);
            // Un cierre a medianoche (o antes de abrir) cuenta como del día siguiente
            var cierre = delDia.Select(h => h.HoraCierre <= h.HoraApertura ? h.HoraCierre.ToTimeSpan() + TimeSpan.FromDays(1) : h.HoraCierre.ToTimeSpan()).Max();
            lista.Add(new HorarioDto(dia, abre, cierre >= TimeSpan.FromDays(1) ? new TimeOnly(0, 0) : TimeOnly.FromTimeSpan(cierre)));
        }
        return lista;
    }

    /// <summary>Distancia en km entre dos coordenadas.</summary>
    private static double Haversine(double lat1, double lon1, double lat2, double lon2)
    {
        const double R = 6371;
        double rad(double g) => g * Math.PI / 180;
        var dLat = rad(lat2 - lat1);
        var dLon = rad(lon2 - lon1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                Math.Cos(rad(lat1)) * Math.Cos(rad(lat2)) * Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
        return 2 * R * Math.Asin(Math.Sqrt(a));
    }
}
