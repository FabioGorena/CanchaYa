using System.Security.Cryptography;
using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Services;

/// <summary>
/// Torneos por equipos en un complejo.
/// Flujo: el complejo lo crea (queda con inscripciones abiertas) o un usuario lo propone y el complejo lo acepta.
/// Los capitanes inscriben su equipo y comparten un código para que se sumen los compañeros. Con el cupo lleno,
/// los equipos nuevos quedan en lista de espera y suben solos si alguien se retira. Al iniciar se sortea el
/// fixture: llave de eliminación (con "byes" si no es potencia de 2), liga todos contra todos o grupos + llave.
/// </summary>
public class TorneoService(CanchaYaDbContext db, ReservaService reservas)
{
    private static readonly string[] Visibles = [EstadosTorneo.Inscripciones, EstadosTorneo.EnCurso, EstadosTorneo.Finalizado];

    // =====================================================================
    // CONSULTAS
    // =====================================================================

    /// <summary>Torneos públicos: con inscripciones abiertas, en juego o terminados hace poco.</summary>
    public async Task<List<TorneoResumenDto>> ListarAsync(long? usuarioId, long? deporteId, long? complejoId)
    {
        var desde = HoraBolivia.Hoy().AddDays(-45);
        var q = Consulta().Where(t => t.Publico && Visibles.Contains(t.Estado) && t.FechaFin >= desde);
        if (deporteId is not null) q = q.Where(t => t.DeporteId == deporteId);
        if (complejoId is not null) q = q.Where(t => t.ComplejoId == complejoId);
        var lista = await q.ToListAsync();
        return lista
            .OrderBy(t => t.Estado == EstadosTorneo.Inscripciones ? 0 : t.Estado == EstadosTorneo.EnCurso ? 1 : 2)
            .ThenBy(t => t.FechaInicio)
            .Select(t => AResumen(t, usuarioId)).ToList();
    }

    /// <summary>Los que organizo y en los que juego.</summary>
    public async Task<List<TorneoResumenDto>> MiosAsync(long usuarioId)
    {
        var lista = await Consulta()
            .Where(t => t.OrganizadorId == usuarioId || t.Equipos.Any(e => e.Miembros.Any(m => m.UsuarioId == usuarioId)))
            .OrderByDescending(t => t.FechaInicio).ToListAsync();
        return lista.Select(t => AResumen(t, usuarioId)).ToList();
    }

