using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Services;

/// <summary>
/// Administración de canchas de un complejo: datos, deportes con precio, horario de atención y tarifas especiales.
/// Solo el dueño del complejo (o el superadmin) puede cambiarlas.
/// </summary>
public class CanchaService(CanchaYaDbContext db)
{
    private static readonly string[] EstadosActivos = [EstadosReserva.Pendiente, EstadosReserva.Confirmada];

    public async Task<CanchaAdminDto> DetalleAsync(long canchaId, long usuarioId, string rol)
    {
        var cancha = await CargarAsync(canchaId);
        await ExigirDuenoOPersonalAsync(cancha.Complejo, usuarioId, rol, soloDueno: false);
        return await ADtoAsync(cancha);
    }

    public async Task<CanchaAdminDto> CrearAsync(long complejoId, long usuarioId, string rol, CanchaRequest req)
    {
        var complejo = await db.Complejos.Include(c => c.Canchas.Where(x => x.Activa)).ThenInclude(c => c.Horarios)
                           .FirstOrDefaultAsync(c => c.Id == complejoId)
                       ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirDuenoOPersonalAsync(complejo, usuarioId, rol, soloDueno: true);
        if (complejo.Canchas.Count >= 40) throw ErrorNegocio.Invalido("Un complejo admite hasta 40 canchas.");
        ValidarNombre(complejo.Canchas, req.Nombre, null);

        var cancha = new Cancha { ComplejoId = complejoId };
        await CopiarAsync(req, cancha, complejo.Canchas);

        // Posición inicial: dentro de la cancha madre o en una esquina libre del plano
        var padre = complejo.Canchas.FirstOrDefault(c => c.Id == req.PadreId);
        (cancha.PosX, cancha.PosY, cancha.Ancho, cancha.Alto) = padre is not null
            ? (padre.PosX, padre.PosY, padre.Ancho, padre.Alto / 2)
            : PosicionLibre(complejo.Canchas);

        // Horario inicial: el mismo de otra cancha del complejo, o 08:00 a 23:00 todos los días
        var modelo = complejo.Canchas.FirstOrDefault(c => c.Horarios.Count > 0)?.Horarios;
        cancha.Horarios = modelo is not null
            ? modelo.Select(h => new HorarioAtencion { DiaSemana = h.DiaSemana, HoraApertura = h.HoraApertura, HoraCierre = h.HoraCierre }).ToList()
            : Enumerable.Range(0, 7).Select(d => new HorarioAtencion { DiaSemana = (short)d, HoraApertura = new(8, 0), HoraCierre = new(23, 0) }).ToList();

        db.Canchas.Add(cancha);
        await db.SaveChangesAsync();
        return await DetalleAsync(cancha.Id, usuarioId, rol);
    }

    public async Task<CanchaAdminDto> ActualizarAsync(long canchaId, long usuarioId, string rol, CanchaRequest req)
    {
        var cancha = await CargarAsync(canchaId);
        await ExigirDuenoOPersonalAsync(cancha.Complejo, usuarioId, rol, soloDueno: true);
        var todas = await db.Canchas.Where(c => c.ComplejoId == cancha.ComplejoId && c.Activa).ToListAsync();
        ValidarNombre(todas, req.Nombre, cancha.Id);

        // Cambiar de cancha madre altera qué se bloquea con qué: no se permite con reservas por delante
        if (req.PadreId != cancha.PadreId)
        {
            var familia = Familia(cancha.Id, todas).Concat(req.PadreId is long p ? Familia(p, todas) : []).ToList();
            if (await TieneOcupacionesFuturasAsync(familia))
                throw ErrorNegocio.Conflicto("No puedes cambiar la cancha madre mientras haya reservas o bloqueos pendientes en estas canchas.");
        }

        // Quitar un deporte que tiene reservas futuras dejaría esas reservas sin precio
        var quitados = cancha.Deportes.Select(d => d.DeporteId).Except(req.Deportes.Select(d => d.DeporteId)).ToList();
        if (quitados.Count > 0 && await db.Reservas.AnyAsync(r => r.CanchaId == cancha.Id && quitados.Contains(r.DeporteId)
                                                                  && EstadosActivos.Contains(r.Estado) && r.Fin > DateTime.UtcNow))
            throw ErrorNegocio.Conflicto("Hay reservas futuras con un deporte que intentas quitar. Cancélalas o espera a que pasen.");

        await CopiarAsync(req, cancha, todas);
        db.Tarifas.RemoveRange(cancha.Tarifas.Where(t => quitados.Contains(t.DeporteId)));
        await db.SaveChangesAsync();
        return await DetalleAsync(cancha.Id, usuarioId, rol);
    }

