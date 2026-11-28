using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace CanchaYa.Api.Services;

/// <summary>Números del negocio para el dueño: ingresos, ocupación por cancha, horas pico y muertas, clientes frecuentes.</summary>
public class ReporteService(CanchaYaDbContext db)
{
    private static readonly string[] Jugadas = [EstadosReserva.Confirmada, EstadosReserva.Completada, EstadosReserva.NoAsistio];

    public async Task<ReporteDto> GenerarAsync(long complejoId, long usuarioId, string rol, DateOnly desde, DateOnly hasta)
    {
        if (hasta < desde) (desde, hasta) = (hasta, desde);
        if (hasta.DayNumber - desde.DayNumber > 366) throw ErrorNegocio.Invalido("El rango máximo es de un año.");
        var c = await db.Complejos.AsNoTracking().FirstOrDefaultAsync(x => x.Id == complejoId)
                ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        if (c.PropietarioId != usuarioId && rol != Roles.SuperAdmin)
            throw ErrorNegocio.Prohibido("Solo el dueño puede ver los reportes del complejo.");

        var ini = HoraBolivia.AUtc(desde, TimeOnly.MinValue);
        var fin = HoraBolivia.AUtc(hasta.AddDays(1), TimeOnly.MinValue);
        var reservas = await db.Reservas.AsNoTracking()
            .Where(r => r.Cancha.ComplejoId == complejoId && r.Inicio >= ini && r.Inicio < fin)
            .Select(r => new
            {
                r.CanchaId, Cancha = r.Cancha.Nombre, Deporte = r.Deporte.Nombre, r.Estado, r.Origen, r.Inicio, r.Fin, r.Total, r.Adelanto,
                r.UsuarioId, Cliente = r.NombreCliente ?? r.Usuario.Nombre,
            }).ToListAsync();
        var canchas = await db.Canchas.AsNoTracking().Include(x => x.Horarios)
            .Where(x => x.ComplejoId == complejoId && x.Activa).OrderBy(x => x.Nombre).ToListAsync();

        // Lo que entró: total de las reservas jugadas; de una inasistencia solo queda el adelanto
        decimal Ingreso(string estado, decimal total, decimal adelanto) => estado == EstadosReserva.NoAsistio ? adelanto : total;
        var jugadas = reservas.Where(r => Jugadas.Contains(r.Estado)).ToList();

        var dias = Enumerable.Range(0, hasta.DayNumber - desde.DayNumber + 1).Select(desde.AddDays).ToList();
        var porDia = dias.Select(d =>
        {
            var del = jugadas.Where(r => DateOnly.FromDateTime(HoraBolivia.ALocal(r.Inicio)) == d).ToList();
            return new SerieDiaDto(d, del.Count, del.Sum(r => Ingreso(r.Estado, r.Total, r.Adelanto)));
        }).ToList();

        var porCancha = canchas.Select(k =>
        {
            var abiertas = dias.Sum(d => k.Horarios.Where(h => h.DiaSemana == (short)d.DayOfWeek).Sum(h => (h.HoraCierre - h.HoraApertura).TotalHours));
            var propias = jugadas.Where(r => r.CanchaId == k.Id).ToList();
            var horas = propias.Sum(r => (r.Fin - r.Inicio).TotalHours);
            return new OcupacionCanchaDto(k.Id, k.Nombre, Math.Round(horas, 1), Math.Round(abiertas, 1),
                abiertas > 0 ? (int)Math.Round(horas / abiertas * 100) : 0, propias.Sum(r => Ingreso(r.Estado, r.Total, r.Adelanto)));
        }).OrderByDescending(x => x.Ocupacion).ToList();

        // Reservas que empiezan en cada hora (0 a 23) para encontrar horas pico y muertas
        var porHora = Enumerable.Range(0, 24).Select(h => new SerieHoraDto(h, jugadas.Count(r => HoraBolivia.ALocal(r.Inicio).Hour == h))).ToList();
        var apertura = canchas.SelectMany(k => k.Horarios).Select(h => h.HoraApertura.Hour).DefaultIfEmpty(8).Min();
        var cierre = canchas.SelectMany(k => k.Horarios).Select(h => h.HoraCierre.Hour).DefaultIfEmpty(23).Max();
        var enHorario = porHora.Where(h => h.Hora >= apertura && h.Hora < cierre).ToList();
        var pico = enHorario.OrderByDescending(h => h.Reservas).Take(3).Where(h => h.Reservas > 0).Select(h => h.Hora).ToList();
        var muertas = enHorario.OrderBy(h => h.Reservas).ThenBy(h => h.Hora).Take(3).Select(h => h.Hora).ToList();

        var porDeporte = jugadas.GroupBy(r => r.Deporte)
            .Select(g => new SerieNombreDto(g.Key, g.Count(), g.Sum(r => Ingreso(r.Estado, r.Total, r.Adelanto))))
            .OrderByDescending(x => x.Reservas).ToList();

        var clientes = reservas.Where(r => r.Origen == "app" || r.Cliente != null)
            .GroupBy(r => r.Cliente)
            .Select(g => new ClienteFrecuenteDto(g.Key, g.Count(r => Jugadas.Contains(r.Estado)),
                g.Where(r => Jugadas.Contains(r.Estado)).Sum(r => Ingreso(r.Estado, r.Total, r.Adelanto)),
                g.Count(r => r.Estado == EstadosReserva.NoAsistio), g.Count(r => r.Estado == EstadosReserva.Cancelada)))
            .Where(x => x.Reservas > 0).OrderByDescending(x => x.Reservas).ThenByDescending(x => x.Gastado).Take(8).ToList();

        var ingresos = jugadas.Sum(r => Ingreso(r.Estado, r.Total, r.Adelanto));
        var horasAbiertas = porCancha.Sum(x => x.HorasAbiertas);
        return new ReporteDto(desde, hasta,
            new ResumenReporteDto(
                jugadas.Count, ingresos, jugadas.Count == 0 ? 0 : Math.Round(ingresos / jugadas.Count, 2),
                horasAbiertas > 0 ? (int)Math.Round(porCancha.Sum(x => x.HorasReservadas) / horasAbiertas * 100) : 0,
                reservas.Count(r => r.Estado == EstadosReserva.Cancelada),
                reservas.Count(r => r.Estado == EstadosReserva.NoAsistio),
                jugadas.Count == 0 ? 0 : (int)Math.Round(jugadas.Count(r => r.Origen == "app") * 100.0 / jugadas.Count)),
            porDia, porCancha, porHora, pico, muertas, porDeporte, clientes);
    }
}