    /// <summary>Todos los torneos del complejo, incluidas las solicitudes (para el dueño y su personal).</summary>
    public async Task<List<TorneoResumenDto>> DelComplejoAsync(long complejoId, long usuarioId, string rol)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, complejo)) throw ErrorNegocio.Prohibido("No trabajas en este complejo.");
        var lista = await Consulta().Where(t => t.ComplejoId == complejoId).ToListAsync();
        return lista
            .OrderBy(t => t.Estado == EstadosTorneo.Solicitado ? 0 : t.Estado == EstadosTorneo.EnCurso ? 1 : t.Estado == EstadosTorneo.Inscripciones ? 2 : 3)
            .ThenByDescending(t => t.FechaInicio)
            .Select(t => AResumen(t, usuarioId)).ToList();
    }

    public async Task<TorneoDetalleDto> DetalleAsync(long id, long? usuarioId, string? rol)
    {
        var t = await CargarAsync(id, seguimiento: false);
        var gestiono = usuarioId is long u && await GestionaAsync(t, u, rol!);
        var programo = usuarioId is long u2 && await reservas.TrabajaEnAsync(u2, rol!, t.Complejo);
        // Un torneo que aún no aceptan (o rechazado) solo lo ven su organizador y el complejo
        if (!Visibles.Contains(t.Estado) && t.Estado != EstadosTorneo.Cancelado && !gestiono)
            throw ErrorNegocio.NoEncontrado("Torneo no encontrado.");

        var mio = usuarioId is null ? null : t.Equipos.FirstOrDefault(e => e.Estado != EstadosEquipo.Retirado && e.Miembros.Any(m => m.UsuarioId == usuarioId));
        EquipoDto AEquipo(Equipo e)
        {
            var ve = gestiono || e == mio;
            return new(e.Id, e.Nombre, e.Color, e.Estado, e.Grupo, e.CapitanId, e.Capitan.Nombre,
                ve ? e.Codigo : null,
                e.Miembros.OrderByDescending(m => m.EsCapitan).ThenBy(m => m.UnidoEn)
                    .Select(m => new MiembroDto(m.UsuarioId, m.Usuario.Nombre, m.Usuario.FotoUrl, m.EsCapitan)).ToList(),
                e.PagoEstado, ve && e.PagoVence is not null ? HoraBolivia.AOffset(e.PagoVence.Value) : null,
                ve ? e.ComprobanteUrl : null, ve ? e.MotivoPago : null);
        }

        // Los retirados no se muestran, salvo que el complejo todavía les deba la devolución
        var equipos = t.Equipos.Where(e => e.Estado != EstadosEquipo.Retirado || gestiono && e.PagoEstado == EstadosPago.Reembolso)
            .OrderBy(e => e.Estado == EstadosEquipo.Espera ? 1 : 0).ThenBy(e => e.Grupo).ThenBy(e => e.CreadoEn).ToList();
        var misInv = usuarioId is null || mio is not null ? [] : (await db.Invitaciones.AsNoTracking()
                .Where(i => i.TorneoId == t.Id && i.UsuarioId == usuarioId && i.Estado == EstadosInvitacion.Pendiente)
                .Select(i => new { i.Id, i.EquipoId, Equipo = i.Equipo.Nombre, i.Equipo.Color, Por = i.Invitador.Nombre, i.CreadoEn }).ToListAsync())
            .Select(i => new InvitacionDto(i.Id, t.Id, t.Nombre, t.Deporte.Nombre, i.EquipoId, i.Equipo, i.Color, i.Por, HoraBolivia.AOffset(i.CreadoEn))).ToList();
        var pendientes = mio is null ? [] : await db.Invitaciones.AsNoTracking()
            .Where(i => i.EquipoId == mio.Id && i.Estado == EstadosInvitacion.Pendiente).Select(i => i.Usuario.Nombre).ToListAsync();
        return new TorneoDetalleDto(
            AResumen(t, usuarioId), t.Descripcion, t.MinEquipos, t.JugadoresMin, t.JugadoresMax, t.MotivoRechazo, gestiono, programo,
            t.Complejo.Direccion, t.Complejo.Latitud, t.Complejo.Longitud, t.Complejo.Telefono,
            mio is null ? null : AEquipo(mio),
            equipos.Select(AEquipo).ToList(),
            t.Partidos.OrderBy(p => p.Fase == FasesPartido.Eliminatoria ? 1 : 0).ThenBy(p => p.Grupo).ThenBy(p => p.Ronda).ThenBy(p => p.Orden)
                .Select(APartido).ToList(),
            Tabla(t), misInv, pendientes,
            Desglose(t), Cobra(t) ? t.Complejo.QrPagoUrl : null,
            gestiono ? Caja(t) : null,
            await reservas.TrabajaEnAsync(t.OrganizadorId, t.Organizador.Rol, t.Complejo),
            await HorarioAsync(t));
    }

    private async Task<HorarioTorneoDto> HorarioAsync(Torneo t)
    {
        var dePartidos = t.Partidos.Where(p => p.BloqueoId != null).Select(p => p.BloqueoId!.Value).ToList();
        var apartados = await db.Bloqueos.AsNoTracking().Where(b => b.TorneoId == t.Id && !dePartidos.Contains(b.Id))
            .Select(b => new { b.CanchaId, b.Cancha.Nombre }).ToListAsync();
        var canchas = apartados.DistinctBy(b => b.CanchaId).OrderBy(b => b.Nombre).Select(b => new CanchaApartadaDto(b.CanchaId, b.Nombre)).ToList();
        return new HorarioTorneoDto(t.DiasSemana, t.HoraInicio?.ToString("HH:mm"), t.HoraFin?.ToString("HH:mm"), t.CanchasNecesarias, canchas, DiasDelTorneo(t).Count);
    }

    // =====================================================================
    // HORARIO APARTADO
    // =====================================================================

    private static TimeOnly? Hora(string? h) => TimeOnly.TryParse(h, out var x) ? x : null;

    /// <summary>Fechas en que se juega: del inicio al fin, solo los días de la semana elegidos.</summary>
    private static List<DateOnly> DiasDelTorneo(Torneo t) => DiasDelTorneo(t.FechaInicio, t.FechaFin, t.DiasSemana);

    private static List<DateOnly> DiasDelTorneo(DateOnly desde, DateOnly hasta, int mascara)
    {
        var l = new List<DateOnly>();
        for (var d = desde; d <= hasta && l.Count <= 120; d = d.AddDays(1))
            if (mascara == 0 || (mascara & (1 << (int)d.DayOfWeek)) != 0) l.Add(d);
        return l;
    }

    /// <summary>Un turno por cancha por día (los que ya terminaron no se apartan).</summary>
    private static List<(long, DateTime, DateTime)> Turnos(DateOnly desde, DateOnly hasta, int mascara, TimeOnly ini, TimeOnly fin, IEnumerable<long> canchas)
    {
        var ahora = DateTime.UtcNow;
        return [.. from d in DiasDelTorneo(desde, hasta, mascara)
                   from c in canchas
                   let a = HoraBolivia.AUtc(d, ini)
                   let b = HoraBolivia.AUtc(d, fin)
                   where b > ahora
                   select (c, a < ahora ? ahora : a, b)];
    }

    private static void ValidarHorario(DateOnly desde, DateOnly hasta, int mascara, TimeOnly? ini, TimeOnly? fin)
    {
        if (ini is null || fin is null) throw ErrorNegocio.Invalido("Indica de qué hora a qué hora se juega.");
        if (fin <= ini) throw ErrorNegocio.Invalido("La hora de fin tiene que ser después de la de inicio.");
        if ((fin.Value - ini.Value).TotalHours > 14) throw ErrorNegocio.Invalido("Un día de torneo puede ocupar como mucho 14 horas.");
        var dias = DiasDelTorneo(desde, hasta, mascara).Count;
        if (dias == 0) throw ErrorNegocio.Invalido("Entre esas fechas no cae ninguno de los días elegidos.");
        if (dias > 60) throw ErrorNegocio.Invalido("Son demasiados días de juego (máximo 60). Elige menos días de la semana.");
    }

    /// <summary>Valida que las canchas sean del complejo y sirvan para el deporte.</summary>
    private async Task<List<long>> CanchasValidasAsync(long complejoId, long deporteId, List<long>? ids, int necesarias)
    {
        if (ids is null || ids.Count == 0) throw ErrorNegocio.Invalido("Elige qué canchas se usan para el torneo.");
        ids = ids.Distinct().ToList();
        if (ids.Count > 6) throw ErrorNegocio.Invalido("Como mucho 6 canchas por torneo.");
        var ok = await db.Canchas.Where(c => ids.Contains(c.Id) && c.ComplejoId == complejoId && c.Activa && c.Deportes.Any(d => d.DeporteId == deporteId)).CountAsync();
        if (ok != ids.Count) throw ErrorNegocio.Invalido("Alguna de esas canchas no es de este complejo o no sirve para ese deporte.");
        return ids;
    }

    /// <summary>Para elegir canchas: cuántos choques tendría cada cancha del deporte con ese horario.</summary>
    public async Task<List<CanchaDisponibleDto>> DisponibilidadAsync(DisponibilidadRequest req)
    {
        var ini = Hora(req.HoraInicio); var fin = Hora(req.HoraFin);
        ValidarHorario(req.FechaInicio, req.FechaFin, req.DiasSemana, ini, fin);
        var canchas = await db.Canchas.AsNoTracking()
            .Where(c => c.ComplejoId == req.ComplejoId && c.Activa && c.Deportes.Any(d => d.DeporteId == req.DeporteId))
            .OrderBy(c => c.Nombre).Select(c => new { c.Id, c.Nombre }).ToListAsync();
        var turnos = Turnos(req.FechaInicio, req.FechaFin, req.DiasSemana, ini!.Value, fin!.Value, canchas.Select(c => c.Id));
        var choques = await reservas.ChoquesAsync(req.ComplejoId, turnos, req.TorneoId);
        return canchas.Select(c => { var l = choques.GetValueOrDefault(c.Id) ?? []; return new CanchaDisponibleDto(c.Id, c.Nombre, l.Count, l.Take(4).ToList()); }).ToList();
    }

    /// <summary>Aparta el horario en esas canchas (si ya tenía, primero suelta lo que falta jugar).</summary>
    private async Task ApartarHorarioAsync(Torneo t, List<long> canchas, long usuarioId)
    {
        var turnos = Turnos(t.FechaInicio, t.FechaFin, t.DiasSemana, t.HoraInicio!.Value, t.HoraFin!.Value, canchas);
        // Primero se revisan choques (sin contar lo que ya es del torneo); recién si está todo libre se suelta lo anterior
        var choques = await reservas.ChoquesAsync(t.ComplejoId, turnos, t.Id);
        if (choques.Any(c => c.Value.Count > 0)) await reservas.ApartarTurnosTorneoAsync(t.ComplejoId, t.Id, turnos, "", usuarioId); // lanza el error con el detalle
        var dePartidos = t.Partidos.Where(p => p.BloqueoId != null).Select(p => p.BloqueoId!.Value).ToList();
        await db.Bloqueos.Where(b => b.TorneoId == t.Id && !dePartidos.Contains(b.Id) && b.Fin > DateTime.UtcNow).ExecuteDeleteAsync();
        await reservas.ApartarTurnosTorneoAsync(t.ComplejoId, t.Id, turnos, $"Torneo: {t.Nombre}", usuarioId);
    }

    /// <summary>El complejo elige (o cambia) las canchas que quedan apartadas para el torneo.</summary>
    public async Task<TorneoDetalleDto> CambiarHorarioAsync(long id, long usuarioId, string rol, HorarioRequest req)
    {
        var t = await CargarAsync(id);
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo)) throw ErrorNegocio.Prohibido("Solo el complejo aparta sus canchas.");
        if (t.Estado is not (EstadosTorneo.Inscripciones or EstadosTorneo.EnCurso)) throw ErrorNegocio.Conflicto("Este torneo ya no está activo.");
        if (t.HoraInicio is null) throw ErrorNegocio.Invalido("Este torneo no tiene horario definido.");
        await ApartarHorarioAsync(t, await CanchasValidasAsync(t.ComplejoId, t.DeporteId, req.CanchaIds, t.CanchasNecesarias), usuarioId);
        return await DetalleAsync(id, usuarioId, rol);
    }

    private static bool Cobra(Torneo t) => t.PrecioInscripcion > 0;

    private static DesgloseDto Desglose(Torneo t) =>
        new(t.PrecioInscripcion, t.PrecioInscripcion - t.FondoPremio - t.GananciaOrganizador, t.FondoPremio, t.GananciaOrganizador);

    private static CajaDto Caja(Torneo t)
    {
        var activos = t.Equipos.Where(e => e.Estado != EstadosEquipo.Retirado || e.PagoEstado is EstadosPago.Reembolso or EstadosPago.Reembolsado).ToList();
        var pagados = activos.Count(e => e.PagoEstado == EstadosPago.Pagado);
        return new(pagados, activos.Count(e => e.PagoEstado == EstadosPago.Revision), activos.Count(e => e.PagoEstado == EstadosPago.Pendiente),
            pagados * t.PrecioInscripcion, pagados * t.FondoPremio, pagados * t.GananciaOrganizador,
            activos.Count(e => e.PagoEstado == EstadosPago.Reembolso),
            t.OrganizadorPagadoEn is null ? null : HoraBolivia.AOffset(t.OrganizadorPagadoEn.Value),
            t.OrganizadorRecibidoEn is null ? null : HoraBolivia.AOffset(t.OrganizadorRecibidoEn.Value));
    }

    // =====================================================================
    // CREAR Y ACEPTAR
    // =====================================================================

    /// <summary>Si lo crea el personal del complejo queda con inscripciones abiertas; si lo propone un usuario, el complejo debe aceptarlo.</summary>
    public async Task<TorneoDetalleDto> CrearAsync(long usuarioId, string rol, TorneoRequest req)
    {
        if (!FormatosTorneo.Todos.Contains(req.Formato)) throw ErrorNegocio.Invalido("Formato no válido.");
        if (req.JugadoresMax < req.JugadoresMin) throw ErrorNegocio.Invalido("El máximo de jugadores no puede ser menor al mínimo.");
        if (req.MinEquipos > req.CupoEquipos) throw ErrorNegocio.Invalido("El mínimo de equipos no puede ser mayor al cupo.");
        if (req.Formato == FormatosTorneo.Grupos && req.MinEquipos < 6) throw ErrorNegocio.Invalido("Grupos y eliminación necesita al menos 6 equipos.");
        if (req.FechaFin < req.FechaInicio) throw ErrorNegocio.Invalido("La fecha de fin no puede ser antes del inicio.");
        if (req.FechaInicio < HoraBolivia.Hoy()) throw ErrorNegocio.Invalido("El torneo no puede empezar en el pasado.");
        var cierre = req.CierreInscripciones.UtcDateTime;
        if (cierre <= DateTime.UtcNow) throw ErrorNegocio.Invalido("El cierre de inscripciones debe ser en el futuro.");
        if (cierre > HoraBolivia.AUtc(req.FechaInicio, new TimeOnly(23, 59))) throw ErrorNegocio.Invalido("Las inscripciones deben cerrar antes de que empiece.");

        var complejo = await db.Complejos.Include(c => c.Canchas).ThenInclude(k => k.Deportes)
                           .FirstOrDefaultAsync(c => c.Id == req.ComplejoId && c.Estado == EstadosComplejo.Aprobado)
                       ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        if (!complejo.Canchas.Any(k => k.Activa && k.Deportes.Any(d => d.DeporteId == req.DeporteId)))
            throw ErrorNegocio.Invalido("Ese complejo no tiene canchas para ese deporte.");

        var horaIni = Hora(req.HoraInicio); var horaFin = Hora(req.HoraFin);
        ValidarHorario(req.FechaInicio, req.FechaFin, req.DiasSemana, horaIni, horaFin);
        var personal = await reservas.TrabajaEnAsync(usuarioId, rol, complejo);
        // El complejo elige ya sus canchas; si lo propone un jugador, las elige el complejo al aceptar
        var canchasElegidas = personal ? await CanchasValidasAsync(complejo.Id, req.DeporteId, req.CanchaIds, req.CanchasNecesarias) : null;
        // El organizador solo puede ganar si NO es del complejo, y como mucho el 20 % de cada inscripción
        var ganancia = personal ? 0 : req.GananciaOrganizador;
        if (ganancia > req.PrecioInscripcion * 0.2m) throw ErrorNegocio.Invalido("Tu ganancia puede ser como mucho el 20 % de la inscripción.");
        if (req.FondoPremio + ganancia > req.PrecioInscripcion) throw ErrorNegocio.Invalido("El premio y tu ganancia no pueden sumar más que la inscripción.");
        if (req.PrecioInscripcion > 0 && complejo.QrPagoUrl is null && personal)
            throw ErrorNegocio.Invalido("Para cobrar inscripción, primero sube el QR de cobro del complejo en Configuración.");
        var t = new Torneo
        {
            ComplejoId = complejo.Id, OrganizadorId = usuarioId, DeporteId = req.DeporteId,
            Nombre = req.Nombre.Trim(), Descripcion = string.IsNullOrWhiteSpace(req.Descripcion) ? null : req.Descripcion.Trim(),
            Formato = req.Formato, Publico = req.Publico, CupoEquipos = req.CupoEquipos, MinEquipos = req.MinEquipos,
            JugadoresMin = req.JugadoresMin, JugadoresMax = req.JugadoresMax, PrecioInscripcion = req.PrecioInscripcion,
            FondoPremio = req.FondoPremio, GananciaOrganizador = ganancia,
            DiasSemana = req.DiasSemana, HoraInicio = horaIni, HoraFin = horaFin, CanchasNecesarias = req.CanchasNecesarias,
            Premio = string.IsNullOrWhiteSpace(req.Premio) ? null : req.Premio.Trim(),
            FechaInicio = req.FechaInicio, FechaFin = req.FechaFin, CierreInscripciones = cierre,
            Estado = personal ? EstadosTorneo.Inscripciones : EstadosTorneo.Solicitado,
        };
        if (canchasElegidas is not null)
        {
            // Antes de crear nada, que esté todo libre
            var choques = await reservas.ChoquesAsync(complejo.Id, Turnos(t.FechaInicio, t.FechaFin, t.DiasSemana, horaIni!.Value, horaFin!.Value, canchasElegidas));
            if (choques.Any(c => c.Value.Count > 0))
                await reservas.ApartarTurnosTorneoAsync(complejo.Id, 0, Turnos(t.FechaInicio, t.FechaFin, t.DiasSemana, horaIni!.Value, horaFin!.Value, canchasElegidas), "", usuarioId);
        }
        db.Torneos.Add(t);
        if (!personal)
            Avisar(complejo.PropietarioId, "Nueva solicitud de torneo",
                $"Te proponen \"{t.Nombre}\" del {t.FechaInicio:dd/MM} al {t.FechaFin:dd/MM}" +
                (t.PrecioInscripcion > 0 ? $": inscripción Bs {t.PrecioInscripcion:0.##} (Bs {t.PrecioInscripcion - t.FondoPremio - ganancia:0.##} para ti por equipo)." : ".") +
                " Revísalo en Torneos para aceptarlo o rechazarlo.");
        await db.SaveChangesAsync();
        if (canchasElegidas is not null)
        {
            try { await ApartarHorarioAsync(await CargarAsync(t.Id), canchasElegidas, usuarioId); }
            catch { await db.Torneos.Where(x => x.Id == t.Id).ExecuteDeleteAsync(); throw; }
        }
        return await DetalleAsync(t.Id, usuarioId, rol);
    }

    public async Task<TorneoDetalleDto> ResponderAsync(long id, long usuarioId, string rol, ResponderTorneoRequest req)
    {
        var t = await CargarAsync(id);
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo)) throw ErrorNegocio.Prohibido("Solo el complejo puede responder la solicitud.");
        if (t.Estado != EstadosTorneo.Solicitado) throw ErrorNegocio.Conflicto("Esta solicitud ya fue respondida.");
        if (req.Aceptar)
        {
            if (Cobra(t) && t.Complejo.QrPagoUrl is null)
                throw ErrorNegocio.Invalido("Este torneo cobra inscripción: primero sube el QR de cobro del complejo en Configuración.");
            if (t.HoraInicio is not null)
                await ApartarHorarioAsync(t, await CanchasValidasAsync(t.ComplejoId, t.DeporteId, req.CanchaIds, t.CanchasNecesarias), usuarioId);
            t.Estado = EstadosTorneo.Inscripciones;
            if (t.CierreInscripciones <= DateTime.UtcNow) t.CierreInscripciones = HoraBolivia.AUtc(t.FechaInicio, new TimeOnly(0, 0)).AddHours(-1);
            Avisar(t.OrganizadorId, "¡Aceptaron tu torneo!", $"{t.Complejo.Nombre} aceptó \"{t.Nombre}\". Ya se pueden inscribir equipos.");
        }
        else
        {
            t.Estado = EstadosTorneo.Rechazado;
            t.MotivoRechazo = string.IsNullOrWhiteSpace(req.Motivo) ? null : req.Motivo.Trim();
            Avisar(t.OrganizadorId, "Tu torneo no fue aceptado",
                $"{t.Complejo.Nombre} no aceptó \"{t.Nombre}\"{(t.MotivoRechazo is null ? "." : $": {t.MotivoRechazo}")}");
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    public async Task<TorneoDetalleDto> CancelarAsync(long id, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        if (!await GestionaAsync(t, usuarioId, rol)) throw ErrorNegocio.Prohibido("No organizas este torneo.");
        if (t.Estado is EstadosTorneo.Finalizado or EstadosTorneo.Cancelado or EstadosTorneo.Rechazado)
            throw ErrorNegocio.Conflicto("Este torneo ya terminó.");
        t.Estado = EstadosTorneo.Cancelado;
        foreach (var p in t.Partidos.Where(p => p.BloqueoId is not null && p.Estado == "pendiente")) p.BloqueoId = null;
        await reservas.LiberarTorneoAsync(t.Id);   // su horario y los partidos apartados vuelven a estar libres
        foreach (var u in Jugadores(t)) Avisar(u, "Torneo cancelado", $"Se canceló \"{t.Nombre}\".");
        MarcarReembolsos(t);
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Los equipos que ya pagaron quedan esperando su devolución; los que no, simplemente se liberan.</summary>
    private void MarcarReembolsos(Torneo t)
    {
        foreach (var e in t.Equipos)
        {
            if (e.PagoEstado == EstadosPago.Pagado)
            {
                e.PagoEstado = EstadosPago.Reembolso;
                Avisar(e.CapitanId, "Te devolverán la inscripción", $"{t.Complejo.Nombre} tiene que devolverte Bs {t.PrecioInscripcion:0.##} de \"{t.Nombre}\".");
            }
            else if (e.PagoEstado is EstadosPago.Pendiente or EstadosPago.Revision) e.PagoEstado = null;
        }
        if (t.Equipos.Any(e => e.PagoEstado == EstadosPago.Reembolso))
            Avisar(t.Complejo.PropietarioId, "Inscripciones por devolver", $"Se canceló \"{t.Nombre}\": devuelve la inscripción a los equipos que pagaron y márcalo en Torneos.");
    }

    // =====================================================================
    // EQUIPOS
    // =====================================================================

    public async Task<TorneoDetalleDto> InscribirAsync(long id, long usuarioId, string rol, EquipoRequest req)
    {
        var t = await CargarAsync(id);
        ExigirInscripciones(t);
        if (EnEquipo(t, usuarioId) is not null) throw ErrorNegocio.Conflicto("Ya estás en un equipo de este torneo.");
        var nombre = req.Nombre.Trim();
        if (t.Equipos.Any(e => e.Estado != EstadosEquipo.Retirado && string.Equals(e.Nombre, nombre, StringComparison.OrdinalIgnoreCase)))
            throw ErrorNegocio.Conflicto("Ya hay un equipo con ese nombre.");

        var inscritos = t.Equipos.Count(e => e.Estado == EstadosEquipo.Inscrito);
        var e = new Equipo
        {
            TorneoId = t.Id, Nombre = nombre, CapitanId = usuarioId, Codigo = await CodigoNuevoAsync(),
            Color = req.Color ?? Colores[t.Equipos.Count % Colores.Length],
            Estado = inscritos < t.CupoEquipos ? EstadosEquipo.Inscrito : EstadosEquipo.Espera,
        };
        if (e.Estado == EstadosEquipo.Inscrito) PedirPago(t, e);
        e.Miembros.Add(new EquipoMiembro { UsuarioId = usuarioId, TorneoId = t.Id, EsCapitan = true });
        t.Equipos.Add(e);
        Avisar(t.OrganizadorId, "Nuevo equipo inscrito", $"{e.Nombre} se inscribió en \"{t.Nombre}\"{(e.Estado == EstadosEquipo.Espera ? " (lista de espera)" : "")}.");
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Se suma a un equipo con el código que compartió el capitán.</summary>
    public async Task<TorneoDetalleDto> UnirseAsync(long usuarioId, string rol, UnirseRequest req)
    {
        var codigo = req.Codigo.Trim().ToUpperInvariant();
        var equipo = await db.Equipos.AsNoTracking().FirstOrDefaultAsync(e => e.Codigo == codigo && e.Estado != EstadosEquipo.Retirado)
                     ?? throw ErrorNegocio.NoEncontrado("No hay ningún equipo con ese código.");
        var t = await CargarAsync(equipo.TorneoId);
        await SumarAsync(t, t.Equipos.First(x => x.Id == equipo.Id), usuarioId);
        await db.SaveChangesAsync();
        return await DetalleAsync(t.Id, usuarioId, rol);
    }

    /// <summary>Mete al usuario en el equipo (validando cupo de jugadores y que no esté en otro).</summary>
    private async Task SumarAsync(Torneo t, Equipo e, long usuarioId)
    {
        if (t.Estado is not (EstadosTorneo.Inscripciones or EstadosTorneo.EnCurso)) throw ErrorNegocio.Conflicto("Este torneo ya no admite jugadores.");
        var actual = EnEquipo(t, usuarioId);
        if (actual?.Id == e.Id) throw ErrorNegocio.Conflicto("Ya estás en este equipo.");
        if (actual is not null) throw ErrorNegocio.Conflicto($"Ya juegas en {actual.Nombre} en este torneo.");
        if (e.Miembros.Count >= t.JugadoresMax) throw ErrorNegocio.Conflicto($"{e.Nombre} ya tiene {t.JugadoresMax} jugadores, el máximo.");
        e.Miembros.Add(new EquipoMiembro { UsuarioId = usuarioId, TorneoId = t.Id });
        var u = await db.Usuarios.FindAsync(usuarioId);
        Avisar(e.CapitanId, "Se sumó un jugador", $"{u?.Nombre} se unió a {e.Nombre}.");
        // Las demás invitaciones que tenía en este torneo ya no sirven
        await db.Invitaciones.Where(i => i.TorneoId == t.Id && i.UsuarioId == usuarioId && i.Estado == EstadosInvitacion.Pendiente)
            .ExecuteUpdateAsync(x => x.SetProperty(i => i.Estado, i => i.EquipoId == e.Id ? EstadosInvitacion.Aceptada : EstadosInvitacion.Rechazada));
    }

    // =====================================================================
    // INVITACIONES DIRECTAS
    // =====================================================================

    /// <summary>Jugadores que se pueden invitar: buscados por nombre o correo exacto, sin equipo en este torneo.</summary>
    public async Task<List<CandidatoDto>> CandidatosAsync(long id, long usuarioId, string q)
    {
        var t = await CargarAsync(id, seguimiento: false);
        var e = EnEquipo(t, usuarioId) ?? throw ErrorNegocio.Prohibido("Primero entra a un equipo.");
        q = (q ?? "").Trim().ToLowerInvariant();
        if (q.Length < 2) return [];
        var ocupados = Jugadores(t).ToHashSet();
        var invitados = await db.Invitaciones.Where(i => i.EquipoId == e.Id && i.Estado == EstadosInvitacion.Pendiente).Select(i => i.UsuarioId).ToListAsync();
        var lista = await db.Usuarios.AsNoTracking()
            .Where(u => u.Activo && u.Rol == "cliente" && (u.Nombre.ToLower().Contains(q) || u.Email.ToLower() == q))
            .OrderBy(u => u.Nombre).Take(20)
            .Select(u => new { u.Id, u.Nombre, u.FotoUrl }).ToListAsync();
        return lista.Where(u => !ocupados.Contains(u.Id)).Take(8)
            .Select(u => new CandidatoDto(u.Id, u.Nombre, u.FotoUrl, invitados.Contains(u.Id))).ToList();
    }

    public async Task<TorneoDetalleDto> InvitarAsync(long id, long usuarioId, string rol, InvitarRequest req)
    {
        var t = await CargarAsync(id);
        if (t.Estado is not (EstadosTorneo.Inscripciones or EstadosTorneo.EnCurso)) throw ErrorNegocio.Conflicto("Este torneo ya no admite jugadores.");
        var e = EnEquipo(t, usuarioId) ?? throw ErrorNegocio.Prohibido("Primero entra a un equipo.");
        if (e.Miembros.Count >= t.JugadoresMax) throw ErrorNegocio.Conflicto($"{e.Nombre} ya tiene {t.JugadoresMax} jugadores, el máximo.");
        var invitado = await db.Usuarios.FindAsync(req.UsuarioId) ?? throw ErrorNegocio.NoEncontrado("Ese usuario no existe.");
        if (EnEquipo(t, invitado.Id) is { } otro) throw ErrorNegocio.Conflicto($"{invitado.Nombre} ya juega en {otro.Nombre}.");
        var inv = await db.Invitaciones.FirstOrDefaultAsync(i => i.EquipoId == e.Id && i.UsuarioId == invitado.Id);
        if (inv is null) db.Invitaciones.Add(new InvitacionEquipo { EquipoId = e.Id, TorneoId = t.Id, UsuarioId = invitado.Id, InvitadoPor = usuarioId });
        else if (inv.Estado == EstadosInvitacion.Pendiente) throw ErrorNegocio.Conflicto($"Ya invitaste a {invitado.Nombre}.");
        else { inv.Estado = EstadosInvitacion.Pendiente; inv.CreadoEn = DateTime.UtcNow; inv.InvitadoPor = usuarioId; }
        var yo = await db.Usuarios.FindAsync(usuarioId);
        Avisar(invitado.Id, "Te invitaron a un equipo", $"{yo?.Nombre} te invita a jugar con {e.Nombre} en \"{t.Nombre}\". Ábrelo en Torneos para aceptar.");
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Invitaciones pendientes que recibí (de torneos que todavía admiten jugadores).</summary>
    public async Task<List<InvitacionDto>> MisInvitacionesAsync(long usuarioId)
    {
        var l = await db.Invitaciones.AsNoTracking()
            .Where(i => i.UsuarioId == usuarioId && i.Estado == EstadosInvitacion.Pendiente)
            .Join(db.Torneos.Where(t => t.Estado == EstadosTorneo.Inscripciones || t.Estado == EstadosTorneo.EnCurso), i => i.TorneoId, t => t.Id,
                (i, t) => new { i.Id, i.TorneoId, Torneo = t.Nombre, Deporte = t.Deporte.Nombre, i.EquipoId, Equipo = i.Equipo.Nombre, i.Equipo.Color, Por = i.Invitador.Nombre, i.CreadoEn })
            .OrderByDescending(x => x.CreadoEn).ToListAsync();
        return l.Select(x => new InvitacionDto(x.Id, x.TorneoId, x.Torneo, x.Deporte, x.EquipoId, x.Equipo, x.Color, x.Por, HoraBolivia.AOffset(x.CreadoEn))).ToList();
    }

    public async Task<TorneoDetalleDto> ResponderInvitacionAsync(long invitacionId, long usuarioId, string rol, ResponderInvitacionRequest req)
    {
        var inv = await db.Invitaciones.FirstOrDefaultAsync(i => i.Id == invitacionId && i.UsuarioId == usuarioId)
                  ?? throw ErrorNegocio.NoEncontrado("Invitación no encontrada.");
        if (inv.Estado != EstadosInvitacion.Pendiente) throw ErrorNegocio.Conflicto("Esa invitación ya se respondió.");
        var t = await CargarAsync(inv.TorneoId);
        var e = t.Equipos.FirstOrDefault(x => x.Id == inv.EquipoId && x.Estado != EstadosEquipo.Retirado)
                ?? throw ErrorNegocio.Conflicto("Ese equipo ya no está en el torneo.");
        if (req.Aceptar) await SumarAsync(t, e, usuarioId);
        else
        {
            inv.Estado = EstadosInvitacion.Rechazada;
            var u = await db.Usuarios.FindAsync(usuarioId);
            Avisar(inv.InvitadoPor, "Invitación rechazada", $"{u?.Nombre} no podrá jugar con {e.Nombre}.");
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(t.Id, usuarioId, rol);
    }

    /// <summary>El jugador deja su equipo. Si era el capitán, pasa la capitanía; si quedaba solo, el equipo se retira.</summary>
    public async Task<TorneoDetalleDto> SalirAsync(long id, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        var e = EnEquipo(t, usuarioId) ?? throw ErrorNegocio.NoEncontrado("No estás en ningún equipo de este torneo.");
        if (t.Estado != EstadosTorneo.Inscripciones) throw ErrorNegocio.Conflicto("El torneo ya empezó: habla con el organizador.");
        var m = e.Miembros.First(x => x.UsuarioId == usuarioId);
        e.Miembros.Remove(m);
        db.EquiposMiembro.Remove(m);
        if (e.Miembros.Count == 0) Retirar(t, e);
        else if (m.EsCapitan)
        {
            var nuevo = e.Miembros.OrderBy(x => x.UnidoEn).First();
            nuevo.EsCapitan = true;
            e.CapitanId = nuevo.UsuarioId;
            Avisar(nuevo.UsuarioId, "Ahora eres el capitán", $"Eres el capitán de {e.Nombre} en \"{t.Nombre}\".");
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>El capitán (o el organizador) retira el equipo. Sube el primero de la lista de espera.</summary>
    public async Task<TorneoDetalleDto> RetirarEquipoAsync(long id, long equipoId, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        var e = t.Equipos.FirstOrDefault(x => x.Id == equipoId && x.Estado != EstadosEquipo.Retirado)
                ?? throw ErrorNegocio.NoEncontrado("Equipo no encontrado.");
        if (e.CapitanId != usuarioId && !await GestionaAsync(t, usuarioId, rol)) throw ErrorNegocio.Prohibido("Solo el capitán puede retirar el equipo.");
        if (t.Estado != EstadosTorneo.Inscripciones) throw ErrorNegocio.Conflicto("El torneo ya empezó.");
        Retirar(t, e);
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Si el torneo cobra, el equipo tiene 24 h (o hasta el cierre) para pagar y no perder el cupo.</summary>
    private static void PedirPago(Torneo t, Equipo e)
    {
        if (!Cobra(t)) return;
        e.PagoEstado = EstadosPago.Pendiente;
        var limite = DateTime.UtcNow.AddHours(24);
        e.PagoVence = limite < t.CierreInscripciones ? limite : t.CierreInscripciones;
    }

    private void Retirar(Torneo t, Equipo e)
    {
        var liberaCupo = e.Estado == EstadosEquipo.Inscrito;
        e.Estado = EstadosEquipo.Retirado;
        if (e.PagoEstado == EstadosPago.Pagado)
        {
            e.PagoEstado = EstadosPago.Reembolso;
            Avisar(t.Complejo.PropietarioId, "Inscripción por devolver", $"{e.Nombre} se retiró de \"{t.Nombre}\": devuélvele Bs {t.PrecioInscripcion:0.##} y márcalo en Torneos.");
        }
        else if (e.PagoEstado is EstadosPago.Pendiente or EstadosPago.Revision) e.PagoEstado = null;
        foreach (var m in e.Miembros.ToList()) { db.EquiposMiembro.Remove(m); }
        e.Miembros.Clear();
        if (!liberaCupo) return;
        var siguiente = t.Equipos.Where(x => x.Estado == EstadosEquipo.Espera).OrderBy(x => x.CreadoEn).FirstOrDefault();
        if (siguiente is null) return;
        siguiente.Estado = EstadosEquipo.Inscrito;
        PedirPago(t, siguiente);
        Avisar(siguiente.CapitanId, "¡Entraron al torneo!", $"Se liberó un cupo y {siguiente.Nombre} ya está inscrito en \"{t.Nombre}\"" +
            (Cobra(t) ? ". Paga la inscripción en las próximas 24 h para no perderlo." : "."));
    }

    // =====================================================================
    // INICIAR: sorteo y fixture
    // =====================================================================

    public async Task<TorneoDetalleDto> IniciarAsync(long id, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        if (!await GestionaAsync(t, usuarioId, rol)) throw ErrorNegocio.Prohibido("No organizas este torneo.");
        if (t.Estado != EstadosTorneo.Inscripciones) throw ErrorNegocio.Conflicto("El torneo no está en inscripciones.");
        if (Cobra(t))
        {
            var revisar = t.Equipos.Count(e => e.Estado == EstadosEquipo.Inscrito && e.PagoEstado == EstadosPago.Revision);
            if (revisar > 0) throw ErrorNegocio.Conflicto($"Antes de iniciar, revisa {revisar} {(revisar == 1 ? "comprobante pendiente" : "comprobantes pendientes")}.");
        }
        // Si cobra, solo juegan los que pagaron
        var equipos = t.Equipos.Where(e => e.Estado == EstadosEquipo.Inscrito && (!Cobra(t) || e.PagoEstado == EstadosPago.Pagado)).ToList();
        if (equipos.Count < t.MinEquipos) throw ErrorNegocio.Invalido($"Se necesitan al menos {t.MinEquipos} equipos inscritos (hay {equipos.Count}).");
        if (t.Formato == FormatosTorneo.Grupos && equipos.Count < 6) throw ErrorNegocio.Invalido("Grupos y eliminación necesita al menos 6 equipos.");

        // Sorteo
        var sorteo = equipos.OrderBy(_ => RandomNumberGenerator.GetInt32(int.MaxValue)).ToList();
        switch (t.Formato)
        {
            case FormatosTorneo.Eliminacion:
                CrearLlave(t, Sembrar(sorteo.Cast<Equipo?>().ToList()));
                break;
            case FormatosTorneo.Liga:
                CrearTodosContraTodos(t, sorteo, FasesPartido.Liga, null);
                break;
            case FormatosTorneo.Grupos:
                var cantidad = sorteo.Count <= 8 ? 2 : sorteo.Count <= 16 ? 4 : 8;
                var grupos = Enumerable.Range(0, cantidad).Select(_ => new List<Equipo>()).ToList();
                // Reparto en "serpiente" para que los grupos queden parejos
                for (var i = 0; i < sorteo.Count; i++)
                {
                    var vuelta = i / cantidad;
                    var g = vuelta % 2 == 0 ? i % cantidad : cantidad - 1 - i % cantidad;
                    grupos[g].Add(sorteo[i]);
                }
                for (var g = 0; g < cantidad; g++)
                {
                    var letra = ((char)('A' + g)).ToString();
                    foreach (var e in grupos[g]) e.Grupo = letra;
                    CrearTodosContraTodos(t, grupos[g], FasesPartido.Grupo, letra);
                }
                break;
        }
        // Los equipos en espera (y los que no pagaron) quedan fuera
        foreach (var e in t.Equipos.Where(e => e.Estado == EstadosEquipo.Espera || e.Estado == EstadosEquipo.Inscrito && !equipos.Contains(e)))
        {
            if (e.Estado == EstadosEquipo.Inscrito) Avisar(e.CapitanId, "Quedaron fuera del torneo", $"{e.Nombre} no pagó la inscripción de \"{t.Nombre}\" a tiempo.");
            e.Estado = EstadosEquipo.Retirado;
            e.PagoEstado = null;
        }
        t.Estado = EstadosTorneo.EnCurso;
        foreach (var u in Jugadores(t)) Avisar(u, "¡Arrancó el torneo!", $"\"{t.Nombre}\" ya tiene fixture. Mira contra quién juegas.");
        await db.SaveChangesAsync();
        // Los partidos con "bye" pasan solos a la siguiente ronda
        AvanzarByes(t);
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Ubica los equipos en la llave con el orden clásico de cabezas de serie, para que los "byes" queden repartidos.</summary>
    private static List<(Equipo? local, Equipo? visita)> Sembrar(List<Equipo?> equipos)
    {
        var tam = 2;
        while (tam < equipos.Count) tam *= 2;
        var orden = new List<int> { 1, 2 };
        while (orden.Count < tam)
            orden = orden.SelectMany(s => new[] { s, orden.Count * 2 + 1 - s }).ToList();
        Equipo? En(int semilla) => semilla <= equipos.Count ? equipos[semilla - 1] : null;
        var cruces = new List<(Equipo?, Equipo?)>();
        for (var i = 0; i < orden.Count; i += 2) cruces.Add((En(orden[i]), En(orden[i + 1])));
        return cruces;
    }

    /// <summary>Crea la llave completa (todas las rondas) y enlaza cada partido con el siguiente.</summary>
    private void CrearLlave(Torneo t, List<(Equipo? local, Equipo? visita)> primera)
    {
        var ronda = primera.Select((c, i) => new Partido
        {
            Torneo = t, Fase = FasesPartido.Eliminatoria, Ronda = 1, Orden = i + 1, Local = c.local, Visita = c.visita,
        }).ToList();
        t.Partidos.AddRange(ronda);
        var numero = 1;
        while (ronda.Count > 1)
        {
            numero++;
            var siguiente = new List<Partido>();
            for (var i = 0; i < ronda.Count; i += 2)
            {
                var p = new Partido { Torneo = t, Fase = FasesPartido.Eliminatoria, Ronda = numero, Orden = i / 2 + 1 };
                ronda[i].Siguiente = p; ronda[i].SiguienteLado = "local";
                ronda[i + 1].Siguiente = p; ronda[i + 1].SiguienteLado = "visita";
                siguiente.Add(p);
            }
            t.Partidos.AddRange(siguiente);
            ronda = siguiente;
        }
    }

    /// <summary>Round robin por el método del círculo: n-1 fechas, nadie juega dos veces el mismo día.</summary>
    private static void CrearTodosContraTodos(Torneo t, List<Equipo> equipos, string fase, string? grupo)
    {
        var lista = equipos.Cast<Equipo?>().ToList();
        if (lista.Count % 2 == 1) lista.Add(null);      // descansa
        var n = lista.Count;
        for (var r = 0; r < n - 1; r++)
        {
            var orden = 0;
            for (var i = 0; i < n / 2; i++)
            {
                var a = lista[i]; var b = lista[n - 1 - i];
                if (a is null || b is null) continue;
                // Se alterna quién es local
                var (local, visita) = r % 2 == 0 ? (a, b) : (b, a);
                t.Partidos.Add(new Partido { Torneo = t, Fase = fase, Grupo = grupo, Ronda = r + 1, Orden = ++orden, Local = local, Visita = visita });
            }
            // Rotación: el primero queda fijo
            var ultimo = lista[n - 1];
            lista.RemoveAt(n - 1);
            lista.Insert(1, ultimo);
        }
    }

    /// <summary>En la primera ronda, quien no tiene rival pasa directo.</summary>
    private static void AvanzarByes(Torneo t)
    {
        foreach (var p in t.Partidos.Where(p => p.Fase == FasesPartido.Eliminatoria && p.Ronda == 1 && p.Estado == "pendiente"))
        {
            var solo = p.Local is null ? p.Visita : p.Visita is null ? p.Local : null;
            if (solo is null) continue;
            p.Estado = "walkover";
            p.Ganador = solo;
            Pasar(p, solo);
        }
    }

    private static void Pasar(Partido p, Equipo ganador)
    {
        if (p.Siguiente is null) return;
        if (p.SiguienteLado == "local") p.Siguiente.Local = ganador; else p.Siguiente.Visita = ganador;
    }

    // =====================================================================
    // PROGRAMAR Y RESULTADOS
    // =====================================================================

    /// <summary>El complejo asigna cancha y hora; la cancha queda apartada para el partido.</summary>
    public async Task<TorneoDetalleDto> ProgramarAsync(long id, long partidoId, long usuarioId, string rol, ProgramarPartidoRequest req)
    {
        var t = await CargarAsync(id);
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo)) throw ErrorNegocio.Prohibido("Solo el complejo asigna canchas.");
        if (t.Estado != EstadosTorneo.EnCurso) throw ErrorNegocio.Conflicto("El torneo no está en juego.");
        var p = t.Partidos.FirstOrDefault(x => x.Id == partidoId) ?? throw ErrorNegocio.NoEncontrado("Partido no encontrado.");
        if (p.Estado != "pendiente") throw ErrorNegocio.Conflicto("Ese partido ya se jugó.");
        var cancha = await db.Canchas.FirstOrDefaultAsync(c => c.Id == req.CanchaId && c.ComplejoId == t.ComplejoId)
                     ?? throw ErrorNegocio.NoEncontrado("Esa cancha no es de este complejo.");
        var inicio = req.Inicio.UtcDateTime;
        if (inicio < DateTime.UtcNow) throw ErrorNegocio.Invalido("Elige una hora que no haya pasado.");
        var fin = inicio.AddMinutes(req.Minutos);

        // Otro partido del torneo en la misma cancha a esa hora
        if (t.Partidos.FirstOrDefault(x => x.Id != p.Id && x.Estado == "pendiente" && x.CanchaId == cancha.Id && x.Inicio < fin && x.Fin > inicio) is { } otro)
            throw ErrorNegocio.Conflicto($"A esa hora en {cancha.Nombre} ya está {otro.Local?.Nombre} vs {otro.Visita?.Nombre}.");
        if (p.BloqueoId is long anterior) { await reservas.LiberarApartadoAsync(anterior); p.BloqueoId = null; }
        // Dentro del horario que el torneo ya tiene apartado no hace falta apartar nada más
        if (!await reservas.DentroDelTorneoAsync(t.Id, cancha.Id, inicio, fin))
        {
            var titulo = $"Torneo {t.Nombre}: {p.Local?.Nombre ?? "por definir"} vs {p.Visita?.Nombre ?? "por definir"}";
            p.BloqueoId = await reservas.ApartarParaTorneoAsync(cancha.Id, inicio, fin, titulo, usuarioId, t.Id);
        }
        p.CanchaId = cancha.Id; p.Inicio = inicio; p.Fin = fin;
        foreach (var u in MiembrosDe(p.Local).Concat(MiembrosDe(p.Visita)).Distinct())
            Avisar(u, "Partido programado", $"{p.Local?.Nombre} vs {p.Visita?.Nombre}: {HoraBolivia.ALocal(inicio):dd/MM HH:mm} en {cancha.Nombre}.");
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    public async Task<TorneoDetalleDto> ResultadoAsync(long id, long partidoId, long usuarioId, string rol, ResultadoRequest req)
    {
        var t = await CargarAsync(id);
        if (!await GestionaAsync(t, usuarioId, rol)) throw ErrorNegocio.Prohibido("Solo el organizador carga resultados.");
        if (t.Estado != EstadosTorneo.EnCurso) throw ErrorNegocio.Conflicto("El torneo no está en juego.");
        var p = t.Partidos.FirstOrDefault(x => x.Id == partidoId) ?? throw ErrorNegocio.NoEncontrado("Partido no encontrado.");
        if (p.Local is null || p.Visita is null) throw ErrorNegocio.Invalido("Todavía no se sabe quiénes juegan este partido.");
        // No se puede cambiar un resultado si el ganador ya jugó el siguiente partido
        if (p.Siguiente is { Estado: not "pendiente" }) throw ErrorNegocio.Conflicto("El siguiente partido de la llave ya se jugó; no se puede cambiar este resultado.");

        var eliminatoria = p.Fase == FasesPartido.Eliminatoria;
        Equipo? ganador;
        if (req.Walkover is "local" or "visita")
        {
            ganador = req.Walkover == "local" ? p.Local : p.Visita;
            p.Estado = "walkover";
            p.GolesLocal = req.Walkover == "local" ? 3 : 0;
            p.GolesVisita = req.Walkover == "visita" ? 3 : 0;
            p.PenalesLocal = p.PenalesVisita = null;
        }
        else
        {
            p.GolesLocal = req.GolesLocal; p.GolesVisita = req.GolesVisita; p.Estado = "jugado";
            if (req.GolesLocal != req.GolesVisita)
            {
                ganador = req.GolesLocal > req.GolesVisita ? p.Local : p.Visita;
                p.PenalesLocal = p.PenalesVisita = null;
            }
            else if (eliminatoria)
            {
                if (req.PenalesLocal is not int pl || req.PenalesVisita is not int pv || pl == pv)
                    throw ErrorNegocio.Invalido("En la llave no hay empate: carga los penales.");
                p.PenalesLocal = pl; p.PenalesVisita = pv;
                ganador = pl > pv ? p.Local : p.Visita;
            }
            else ganador = null;   // empate en liga o grupos
        }
        p.Ganador = ganador;
        p.GanadorId = ganador?.Id;
        if (eliminatoria && ganador is not null) Pasar(p, ganador);

        await db.SaveChangesAsync();
        await CerrarFaseAsync(t);
        await db.SaveChangesAsync();
        // Ya hay campeón: lo que quedaba apartado para más adelante vuelve a estar libre para reservas
        if (t.Estado == EstadosTorneo.Finalizado) await reservas.LiberarTorneoAsync(t.Id, desde: DateTime.UtcNow);
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Cuando termina una fase: de grupos se arma la llave; si terminó la final o la liga, hay campeón.</summary>
    private Task CerrarFaseAsync(Torneo t)
    {
        bool Hecho(Partido p) => p.Estado != "pendiente";
        if (t.Formato == FormatosTorneo.Liga && t.Partidos.All(Hecho))
            Coronar(t, Tabla(t).First().EquipoId);
        else if (t.Formato == FormatosTorneo.Grupos)
        {
            var deGrupo = t.Partidos.Where(p => p.Fase == FasesPartido.Grupo).ToList();
            var llave = t.Partidos.Where(p => p.Fase == FasesPartido.Eliminatoria).ToList();
            if (llave.Count == 0 && deGrupo.Count > 0 && deGrupo.All(Hecho))
            {
                // Pasan los 2 primeros de cada grupo, cruzados: 1°A vs 2°B, 1°B vs 2°A, ...
                var tabla = Tabla(t);
                Equipo E(string g, int pos) => t.Equipos.First(e => e.Id == tabla.First(f => f.Grupo == g && f.Posicion == pos).EquipoId);
                var letras = tabla.Select(f => f.Grupo!).Distinct().OrderBy(x => x).ToList();
                var cruces = new List<(Equipo?, Equipo?)>();
                for (var i = 0; i + 1 < letras.Count; i += 2)
                {
                    cruces.Add((E(letras[i], 1), E(letras[i + 1], 2)));
                    cruces.Add((E(letras[i + 1], 1), E(letras[i], 2)));
                }
                CrearLlave(t, cruces);
                foreach (var u in Jugadores(t)) Avisar(u, "Terminó la fase de grupos", $"Ya está la llave final de \"{t.Nombre}\".");
            }
            else if (llave.Count > 0)
            {
                var final = llave.OrderByDescending(p => p.Ronda).First();
                if (Hecho(final) && final.GanadorId is long g) Coronar(t, g);
            }
        }
        else if (t.Formato == FormatosTorneo.Eliminacion)
        {
            var final = t.Partidos.Where(p => p.Fase == FasesPartido.Eliminatoria).OrderByDescending(p => p.Ronda).First();
            if (Hecho(final) && final.GanadorId is long g) Coronar(t, g);
        }
        return Task.CompletedTask;
    }

    private void Coronar(Torneo t, long equipoId)
    {
        t.CampeonId = equipoId;
        t.Estado = EstadosTorneo.Finalizado;
        var campeon = t.Equipos.First(e => e.Id == equipoId);
        foreach (var u in Jugadores(t))
            Avisar(u, campeon.Miembros.Any(m => m.UsuarioId == u) ? "🏆 ¡Son campeones!" : "Terminó el torneo",
                $"{campeon.Nombre} ganó \"{t.Nombre}\".");
    }

    // =====================================================================
    // TABLA DE POSICIONES
    // =====================================================================

    /// <summary>Tabla de liga o de cada grupo: 3 puntos por victoria, 1 por empate. Desempate: diferencia, goles a favor, nombre.</summary>
    private static List<FilaTablaDto> Tabla(Torneo t)
    {
        if (t.Formato == FormatosTorneo.Eliminacion) return [];
        var fase = t.Formato == FormatosTorneo.Liga ? FasesPartido.Liga : FasesPartido.Grupo;
        var equipos = t.Equipos.Where(e => e.Estado == EstadosEquipo.Inscrito && (fase == FasesPartido.Liga || e.Grupo != null)).ToList();
        if (t.Estado == EstadosTorneo.Inscripciones) return [];
        var filas = new List<FilaTablaDto>();
        foreach (var grupo in equipos.GroupBy(e => fase == FasesPartido.Liga ? null : e.Grupo).OrderBy(g => g.Key))
        {
            var stats = grupo.Select(e =>
            {
                var jugados = t.Partidos.Where(p => p.Fase == fase && p.Estado != "pendiente" && (p.LocalId == e.Id || p.VisitaId == e.Id)).ToList();
                int gf = 0, gc = 0, pg = 0, pe = 0, pp = 0;
                foreach (var p in jugados)
                {
                    var local = p.LocalId == e.Id;
                    var a = (local ? p.GolesLocal : p.GolesVisita) ?? 0;
                    var b = (local ? p.GolesVisita : p.GolesLocal) ?? 0;
                    gf += a; gc += b;
                    if (a > b) pg++; else if (a == b) pe++; else pp++;
                }
                return (e, pj: jugados.Count, pg, pe, pp, gf, gc, pts: pg * 3 + pe);
            })
            .OrderByDescending(x => x.pts).ThenByDescending(x => x.gf - x.gc).ThenByDescending(x => x.gf).ThenBy(x => x.e.Nombre)
            .ToList();
            filas.AddRange(stats.Select((x, i) => new FilaTablaDto(grupo.Key, i + 1, x.e.Id, x.e.Nombre, x.e.Color,
                x.pj, x.pg, x.pe, x.pp, x.gf, x.gc, x.gf - x.gc, x.pts)));
        }
        return filas;
    }

    // =====================================================================
    // TAREA AUTOMÁTICA: cierre de inscripciones
    // =====================================================================

    /// <summary>Si cerraron las inscripciones sin el mínimo de equipos, el torneo se cancela y se avisa a todos.</summary>
    public static async Task CancelarSinCupoAsync(CanchaYaDbContext db, CancellationToken ct)
    {
        var vencidos = await db.Torneos.Include(t => t.Equipos).ThenInclude(e => e.Miembros)
            .Where(t => t.Estado == EstadosTorneo.Inscripciones && t.CierreInscripciones < DateTime.UtcNow)
            .ToListAsync(ct);
        foreach (var t in vencidos.Where(t => t.Equipos.Count(e => e.Estado == EstadosEquipo.Inscrito && (t.PrecioInscripcion == 0 || e.PagoEstado == EstadosPago.Pagado)) < t.MinEquipos))
        {
            t.Estado = EstadosTorneo.Cancelado;
            await db.Bloqueos.Where(b => b.TorneoId == t.Id).ExecuteDeleteAsync(ct);
            foreach (var e in t.Equipos)
                e.PagoEstado = e.PagoEstado == EstadosPago.Pagado ? EstadosPago.Reembolso : e.PagoEstado is EstadosPago.Pendiente or EstadosPago.Revision ? null : e.PagoEstado;
            foreach (var u in t.Equipos.SelectMany(e => e.Miembros).Select(m => m.UsuarioId).Append(t.OrganizadorId).Distinct())
                db.Notificaciones.Add(new Notificacion { UsuarioId = u, Titulo = "Torneo cancelado", Mensaje = $"\"{t.Nombre}\" no llegó al mínimo de {t.MinEquipos} equipos." });
        }
        if (db.ChangeTracker.HasChanges()) await db.SaveChangesAsync(ct);
    }

    /// <summary>Los equipos que no pagaron a tiempo pierden el cupo (y entra el siguiente de la espera).</summary>
    public static async Task VencerPagosAsync(CanchaYaDbContext db, CancellationToken ct)
    {
        var ahora = DateTime.UtcNow;
        var torneos = await db.Torneos.Include(t => t.Complejo).Include(t => t.Equipos).ThenInclude(e => e.Miembros)
            .Where(t => t.Estado == EstadosTorneo.Inscripciones && t.Equipos.Any(e => e.Estado == EstadosEquipo.Inscrito && e.PagoEstado == EstadosPago.Pendiente && e.PagoVence < ahora))
            .ToListAsync(ct);
        foreach (var t in torneos)
        {
            var srv = new TorneoService(db, null!);
            foreach (var e in t.Equipos.Where(e => e.Estado == EstadosEquipo.Inscrito && e.PagoEstado == EstadosPago.Pendiente && e.PagoVence < ahora).ToList())
            {
                db.Notificaciones.Add(new Notificacion { UsuarioId = e.CapitanId, Titulo = "Perdieron el cupo", Mensaje = $"{e.Nombre} no pagó la inscripción de \"{t.Nombre}\" a tiempo. Puedes volver a inscribirte si hay lugar." });
                srv.Retirar(t, e);
            }
        }
        if (db.ChangeTracker.HasChanges()) await db.SaveChangesAsync(ct);
    }

    // =====================================================================
    // PAGOS DE INSCRIPCIÓN
    // =====================================================================

    /// <summary>Alguien del equipo sube la foto del pago al QR del complejo.</summary>
    public async Task<TorneoDetalleDto> ComprobanteAsync(long id, long equipoId, long usuarioId, string rol, ComprobanteInscripcionRequest req)
    {
        var t = await CargarAsync(id);
        var e = t.Equipos.FirstOrDefault(x => x.Id == equipoId && x.Estado == EstadosEquipo.Inscrito) ?? throw ErrorNegocio.NoEncontrado("Equipo no encontrado.");
        if (!e.Miembros.Any(m => m.UsuarioId == usuarioId)) throw ErrorNegocio.Prohibido("No eres de este equipo.");
        if (e.PagoEstado != EstadosPago.Pendiente) throw ErrorNegocio.Conflicto(e.PagoEstado == EstadosPago.Revision ? "El complejo ya está revisando tu comprobante." : "Este equipo no tiene un pago pendiente.");
        e.PagoEstado = EstadosPago.Revision;
        e.ComprobanteUrl = req.ComprobanteUrl;
        e.MotivoPago = null;
        Avisar(t.Complejo.PropietarioId, "Comprobante de inscripción", $"{e.Nombre} pagó Bs {t.PrecioInscripcion:0.##} de \"{t.Nombre}\". Revísalo en Torneos.");
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>El complejo confirma (o rechaza) el comprobante. Solo el complejo: es quien recibe la plata.</summary>
    public async Task<TorneoDetalleDto> RevisarPagoAsync(long id, long equipoId, long usuarioId, string rol, RevisarPagoRequest req)
    {
        var t = await CargarAsync(id);
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo)) throw ErrorNegocio.Prohibido("Solo el complejo confirma los pagos.");
        var e = t.Equipos.FirstOrDefault(x => x.Id == equipoId) ?? throw ErrorNegocio.NoEncontrado("Equipo no encontrado.");
        if (e.PagoEstado != EstadosPago.Revision) throw ErrorNegocio.Conflicto("Ese pago no está en revisión.");
        if (req.Aprobar)
        {
            e.PagoEstado = EstadosPago.Pagado;
            e.PagadoEn = DateTime.UtcNow;
            e.PagoVence = null;
            foreach (var m in e.Miembros) Avisar(m.UsuarioId, "¡Inscripción confirmada!", $"{t.Complejo.Nombre} confirmó el pago de {e.Nombre}. Ya están dentro de \"{t.Nombre}\".");
        }
        else
        {
            e.PagoEstado = EstadosPago.Pendiente;
            e.MotivoPago = string.IsNullOrWhiteSpace(req.Motivo) ? "El comprobante no coincide con el pago." : req.Motivo.Trim();
            var limite = DateTime.UtcNow.AddHours(24);
            e.PagoVence = limite < t.CierreInscripciones ? limite : t.CierreInscripciones;
            Avisar(e.CapitanId, "Revisa tu pago", $"{t.Complejo.Nombre} no pudo confirmar el pago de {e.Nombre}: {e.MotivoPago}");
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    public async Task<TorneoDetalleDto> ReembolsadoAsync(long id, long equipoId, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo)) throw ErrorNegocio.Prohibido("Solo el complejo devuelve los pagos.");
        var e = t.Equipos.FirstOrDefault(x => x.Id == equipoId && x.PagoEstado == EstadosPago.Reembolso) ?? throw ErrorNegocio.NoEncontrado("No hay devolución pendiente para ese equipo.");
        e.PagoEstado = EstadosPago.Reembolsado;
        Avisar(e.CapitanId, "Te devolvieron la inscripción", $"{t.Complejo.Nombre} marcó como devueltos los Bs {t.PrecioInscripcion:0.##} de {e.Nombre}.");
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    /// <summary>Al terminar el torneo, el complejo le paga al organizador su parte.</summary>
    public async Task<TorneoDetalleDto> PagarOrganizadorAsync(long id, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        if (!await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo)) throw ErrorNegocio.Prohibido("Solo el complejo paga al organizador.");
        if (t.Estado != EstadosTorneo.Finalizado) throw ErrorNegocio.Conflicto("Al organizador se le paga cuando termina el torneo.");
        if (t.GananciaOrganizador <= 0) throw ErrorNegocio.Conflicto("Este torneo no tiene ganancia para el organizador.");
        if (t.OrganizadorPagadoEn is not null) throw ErrorNegocio.Conflicto("Ya lo marcaste como pagado.");
        t.OrganizadorPagadoEn = DateTime.UtcNow;
        Avisar(t.OrganizadorId, "Te pagaron por organizar", $"{t.Complejo.Nombre} marcó como pagados Bs {Caja(t).ParaOrganizador:0.##} de \"{t.Nombre}\". Confírmalo en el torneo cuando lo recibas.");
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    public async Task<TorneoDetalleDto> RecibiOrganizadorAsync(long id, long usuarioId, string rol)
    {
        var t = await CargarAsync(id);
        if (t.OrganizadorId != usuarioId) throw ErrorNegocio.Prohibido("Solo el organizador confirma lo que recibió.");
        if (t.OrganizadorPagadoEn is null) throw ErrorNegocio.Conflicto("El complejo todavía no marcó el pago.");
        t.OrganizadorRecibidoEn ??= DateTime.UtcNow;
        await db.SaveChangesAsync();
        return await DetalleAsync(id, usuarioId, rol);
    }

    // =====================================================================
    // AUXILIARES
    // =====================================================================

    private static readonly string[] Colores = ["#EA580C", "#2563EB", "#DC2626", "#7C3AED", "#0891B2", "#CA8A04", "#0F766E", "#BE185D", "#4F46E5", "#15803D"];

    private IQueryable<Torneo> Consulta() =>
        db.Torneos.AsNoTracking()
            .Include(t => t.Complejo).Include(t => t.Deporte).Include(t => t.Organizador).Include(t => t.Campeon)
            .Include(t => t.Equipos).ThenInclude(e => e.Miembros);

    private async Task<Torneo> CargarAsync(long id, bool seguimiento = true)
    {
        IQueryable<Torneo> q = db.Torneos
            .Include(t => t.Complejo).Include(t => t.Deporte).Include(t => t.Organizador).Include(t => t.Campeon)
            .Include(t => t.Equipos).ThenInclude(e => e.Miembros).ThenInclude(m => m.Usuario)
            .Include(t => t.Equipos).ThenInclude(e => e.Capitan)
            .Include(t => t.Partidos).ThenInclude(p => p.Cancha)
            .AsSplitQuery();
        if (!seguimiento) q = q.AsNoTracking();
        var t = await q.FirstOrDefaultAsync(x => x.Id == id) ?? throw ErrorNegocio.NoEncontrado("Torneo no encontrado.");
        // Enlaces de la llave en memoria (Local/Visita/Ganador/Siguiente) sin más consultas
        var porEquipo = t.Equipos.ToDictionary(e => e.Id);
        var porPartido = t.Partidos.ToDictionary(p => p.Id);
        foreach (var p in t.Partidos)
        {
            if (p.LocalId is long l && porEquipo.TryGetValue(l, out var el)) p.Local = el;
            if (p.VisitaId is long v && porEquipo.TryGetValue(v, out var ev)) p.Visita = ev;
            if (p.GanadorId is long g && porEquipo.TryGetValue(g, out var eg)) p.Ganador = eg;
            if (p.SiguienteId is long s && porPartido.TryGetValue(s, out var ps)) p.Siguiente = ps;
        }
        return t;
    }

    private async Task<bool> GestionaAsync(Torneo t, long usuarioId, string rol) =>
        t.OrganizadorId == usuarioId || await reservas.TrabajaEnAsync(usuarioId, rol, t.Complejo);

    private static void ExigirInscripciones(Torneo t)
    {
        if (t.Estado != EstadosTorneo.Inscripciones) throw ErrorNegocio.Conflicto("Las inscripciones de este torneo no están abiertas.");
        if (t.CierreInscripciones < DateTime.UtcNow) throw ErrorNegocio.Conflicto("Ya cerraron las inscripciones.");
    }

    private static Equipo? EnEquipo(Torneo t, long usuarioId) =>
        t.Equipos.FirstOrDefault(e => e.Estado != EstadosEquipo.Retirado && e.Miembros.Any(m => m.UsuarioId == usuarioId));

    private static IEnumerable<long> MiembrosDe(Equipo? e) => e?.Miembros.Select(m => m.UsuarioId) ?? [];

    private static IEnumerable<long> Jugadores(Torneo t) =>
        t.Equipos.Where(e => e.Estado != EstadosEquipo.Retirado).SelectMany(e => e.Miembros).Select(m => m.UsuarioId).Distinct();

    private void Avisar(long usuarioId, string titulo, string mensaje) =>
        db.Notificaciones.Add(new Notificacion { UsuarioId = usuarioId, Titulo = titulo, Mensaje = mensaje });

    private async Task<string> CodigoNuevoAsync()
    {
        const string letras = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";   // sin 0/O ni 1/I para que no se confundan
        while (true)
        {
            var c = new string(Enumerable.Range(0, 6).Select(_ => letras[RandomNumberGenerator.GetInt32(letras.Length)]).ToArray());
            if (!await db.Equipos.AnyAsync(e => e.Codigo == c)) return c;
        }
    }

    private static TorneoResumenDto AResumen(Torneo t, long? usuarioId) => new(
        t.Id, t.Nombre, t.DeporteId, t.Deporte.Nombre, t.Formato, t.Estado, t.Publico,
        t.ComplejoId, t.Complejo.Nombre, t.Complejo.FotoUrl, t.Organizador.Nombre,
        t.FechaInicio, t.FechaFin, HoraBolivia.AOffset(t.CierreInscripciones),
        t.CupoEquipos, t.Equipos.Count(e => e.Estado == EstadosEquipo.Inscrito), t.Equipos.Count(e => e.Estado == EstadosEquipo.Espera),
        t.PrecioInscripcion, t.Premio, t.Campeon?.Nombre,
        usuarioId is null ? null : t.Equipos.FirstOrDefault(e => e.Estado != EstadosEquipo.Retirado && e.Miembros.Any(m => m.UsuarioId == usuarioId))?.Id,
        usuarioId == t.OrganizadorId);

    private static PartidoDto APartido(Partido p) => new(
        p.Id, p.Fase, p.Grupo?.Trim(), p.Ronda, p.Orden,
        p.LocalId, p.Local?.Nombre, p.Local?.Color, p.VisitaId, p.Visita?.Nombre, p.Visita?.Color,
        p.GolesLocal, p.GolesVisita, p.PenalesLocal, p.PenalesVisita, p.GanadorId, p.Estado,
        p.CanchaId, p.Cancha?.Nombre, p.Inicio is null ? null : HoraBolivia.AOffset(p.Inicio.Value), p.Fin is null ? null : HoraBolivia.AOffset(p.Fin.Value),
        p.SiguienteId);
}