    /// <summary>Da de baja la cancha (no se borra para no perder el historial de reservas).</summary>
    public async Task EliminarAsync(long canchaId, long usuarioId, string rol)
    {
        var cancha = await CargarAsync(canchaId);
        await ExigirDuenoOPersonalAsync(cancha.Complejo, usuarioId, rol, soloDueno: true);
        if (await db.Canchas.AnyAsync(c => c.PadreId == canchaId && c.Activa))
            throw ErrorNegocio.Conflicto("Esta cancha tiene divisiones. Elimínalas o cámbialas de cancha madre primero.");
        if (await db.Reservas.AnyAsync(r => r.CanchaId == canchaId && EstadosActivos.Contains(r.Estado) && r.Fin > DateTime.UtcNow))
            throw ErrorNegocio.Conflicto("La cancha tiene reservas futuras. Cancélalas antes de eliminarla.");
        cancha.Activa = false;
        cancha.PadreId = null;
        await db.SaveChangesAsync();
    }

    /// <summary>Reemplaza el horario semanal. Un día que no se envía queda cerrado.</summary>
    public async Task<CanchaAdminDto> GuardarHorariosAsync(long canchaId, long usuarioId, string rol, List<HorarioDto> horarios, bool aplicarATodas)
    {
        var cancha = await CargarAsync(canchaId);
        await ExigirDuenoOPersonalAsync(cancha.Complejo, usuarioId, rol, soloDueno: true);
        if (horarios.Select(h => h.DiaSemana).Distinct().Count() != horarios.Count)
            throw ErrorNegocio.Invalido("Hay días repetidos en el horario.");
        foreach (var h in horarios)
        {
            if (h.DiaSemana is < 0 or > 6) throw ErrorNegocio.Invalido("El día debe ir de 0 (domingo) a 6 (sábado).");
            if (h.Apertura >= h.Cierre) throw ErrorNegocio.Invalido("La hora de apertura debe ser anterior al cierre.");
            if (h.Apertura.Minute != 0 || h.Cierre.Minute != 0) throw ErrorNegocio.Invalido("Los horarios van en horas completas (por ejemplo 08:00).");
        }

        var destino = aplicarATodas
            ? await db.Canchas.Include(c => c.Horarios).Where(c => c.ComplejoId == cancha.ComplejoId && c.Activa).ToListAsync()
            : [cancha];
        foreach (var c in destino)
        {
            db.HorariosAtencion.RemoveRange(c.Horarios);
            c.Horarios = horarios.Select(h => new HorarioAtencion { DiaSemana = h.DiaSemana, HoraApertura = h.Apertura, HoraCierre = h.Cierre }).ToList();
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(canchaId, usuarioId, rol);
    }

    /// <summary>Reemplaza las tarifas especiales (horario nocturno, fin de semana, feriados).</summary>
    public async Task<CanchaAdminDto> GuardarTarifasAsync(long canchaId, long usuarioId, string rol, List<TarifaDto> tarifas)
    {
        var cancha = await CargarAsync(canchaId);
        await ExigirDuenoOPersonalAsync(cancha.Complejo, usuarioId, rol, soloDueno: true);
        if (tarifas.Count > 100) throw ErrorNegocio.Invalido("Demasiadas tarifas.");
        var deportes = cancha.Deportes.Select(d => d.DeporteId).ToHashSet();
        foreach (var t in tarifas)
        {
            if (!deportes.Contains(t.DeporteId)) throw ErrorNegocio.Invalido("La tarifa es de un deporte que la cancha no tiene.");
            if (t.DiaSemana is < 0 or > 6) throw ErrorNegocio.Invalido("El día debe ir de 0 (domingo) a 6 (sábado).");
            if (t.HoraInicio >= t.HoraFin) throw ErrorNegocio.Invalido("En cada tarifa, la hora de inicio debe ser anterior a la final.");
            if (t.PrecioHora < 0) throw ErrorNegocio.Invalido("El precio no puede ser negativo.");
        }
        // Dos tarifas del mismo deporte y día no pueden solaparse: el precio sería ambiguo
        foreach (var g in tarifas.GroupBy(t => (t.DeporteId, t.DiaSemana, t.AplicaFeriado)))
        {
            var orden = g.OrderBy(t => t.HoraInicio).ToList();
            for (var i = 1; i < orden.Count; i++)
                if (orden[i].HoraInicio < orden[i - 1].HoraFin)
                    throw ErrorNegocio.Invalido("Hay dos tarifas del mismo deporte que se cruzan en el mismo día.");
        }

        db.Tarifas.RemoveRange(cancha.Tarifas);
        cancha.Tarifas = tarifas.Select(t => new Tarifa
        {
            DeporteId = t.DeporteId, DiaSemana = t.DiaSemana, HoraInicio = t.HoraInicio, HoraFin = t.HoraFin,
            PrecioHora = t.PrecioHora, AplicaFeriado = t.AplicaFeriado,
        }).ToList();
        await db.SaveChangesAsync();
        return await DetalleAsync(canchaId, usuarioId, rol);
    }

    // ----------------------------- equipo del complejo -----------------------------

    public async Task<List<EmpleadoDto>> EmpleadosAsync(long complejoId, long usuarioId, string rol)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirDuenoOPersonalAsync(complejo, usuarioId, rol, soloDueno: true);
        return await db.EmpleadosComplejo.Where(e => e.ComplejoId == complejoId)
            .OrderBy(e => e.Usuario.Nombre)
            .Select(e => new EmpleadoDto(e.UsuarioId, e.Usuario.Nombre, e.Usuario.Email, e.Permiso)).ToListAsync();
    }

    public async Task<EmpleadoDto> AgregarEmpleadoAsync(long complejoId, long usuarioId, string rol, EmpleadoRequest req)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirDuenoOPersonalAsync(complejo, usuarioId, rol, soloDueno: true);
        var email = req.Email.Trim().ToLowerInvariant();
        var usuario = await db.Usuarios.FirstOrDefaultAsync(u => u.Email == email)
                      ?? throw ErrorNegocio.NoEncontrado("Esa persona primero debe crear su cuenta en CanchaYa con ese correo.");
        if (usuario.Rol is Roles.Admin or Roles.SuperAdmin)
            throw ErrorNegocio.Invalido("Esa cuenta es de un administrador; no puede ser empleado.");
        if (await db.EmpleadosComplejo.AnyAsync(e => e.ComplejoId == complejoId && e.UsuarioId == usuario.Id))
            throw ErrorNegocio.Conflicto("Esa persona ya trabaja en este complejo.");

        usuario.Rol = Roles.Empleado;   // una cuenta de cliente pasa a ser de personal
        db.EmpleadosComplejo.Add(new EmpleadoComplejo { ComplejoId = complejoId, UsuarioId = usuario.Id, Permiso = req.Permiso });
        await db.SaveChangesAsync();
        return new EmpleadoDto(usuario.Id, usuario.Nombre, usuario.Email, req.Permiso);
    }

    public async Task QuitarEmpleadoAsync(long complejoId, long empleadoId, long usuarioId, string rol)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirDuenoOPersonalAsync(complejo, usuarioId, rol, soloDueno: true);
        var e = await db.EmpleadosComplejo.Include(x => x.Usuario).FirstOrDefaultAsync(x => x.ComplejoId == complejoId && x.UsuarioId == empleadoId)
                ?? throw ErrorNegocio.NoEncontrado("Esa persona no es parte del equipo.");
        db.EmpleadosComplejo.Remove(e);
        // Si ya no trabaja en ningún complejo, vuelve a ser cliente
        if (!await db.EmpleadosComplejo.AnyAsync(x => x.UsuarioId == empleadoId && x.ComplejoId != complejoId))
            e.Usuario.Rol = Roles.Cliente;
        await db.SaveChangesAsync();
    }

    // ----------------------------- auxiliares -----------------------------

    private async Task<Cancha> CargarAsync(long canchaId) =>
        await db.Canchas
            .Include(c => c.Complejo)
            .Include(c => c.Deportes).ThenInclude(d => d.Deporte)
            .Include(c => c.Horarios)
            .Include(c => c.Tarifas)
            .FirstOrDefaultAsync(c => c.Id == canchaId && c.Activa)
        ?? throw ErrorNegocio.NoEncontrado("Cancha no encontrada.");

    private async Task ExigirDuenoOPersonalAsync(Complejo complejo, long usuarioId, string rol, bool soloDueno)
    {
        if (rol == Roles.SuperAdmin || complejo.PropietarioId == usuarioId) return;
        if (!soloDueno && await db.EmpleadosComplejo.AnyAsync(e => e.ComplejoId == complejo.Id && e.UsuarioId == usuarioId)) return;
        throw ErrorNegocio.Prohibido(soloDueno ? "Solo el dueño del complejo puede hacer este cambio." : "No trabajas en este complejo.");
    }

    private async Task CopiarAsync(CanchaRequest req, Cancha cancha, List<Cancha> todas)
    {
        if (req.Deportes.Select(d => d.DeporteId).Distinct().Count() != req.Deportes.Count)
            throw ErrorNegocio.Invalido("Hay un deporte repetido en la cancha.");
        var ids = req.Deportes.Select(d => d.DeporteId).ToList();
        var existentes = await db.Deportes.Where(d => ids.Contains(d.Id)).Select(d => d.Id).ToListAsync();
        if (existentes.Count != ids.Count) throw ErrorNegocio.Invalido("Uno de los deportes no existe.");

        if (req.PadreId is long padreId)
        {
            if (padreId == cancha.Id) throw ErrorNegocio.Invalido("Una cancha no puede ser parte de sí misma.");
            var padre = todas.FirstOrDefault(c => c.Id == padreId)
                        ?? throw ErrorNegocio.Invalido("La cancha madre debe ser de este mismo complejo.");
            // Evita ciclos: la nueva madre no puede ser una división de esta cancha
            var visitadas = new HashSet<long>();
            for (Cancha? p = padre; p is not null && visitadas.Add(p.Id); p = todas.FirstOrDefault(c => c.Id == p.PadreId))
                if (p.PadreId == cancha.Id && cancha.Id != 0)
                    throw ErrorNegocio.Invalido("La cancha madre no puede ser una de sus propias divisiones.");
        }

        cancha.Nombre = req.Nombre.Trim();
        cancha.PadreId = req.PadreId;
        cancha.Superficie = req.Superficie;
        cancha.Techada = req.Techada;
        cancha.Iluminacion = req.Iluminacion;

        // Sincroniza deportes y precios base
        cancha.Deportes.RemoveAll(d => !ids.Contains(d.DeporteId));
        foreach (var d in req.Deportes)
        {
            var actual = cancha.Deportes.FirstOrDefault(x => x.DeporteId == d.DeporteId);
            if (actual is null) cancha.Deportes.Add(new CanchaDeporte { DeporteId = d.DeporteId, PrecioBase = d.PrecioBase });
            else actual.PrecioBase = d.PrecioBase;
        }
    }

    private static void ValidarNombre(IEnumerable<Cancha> todas, string nombre, long? excepto)
    {
        if (todas.Any(c => c.Id != excepto && string.Equals(c.Nombre.Trim(), nombre.Trim(), StringComparison.OrdinalIgnoreCase)))
            throw ErrorNegocio.Conflicto("Ya hay una cancha con ese nombre en el complejo.");
    }

    /// <summary>La cancha, sus madres y todas sus divisiones.</summary>
    private static List<long> Familia(long id, List<Cancha> todas)
    {
        var res = new HashSet<long> { id };
        var actual = todas.FirstOrDefault(x => x.Id == id);
        while (actual?.PadreId is long padreId && res.Add(padreId))
            actual = todas.FirstOrDefault(x => x.Id == padreId);
        var cola = new Queue<long>([id]);
        while (cola.Count > 0)
        {
            var sig = cola.Dequeue();
            foreach (var h in todas.Where(x => x.PadreId == sig))
                if (res.Add(h.Id)) cola.Enqueue(h.Id);
        }
        return res.ToList();
    }

    private Task<bool> TieneOcupacionesFuturasAsync(List<long> canchas)
    {
        var ahora = DateTime.UtcNow;
        return db.Ocupaciones.AnyAsync(o => canchas.Contains(o.CanchaId) && o.Rango.UpperBound > ahora);
    }

    private async Task<CanchaAdminDto> ADtoAsync(Cancha c)
    {
        var futuras = await db.Reservas.CountAsync(r => r.CanchaId == c.Id && EstadosActivos.Contains(r.Estado) && r.Fin > DateTime.UtcNow);
        var dto = new CanchaDto(c.Id, c.PadreId, c.Nombre, c.Superficie, c.Techada, c.Iluminacion,
            c.PosX, c.PosY, c.Ancho, c.Alto, c.Rotacion,
            c.Deportes.OrderBy(d => d.Deporte?.Nombre).Select(d => new CanchaDeporteDto(d.DeporteId, d.Deporte?.Nombre ?? "", d.Deporte?.Color ?? "#000000", d.PrecioBase)).ToList());
        return new CanchaAdminDto(dto,
            c.Horarios.OrderBy(h => h.DiaSemana).Select(h => new HorarioDto(h.DiaSemana, h.HoraApertura, h.HoraCierre)).ToList(),
            c.Tarifas.OrderBy(t => t.DeporteId).ThenBy(t => t.DiaSemana).ThenBy(t => t.HoraInicio)
                .Select(t => new TarifaDto(t.DeporteId, t.DiaSemana, t.HoraInicio, t.HoraFin, t.PrecioHora, t.AplicaFeriado)).ToList(),
            futuras);
    }

    /// <summary>El plano es libre: una cancha nueva se pone a la derecha de lo que ya está dibujado.</summary>
    private static (float x, float y, float w, float h) PosicionLibre(List<Cancha> canchas) =>
        canchas.Count == 0 ? (2f, 2f, 30f, 18f)
            : (canchas.Max(c => c.PosX + c.Ancho) + 4f, canchas.Min(c => c.PosY), 30f, 18f);
}
