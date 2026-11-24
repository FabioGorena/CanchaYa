using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.DTOs;
using CanchaYa.Api.Models;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using NpgsqlTypes;

namespace CanchaYa.Api.Services;

/// <summary>
/// Motor de reservas: disponibilidad, precios, choques entre canchas divisibles,
/// retención de 10 minutos, pagos, check-in, cancelaciones y bloqueos.
/// </summary>
public class ReservaService(CanchaYaDbContext db, ILogger<ReservaService> logger)
{
    public static readonly TimeSpan Retencion = TimeSpan.FromMinutes(10);
    public static readonly TimeSpan TiempoValidacion = TimeSpan.FromMinutes(30);
    public const int InasistenciasParaAdelantoTotal = 3;
    private static readonly string[] EstadosActivos = [EstadosReserva.Pendiente, EstadosReserva.Confirmada];

    // =====================================================================
    // DISPONIBILIDAD
    // =====================================================================

    /// <summary>Bloques de una hora de una cancha en un día, con estado y precio.</summary>
    public async Task<DisponibilidadDto> DisponibilidadAsync(long canchaId, DateOnly fecha, long? deporteId)
    {
        var cancha = await CanchaPublicaAsync(canchaId);
        var cd = ElegirDeporte(cancha, deporteId);

        var horario = cancha.Horarios.FirstOrDefault(h => h.DiaSemana == (short)fecha.DayOfWeek);
        if (horario is null)
            return new DisponibilidadDto(cancha.Id, cancha.Nombre, cd.DeporteId, cd.Deporte.Nombre, fecha, false, null, null, []);

        var (abre, cierra) = RangoDelDia(fecha, horario);
        // La cancha está ocupada si lo está ella o cualquiera de sus partes (la F11 no se puede usar si una mitad está reservada)
        var familia = await DescendientesAsync(cancha);
        var ocupados = await RangosOcupadosAsync(familia, abre, cierra);
        var precios = await PreciosAsync(cancha.Id, cd, fecha);
        var ahora = DateTime.UtcNow;

        var bloques = new List<BloqueDto>();
        for (var ini = abre; ini < cierra; ini = ini.AddHours(1))
        {
            var fin = ini.AddHours(1);
            // Una hora que ya empezó no se puede reservar (la API rechaza inicios en el pasado): se muestra como pasada
            var estado = ini <= ahora ? "pasado"
                : ocupados.Any(o => o.Inicio < fin && o.Fin > ini) ? "ocupado"
                : "libre";
            var local = HoraBolivia.ALocal(ini);
            bloques.Add(new BloqueDto(local.ToString("HH:mm"), HoraBolivia.AOffset(ini), HoraBolivia.AOffset(fin),
                estado, precios(local.Hour)));
        }
        return new DisponibilidadDto(cancha.Id, cancha.Nombre, cd.DeporteId, cd.Deporte.Nombre, fecha, true,
            horario.HoraApertura.ToString("HH:mm"), horario.HoraCierre.ToString("HH:mm"), bloques);
    }

    /// <summary>Estado de todas las canchas del complejo en una hora, para pintar el plano.</summary>
    public async Task<EstadoPlanoDto> EstadoPlanoAsync(long complejoId, DateOnly fecha, TimeOnly hora)
    {
        var complejo = await db.Complejos.AsNoTracking()
            .Include(c => c.Canchas.Where(ca => ca.Activa))
            .FirstOrDefaultAsync(c => c.Id == complejoId && c.Estado == EstadosComplejo.Aprobado)
            ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");

        var ini = HoraBolivia.AUtc(fecha, hora);
        var fin = ini.AddHours(1);
        var ids = complejo.Canchas.Select(c => c.Id).ToList();
        var ocupaciones = await RangosOcupadosAsync(ids, ini, fin);

        var canchas = complejo.Canchas.OrderBy(c => c.Id).Select(c =>
        {
            // Ocupada: hay una ocupación sobre ella misma (su propia reserva, la de una cancha que la contiene o un bloqueo).
            // Parcial: ella está libre pero alguna de sus partes no (la F11 con una mitad reservada).
            var descendientes = Relacionadas(c.Id, complejo.Canchas, soloDescendientes: true);
            string estado = ocupaciones.Any(o => o.CanchaId == c.Id) ? "ocupada"
                : ocupaciones.Any(o => descendientes.Contains(o.CanchaId)) ? "parcial"
                : "libre";
            return new EstadoCanchaDto(c.Id, c.PadreId, c.Nombre, estado);
        }).ToList();

        return new EstadoPlanoDto(complejoId, HoraBolivia.AOffset(ini), HoraBolivia.AOffset(fin), canchas);
    }

    // =====================================================================
    // CREAR RESERVAS
    // =====================================================================

    /// <summary>Reserva desde la app: queda Pendiente y retiene el horario 10 minutos.</summary>
    public Task<ReservaDto> CrearAsync(long usuarioId, ReservaRequest req) =>
        CrearInternoAsync(usuarioId, req.CanchaId, req.DeporteId, req.Inicio, req.Fin, manual: false, personal: null);

    /// <summary>Reserva manual del personal (cliente que llamó o vino en persona): queda Confirmada.</summary>
    public async Task<ReservaDto> CrearManualAsync(long personalId, string rol, ReservaManualRequest req)
    {
        var cancha = await db.Canchas.AsNoTracking().Include(c => c.Complejo).FirstOrDefaultAsync(c => c.Id == req.CanchaId)
                     ?? throw ErrorNegocio.NoEncontrado("Cancha no encontrada.");
        await ExigirPersonalAsync(personalId, rol, cancha.Complejo);

        var clienteId = personalId;
        if (!string.IsNullOrWhiteSpace(req.ClienteEmail))
        {
            var email = req.ClienteEmail.Trim().ToLowerInvariant();
            clienteId = await db.Usuarios.Where(u => u.Email == email).Select(u => (long?)u.Id).FirstOrDefaultAsync()
                        ?? throw ErrorNegocio.NoEncontrado("No hay ningún cliente registrado con ese correo.");
        }
        var nombre = clienteId == personalId ? (string.IsNullOrWhiteSpace(req.NombreCliente) ? "Cliente en mostrador" : req.NombreCliente.Trim()) : null;
        return await CrearInternoAsync(clienteId, req.CanchaId, req.DeporteId, req.Inicio, req.Fin, manual: true, personal: personalId, nombre);
    }

    private async Task<ReservaDto> CrearInternoAsync(long usuarioId, long canchaId, long deporteId,
        DateTimeOffset inicioReq, DateTimeOffset finReq, bool manual, long? personal, string? nombreCliente = null)
    {
        var inicio = inicioReq.UtcDateTime;
        var fin = finReq.UtcDateTime;
        ValidarRango(inicio, fin, maxHoras: 4);

        var cancha = await CanchaPublicaAsync(canchaId);
        var cd = ElegirDeporte(cancha, deporteId);
        ValidarHorarioAtencion(cancha, inicio, fin);

        var usuario = await db.Usuarios.FindAsync(usuarioId) ?? throw ErrorNegocio.NoEncontrado("Usuario no encontrado.");
        if (!usuario.Activo) throw ErrorNegocio.Prohibido("La cuenta está desactivada.");

        // Precio: se suma hora por hora (tarifas nocturnas, fines de semana y feriados)
        var fechaLocal = DateOnly.FromDateTime(HoraBolivia.ALocal(inicio));
        var precios = await PreciosAsync(cancha.Id, cd, fechaLocal);
        decimal total = 0;
        for (var h = inicio; h < fin; h = h.AddHours(1)) total += precios(HoraBolivia.ALocal(h).Hour);

        // Adelanto: porcentaje del complejo, o el 100% si el cliente acumula inasistencias
        var porcentaje = usuario.Inasistencias >= InasistenciasParaAdelantoTotal ? 100 : cancha.Complejo.PorcentajeAdelanto;
        var adelanto = Math.Round(total * porcentaje / 100m, 2);

        var todas = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == cancha.ComplejoId).ToListAsync();
        // Se ocupa la cancha y sus partes (no la cancha que la contiene): así las dos mitades se pueden reservar a la vez,
        // y la F11 choca con cualquier mitad ocupada porque escribe sobre ellas.
        var afectadas = Ocupa(cancha.Id, todas);

        var reserva = new Reserva
        {
            Codigo = await NuevoCodigoAsync(),
            UsuarioId = usuarioId,
            CanchaId = cancha.Id,
            DeporteId = cd.DeporteId,
            Inicio = inicio,
            Fin = fin,
            Total = total,
            Adelanto = adelanto,
            Estado = manual ? EstadosReserva.Confirmada : EstadosReserva.Pendiente,
            ExpiraEn = manual ? null : DateTime.UtcNow.Add(Retencion),
            Origen = manual ? "manual" : "app",
            NombreCliente = nombreCliente,
        };

        try
        {
            // Reserva + ocupaciones en una sola transacción: o se guarda todo o nada
            await db.Database.CreateExecutionStrategy().ExecuteAsync(async () =>
            {
                await using var tx = await db.Database.BeginTransactionAsync();
                db.Reservas.Add(reserva);
                await db.SaveChangesAsync();
                foreach (var id in afectadas)
                    db.Ocupaciones.Add(new Ocupacion { CanchaId = id, ReservaId = reserva.Id, Rango = Rango(inicio, fin) });
                if (manual && adelanto > 0)
                    db.Pagos.Add(new Pago { ReservaId = reserva.Id, Tipo = "adelanto", Metodo = "efectivo", Monto = adelanto, Estado = "aprobado", RevisadoPor = personal });
                await db.SaveChangesAsync();
                await tx.CommitAsync();
            });
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.ExclusionViolation })
        {
            db.ChangeTracker.Clear();
            var alternativas = await AlternativasAsync(cancha, cd.DeporteId, inicio, fin);
            throw ErrorNegocio.Conflicto("Ese horario ya está ocupado (o lo está una cancha que forma parte de esta).", alternativas);
        }

        logger.LogInformation("Reserva {Codigo} creada ({Estado}) en cancha {Cancha}", reserva.Codigo, reserva.Estado, cancha.Nombre);
        return await DetalleAsync(reserva.Id);
    }

    // =====================================================================
    // CONSULTAS
    // =====================================================================

    public async Task<List<ReservaDto>> MiasAsync(long usuarioId) =>
        (await ConsultaReservas().Where(r => r.UsuarioId == usuarioId).OrderByDescending(r => r.Inicio).Take(100).ToListAsync())
        .Select(ADto).ToList();

    public async Task<ReservaDto> DetalleParaAsync(long reservaId, long usuarioId, string rol)
    {
        var r = await ConsultaReservas().FirstOrDefaultAsync(x => x.Id == reservaId)
                ?? throw ErrorNegocio.NoEncontrado("Reserva no encontrada.");
        if (r.UsuarioId != usuarioId) await ExigirPersonalAsync(usuarioId, rol, r.Cancha.Complejo);
        return ADto(r);
    }

    /// <summary>Reservas activas y pasadas de un día en un complejo (calendario del panel).</summary>
    public async Task<List<ReservaDto>> DelDiaAsync(long complejoId, DateOnly fecha, long usuarioId, string rol)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirPersonalAsync(usuarioId, rol, complejo);
        var ini = HoraBolivia.AUtc(fecha, TimeOnly.MinValue);
        var fin = ini.AddDays(1);
        return (await ConsultaReservas()
                .Where(r => r.Cancha.ComplejoId == complejoId && r.Inicio < fin && r.Fin > ini
                            && r.Estado != EstadosReserva.Cancelada && r.Estado != EstadosReserva.Expirada)
                .OrderBy(r => r.Inicio).ToListAsync())
            .Select(ADto).ToList();
    }

    /// <summary>Complejos en los que trabaja el usuario: los suyos (admin), los asignados (empleado) o todos (superadmin).</summary>
    public async Task<List<ComplejoPersonalDto>> ComplejosDelPersonalAsync(long usuarioId, string rol)
    {
        var q = db.Complejos.AsNoTracking();
        q = rol switch
        {
            Roles.SuperAdmin => q,
            Roles.Admin => q.Where(c => c.PropietarioId == usuarioId),
            Roles.Empleado => q.Where(c => c.Empleados.Any(e => e.UsuarioId == usuarioId)),
            _ => q.Where(_ => false),
        };
        return await q.OrderBy(c => c.Nombre)
            .Select(c => new ComplejoPersonalDto(c.Id, c.Nombre, c.Estado, c.PorcentajeAdelanto, c.HorasLimiteCancelacion))
            .ToListAsync();
    }

    /// <summary>Bloqueos de un día en el complejo (para el calendario).</summary>
    public async Task<List<BloqueoDto>> BloqueosDelDiaAsync(long complejoId, DateOnly fecha, long usuarioId, string rol)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirPersonalAsync(usuarioId, rol, complejo);
        var ini = HoraBolivia.AUtc(fecha, TimeOnly.MinValue);
        var fin = ini.AddDays(1);
        return (await db.Bloqueos.AsNoTracking().Include(b => b.Cancha)
                .Where(b => b.Cancha.ComplejoId == complejoId && b.Inicio < fin && b.Fin > ini)
                .OrderBy(b => b.Inicio).ToListAsync())
            .Select(b => new BloqueoDto(b.Id, b.CanchaId, b.Cancha.Nombre, HoraBolivia.AOffset(b.Inicio), HoraBolivia.AOffset(b.Fin), b.Motivo, 0, b.TorneoId != null))
            .ToList();
    }

    // =====================================================================
    // CANCELAR
    // =====================================================================

    public async Task<ReservaDto> CancelarAsync(long reservaId, long usuarioId, string rol)
    {
        var r = await db.Reservas.Include(x => x.Cancha).ThenInclude(c => c.Complejo).Include(x => x.Pagos)
                    .FirstOrDefaultAsync(x => x.Id == reservaId)
                ?? throw ErrorNegocio.NoEncontrado("Reserva no encontrada.");

        var esPersonal = r.UsuarioId != usuarioId || rol != Roles.Cliente
            ? await EsPersonalAsync(usuarioId, rol, r.Cancha.Complejo) : false;
        if (r.UsuarioId != usuarioId && !esPersonal)
            throw ErrorNegocio.Prohibido("No puedes cancelar una reserva que no es tuya.");
        if (!EstadosActivos.Contains(r.Estado))
            throw ErrorNegocio.Invalido($"La reserva ya está en estado {r.Estado}.");

        // Política de cancelación: el cliente solo puede cancelar hasta X horas antes
        if (!esPersonal && r.Estado == EstadosReserva.Confirmada)
        {
            var limite = r.Inicio.AddHours(-r.Cancha.Complejo.HorasLimiteCancelacion);
            if (DateTime.UtcNow > limite)
                throw ErrorNegocio.Invalido(
                    $"Solo se puede cancelar hasta {r.Cancha.Complejo.HorasLimiteCancelacion} horas antes del inicio.");
        }

        await AnularAsync(r, esPersonal ? "El complejo canceló tu reserva" : "Cancelaste tu reserva");
        await db.SaveChangesAsync();
        return await DetalleAsync(r.Id);
    }

    // =====================================================================
    // PAGOS
    // =====================================================================

    /// <summary>El cliente sube el comprobante del adelanto. La retención se extiende para que el complejo lo revise.</summary>
    public async Task<ReservaDto> SubirComprobanteAsync(long reservaId, long usuarioId, ComprobanteRequest req)
    {
        var r = await db.Reservas.Include(x => x.Pagos).FirstOrDefaultAsync(x => x.Id == reservaId)
                ?? throw ErrorNegocio.NoEncontrado("Reserva no encontrada.");
        if (r.UsuarioId != usuarioId) throw ErrorNegocio.Prohibido("Esta reserva no es tuya.");
        if (r.Estado != EstadosReserva.Pendiente) throw ErrorNegocio.Invalido("Esta reserva no está esperando pago.");
        if (r.ExpiraEn is not null && r.ExpiraEn < DateTime.UtcNow)
            throw ErrorNegocio.Invalido("El tiempo de retención terminó. Vuelve a reservar el horario.");
        if (r.Pagos.Any(p => p.Tipo == "adelanto" && p.Estado == "pendiente"))
            throw ErrorNegocio.Conflicto("Ya enviaste un comprobante; el complejo lo está revisando.");

        db.Pagos.Add(new Pago { ReservaId = r.Id, Tipo = "adelanto", Metodo = req.Metodo, Monto = r.Adelanto, ComprobanteUrl = req.ComprobanteUrl });
        r.ExpiraEn = DateTime.UtcNow.Add(TiempoValidacion);
        await db.SaveChangesAsync();
        return await DetalleAsync(r.Id);
    }

    public async Task<List<PagoPendienteDto>> PagosPendientesAsync(long complejoId, long usuarioId, string rol)
    {
        var complejo = await db.Complejos.FindAsync(complejoId) ?? throw ErrorNegocio.NoEncontrado("Complejo no encontrado.");
        await ExigirPersonalAsync(usuarioId, rol, complejo);

        var reservas = await ConsultaReservas()
            .Where(r => r.Cancha.ComplejoId == complejoId && r.Pagos.Any(p => p.Estado == "pendiente"))
            .ToListAsync();
        return reservas
            .SelectMany(r => r.Pagos.Where(p => p.Estado == "pendiente")
                .Select(p => new PagoPendienteDto(p.Id, p.Tipo, p.Monto, p.ComprobanteUrl, HoraBolivia.AOffset(p.Fecha), ADto(r))))
            .OrderBy(p => p.Fecha).ToList();
    }

    /// <summary>El complejo aprueba o rechaza un comprobante (o marca un reembolso como devuelto).</summary>
    public async Task<ReservaDto> ValidarPagoAsync(long pagoId, long usuarioId, string rol, ValidarPagoRequest req)
    {
        var p = await db.Pagos.Include(x => x.Reserva).ThenInclude(r => r.Cancha).ThenInclude(c => c.Complejo)
                    .FirstOrDefaultAsync(x => x.Id == pagoId)
                ?? throw ErrorNegocio.NoEncontrado("Pago no encontrado.");
        await ExigirPersonalAsync(usuarioId, rol, p.Reserva.Cancha.Complejo);
        if (p.Estado != "pendiente") throw ErrorNegocio.Invalido("Este pago ya fue revisado.");

        var r = p.Reserva;
        p.Estado = req.Aprobar ? "aprobado" : "rechazado";
        p.RevisadoPor = usuarioId;

        if (p.Tipo == "adelanto")
        {
            if (req.Aprobar)
            {
                if (r.Estado != EstadosReserva.Pendiente)
                    throw ErrorNegocio.Invalido($"La reserva ya está en estado {r.Estado}.");
                r.Estado = EstadosReserva.Confirmada;
                r.ExpiraEn = null;
                // Las reservas que llegan por la app generan la comisión de CanchaYa (las manuales no)
                if (r.Origen == "app" && !await db.Comisiones.AnyAsync(c => c.ReservaId == r.Id))
                {
                    var pct = r.Cancha.Complejo.ComisionPorcentaje;
                    db.Comisiones.Add(new Comision
                    {
                        ComplejoId = r.Cancha.ComplejoId, ReservaId = r.Id, Base = r.Total,
                        Porcentaje = pct, Monto = Math.Round(r.Total * pct / 100m, 2),
                    });
                }
                Notificar(r.UsuarioId, "Reserva confirmada",
                    $"Tu reserva {r.Codigo} en {r.Cancha.Nombre} está confirmada. Muestra tu QR al llegar.");
            }
            else
            {
                // Se le da otra ventana de 10 minutos para subir un comprobante correcto
                if (r.Estado == EstadosReserva.Pendiente) r.ExpiraEn = DateTime.UtcNow.Add(Retencion);
                Notificar(r.UsuarioId, "Comprobante rechazado",
                    $"El complejo rechazó tu comprobante de la reserva {r.Codigo}. Motivo: {req.Motivo ?? "sin detalle"}. Tienes 10 minutos para enviar otro.");
            }
        }
        await db.SaveChangesAsync();
        return await DetalleAsync(r.Id);
    }

    // =====================================================================
    // CHECK-IN
    // =====================================================================

    public async Task<ReservaDto> CheckinAsync(string codigo, long usuarioId, string rol)
    {
        var cod = codigo.Trim().ToUpperInvariant();
        var r = await db.Reservas.Include(x => x.Cancha).ThenInclude(c => c.Complejo).FirstOrDefaultAsync(x => x.Codigo == cod)
                ?? throw ErrorNegocio.NoEncontrado("No existe una reserva con ese código.");
        await ExigirPersonalAsync(usuarioId, rol, r.Cancha.Complejo);

        if (r.Estado == EstadosReserva.Completada) throw ErrorNegocio.Conflicto("Esta reserva ya hizo check-in.");
        if (r.Estado != EstadosReserva.Confirmada) throw ErrorNegocio.Invalido($"La reserva está en estado {r.Estado}.");
        var ahora = DateTime.UtcNow;
        if (ahora < r.Inicio.AddMinutes(-30)) throw ErrorNegocio.Invalido("El check-in se habilita 30 minutos antes del inicio.");
        if (ahora > r.Fin) throw ErrorNegocio.Invalido("El horario de esta reserva ya terminó.");

        r.Estado = EstadosReserva.Completada;
        r.CheckinEn = ahora;
        await db.SaveChangesAsync();
        return await DetalleAsync(r.Id);
    }

    // =====================================================================
    // BLOQUEOS
    // =====================================================================

    /// <summary>Bloquea una cancha (mantenimiento, lluvia). Las reservas afectadas se cancelan con reembolso y aviso.</summary>
    public async Task<BloqueoDto> BloquearAsync(long usuarioId, string rol, BloqueoRequest req)
    {
        var inicio = req.Inicio.UtcDateTime;
        var fin = req.Fin.UtcDateTime;
        ValidarRango(inicio, fin, maxHoras: 24 * 14);

        var cancha = await db.Canchas.Include(c => c.Complejo).FirstOrDefaultAsync(c => c.Id == req.CanchaId)
                     ?? throw ErrorNegocio.NoEncontrado("Cancha no encontrada.");
        await ExigirPersonalAsync(usuarioId, rol, cancha.Complejo);

        var todas = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == cancha.ComplejoId).ToListAsync();
        var afectadas = Relacionadas(cancha.Id, todas).ToList();
        var bloqueo = new Bloqueo { CanchaId = cancha.Id, Inicio = inicio, Fin = fin, Motivo = req.Motivo.Trim(), CreadoPor = usuarioId };
        var canceladas = 0;

        // Un bloqueo no puede pisar otro bloqueo de la misma cancha (o de una relacionada)
        var otro = await db.Bloqueos.AsNoTracking().Include(b => b.Cancha)
            .Where(b => afectadas.Contains(b.CanchaId) && b.Inicio < fin && b.Fin > inicio)
            .FirstOrDefaultAsync();
        if (otro is not null)
            throw ErrorNegocio.Conflicto($"{otro.Cancha.Nombre} ya está bloqueada de {HoraBolivia.ALocal(otro.Inicio):HH:mm} a {HoraBolivia.ALocal(otro.Fin):HH:mm} ({otro.Motivo}).", null);

        try
        {
        await db.Database.CreateExecutionStrategy().ExecuteAsync(async () =>
        {
            await using var tx = await db.Database.BeginTransactionAsync();
            var choques = await db.Reservas.Include(r => r.Pagos).Include(r => r.Cancha)
                .Where(r => afectadas.Contains(r.CanchaId) && EstadosActivos.Contains(r.Estado) && r.Inicio < fin && r.Fin > inicio)
                .ToListAsync();
            foreach (var r in choques)
                await AnularAsync(r, $"Tu reserva se canceló porque la cancha quedó bloqueada ({bloqueo.Motivo})");
            canceladas = choques.Count;
            await db.SaveChangesAsync();

            db.Bloqueos.Add(bloqueo);
            await db.SaveChangesAsync();
            foreach (var id in Ocupa(cancha.Id, todas))
                db.Ocupaciones.Add(new Ocupacion { CanchaId = id, BloqueoId = bloqueo.Id, Rango = Rango(inicio, fin) });
            await db.SaveChangesAsync();
            await tx.CommitAsync();
        });
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.ExclusionViolation })
        {
            db.ChangeTracker.Clear();
            throw ErrorNegocio.Conflicto("Ese horario se cruza con otro bloqueo o con una reserva que se creó en este momento. Intenta de nuevo.", null);
        }

        return new BloqueoDto(bloqueo.Id, cancha.Id, cancha.Nombre, HoraBolivia.AOffset(inicio), HoraBolivia.AOffset(fin), bloqueo.Motivo, canceladas);
    }

    // =====================================================================
    // TORNEOS: la cancha queda apartada para el partido
    // =====================================================================

    /// <summary>
    /// Aparta la cancha para un partido de torneo (es un bloqueo con motivo). A diferencia de un bloqueo normal,
    /// nunca cancela reservas de clientes: si el horario está ocupado, avisa con qué choca.
    /// </summary>
    public async Task<long> ApartarParaTorneoAsync(long canchaId, DateTime inicio, DateTime fin, string motivo, long usuarioId, long? torneoId = null)
    {
        ValidarRango(inicio, fin, maxHoras: 6);
        var cancha = await db.Canchas.AsNoTracking().FirstOrDefaultAsync(c => c.Id == canchaId)
                     ?? throw ErrorNegocio.NoEncontrado("Cancha no encontrada.");
        var todas = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == cancha.ComplejoId).ToListAsync();
        var afectadas = Relacionadas(cancha.Id, todas).ToList();

        var reserva = await db.Reservas.AsNoTracking().Include(r => r.Cancha)
            .Where(r => afectadas.Contains(r.CanchaId) && EstadosActivos.Contains(r.Estado) && r.Inicio < fin && r.Fin > inicio)
            .FirstOrDefaultAsync();
        if (reserva is not null)
            throw ErrorNegocio.Conflicto($"{reserva.Cancha.Nombre} tiene una reserva de {HoraBolivia.ALocal(reserva.Inicio):HH:mm} a {HoraBolivia.ALocal(reserva.Fin):HH:mm}. Elige otro horario.", null);
        var otro = await db.Bloqueos.AsNoTracking().Include(b => b.Cancha)
            .Where(b => afectadas.Contains(b.CanchaId) && b.Inicio < fin && b.Fin > inicio)
            .FirstOrDefaultAsync();
        if (otro is not null)
            throw ErrorNegocio.Conflicto($"{otro.Cancha.Nombre} está ocupada de {HoraBolivia.ALocal(otro.Inicio):HH:mm} a {HoraBolivia.ALocal(otro.Fin):HH:mm} ({otro.Motivo}).", null);

        var bloqueo = new Bloqueo { CanchaId = cancha.Id, Inicio = inicio, Fin = fin, Motivo = motivo.Length > 150 ? motivo[..150] : motivo, CreadoPor = usuarioId, TorneoId = torneoId };
        try
        {
            await db.Database.CreateExecutionStrategy().ExecuteAsync(async () =>
            {
                await using var tx = await db.Database.BeginTransactionAsync();
                db.Bloqueos.Add(bloqueo);
                await db.SaveChangesAsync();
                foreach (var id in Ocupa(cancha.Id, todas))
                    db.Ocupaciones.Add(new Ocupacion { CanchaId = id, BloqueoId = bloqueo.Id, Rango = Rango(inicio, fin) });
                await db.SaveChangesAsync();
                await tx.CommitAsync();
            });
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.ExclusionViolation })
        {
            db.ChangeTracker.Clear();
            throw ErrorNegocio.Conflicto("Ese horario se acaba de ocupar. Elige otro.", null);
        }
        return bloqueo.Id;
    }

    /// <summary>
    /// Choques que tendría apartar estos turnos (reservas activas o bloqueos en la misma cancha, sus padres o sus hijas).
    /// Los bloqueos del propio torneo no cuentan. Devuelve textos listos para mostrar, por turno.
    /// </summary>
    public async Task<Dictionary<long, List<string>>> ChoquesAsync(long complejoId, List<(long canchaId, DateTime inicio, DateTime fin)> turnos, long? torneoId = null)
    {
        var res = turnos.Select(x => x.canchaId).Distinct().ToDictionary(id => id, _ => new List<string>());
        if (turnos.Count == 0) return res;
        var todas = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == complejoId).ToListAsync();
        var nombres = todas.ToDictionary(c => c.Id, c => c.Nombre);
        var desde = turnos.Min(x => x.inicio);
        var hasta = turnos.Max(x => x.fin);
        var ids = todas.Select(c => c.Id).ToList();
        var reservasRango = await db.Reservas.AsNoTracking()
            .Where(r => ids.Contains(r.CanchaId) && EstadosActivos.Contains(r.Estado) && r.Inicio < hasta && r.Fin > desde)
            .Select(r => new { r.CanchaId, r.Inicio, r.Fin }).ToListAsync();
        var bloqueosRango = await db.Bloqueos.AsNoTracking()
            .Where(b => ids.Contains(b.CanchaId) && b.Inicio < hasta && b.Fin > desde && (torneoId == null || b.TorneoId != torneoId))
            .Select(b => new { b.CanchaId, b.Inicio, b.Fin, b.Motivo }).ToListAsync();
        foreach (var (canchaId, ini, fin) in turnos)
        {
            var afectadas = Relacionadas(canchaId, todas);
            foreach (var r in reservasRango.Where(r => afectadas.Contains(r.CanchaId) && r.Inicio < fin && r.Fin > ini))
                res[canchaId].Add($"{HoraBolivia.ALocal(r.Inicio):ddd dd/MM HH:mm}–{HoraBolivia.ALocal(r.Fin):HH:mm}: reserva en {nombres[r.CanchaId]}");
            foreach (var b in bloqueosRango.Where(b => afectadas.Contains(b.CanchaId) && b.Inicio < fin && b.Fin > ini))
                res[canchaId].Add($"{HoraBolivia.ALocal(b.Inicio):ddd dd/MM HH:mm}–{HoraBolivia.ALocal(b.Fin):HH:mm}: {b.Motivo}");
        }
        return res;
    }

    /// <summary>Aparta todos los turnos del torneo de una sola vez: o se apartan todos o ninguno.</summary>
    public async Task ApartarTurnosTorneoAsync(long complejoId, long torneoId, List<(long canchaId, DateTime inicio, DateTime fin)> turnos, string motivo, long usuarioId)
    {
        var choques = await ChoquesAsync(complejoId, turnos, torneoId);
        var conChoque = choques.Where(c => c.Value.Count > 0).ToList();
        if (conChoque.Count > 0)
        {
            var nombres = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == complejoId).ToDictionaryAsync(c => c.Id, c => c.Nombre);
            var primeros = conChoque.SelectMany(c => c.Value.Take(2)).Take(3);
            throw ErrorNegocio.Conflicto($"Ese horario choca con {conChoque.Sum(c => c.Value.Count)} {(conChoque.Sum(c => c.Value.Count) == 1 ? "reserva o bloqueo" : "reservas o bloqueos")} en " +
                $"{string.Join(", ", conChoque.Select(c => nombres[c.Key]))}: {string.Join("; ", primeros)}. Elige otra cancha u otro horario.", null);
        }
        var todas = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == complejoId).ToListAsync();
        motivo = motivo.Length > 150 ? motivo[..150] : motivo;
        try
        {
            await db.Database.CreateExecutionStrategy().ExecuteAsync(async () =>
            {
                await using var tx = await db.Database.BeginTransactionAsync();
                var nuevos = turnos.Select(x => new Bloqueo { CanchaId = x.canchaId, Inicio = x.inicio, Fin = x.fin, Motivo = motivo, CreadoPor = usuarioId, TorneoId = torneoId }).ToList();
                db.Bloqueos.AddRange(nuevos);
                await db.SaveChangesAsync();
                foreach (var b in nuevos)
                    foreach (var id in Ocupa(b.CanchaId, todas))
                        db.Ocupaciones.Add(new Ocupacion { CanchaId = id, BloqueoId = b.Id, Rango = Rango(b.Inicio, b.Fin) });
                await db.SaveChangesAsync();
                await tx.CommitAsync();
            });
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.ExclusionViolation })
        {
            db.ChangeTracker.Clear();
            throw ErrorNegocio.Conflicto("Alguien acaba de reservar en ese horario. Vuelve a revisar las canchas.", null);
        }
    }

    /// <summary>Libera todo lo que tenía apartado un torneo (o solo lo que empieza desde [desde]). Las ocupaciones se borran en cascada.</summary>
    public Task LiberarTorneoAsync(long torneoId, DateTime? desde = null) =>
        db.Bloqueos.Where(b => b.TorneoId == torneoId && (desde == null || b.Inicio >= desde)).ExecuteDeleteAsync();

    /// <summary>¿Este horario cae dentro de lo que el torneo ya tiene apartado en esa cancha?</summary>
    public Task<bool> DentroDelTorneoAsync(long torneoId, long canchaId, DateTime inicio, DateTime fin) =>
        db.Bloqueos.AnyAsync(b => b.TorneoId == torneoId && b.CanchaId == canchaId && b.Inicio <= inicio && b.Fin >= fin);

    /// <summary>
    /// Quita un bloqueo (por ejemplo, uno puesto por error o porque ya no llovió): la cancha vuelve a estar libre.
    /// Los horarios apartados para un torneo se liberan desde el torneo, no aquí.
    /// </summary>
    public async Task QuitarBloqueoAsync(long bloqueoId, long usuarioId, string rol)
    {
        var bloqueo = await db.Bloqueos.Include(b => b.Cancha).ThenInclude(c => c.Complejo).FirstOrDefaultAsync(b => b.Id == bloqueoId)
                      ?? throw ErrorNegocio.NoEncontrado("Bloqueo no encontrado.");
        await ExigirPersonalAsync(usuarioId, rol, bloqueo.Cancha.Complejo);
        if (bloqueo.TorneoId is not null)
            throw ErrorNegocio.Conflicto("Este horario está apartado para un torneo: se libera desde la pantalla del torneo.", null);
        // Con Remove (y no ExecuteDelete) para que el aviso en tiempo real actualice el plano de todos
        db.Ocupaciones.RemoveRange(await db.Ocupaciones.Where(o => o.BloqueoId == bloqueoId).ToListAsync());
        db.Bloqueos.Remove(bloqueo);
        await db.SaveChangesAsync();
    }

    /// <summary>Libera la cancha que se había apartado para un partido (al reprogramarlo o cancelar el torneo).</summary>
    public async Task LiberarApartadoAsync(long bloqueoId)
    {
        await db.Ocupaciones.Where(o => o.BloqueoId == bloqueoId).ExecuteDeleteAsync();
        await db.Bloqueos.Where(b => b.Id == bloqueoId).ExecuteDeleteAsync();
    }

    /// <summary>¿Trabaja en el complejo (dueño, empleado o superadmin)?</summary>
    public Task<bool> TrabajaEnAsync(long usuarioId, string rol, Complejo complejo) => EsPersonalAsync(usuarioId, rol, complejo);

    // =====================================================================
    // AUXILIARES
    // =====================================================================

    /// <summary>Pasa la reserva a Cancelada, libera sus canchas, registra el reembolso si había adelanto y avisa al cliente.</summary>
    private async Task AnularAsync(Reserva r, string aviso)
    {
        r.Estado = EstadosReserva.Cancelada;
        r.ExpiraEn = null;
        var ocupaciones = await db.Ocupaciones.Where(o => o.ReservaId == r.Id).ToListAsync();
        db.Ocupaciones.RemoveRange(ocupaciones);

        var pagado = r.Pagos.Where(p => p.Tipo == "adelanto" && p.Estado == "aprobado").Sum(p => p.Monto);
        if (pagado > 0)
        {
            db.Pagos.Add(new Pago { ReservaId = r.Id, Tipo = "reembolso", Metodo = "qr", Monto = pagado });
            // Si se devuelve el adelanto, la reserva no le dejó ingreso al complejo: no se cobra comisión
            var comision = await db.Comisiones.FirstOrDefaultAsync(c => c.ReservaId == r.Id && c.Estado == EstadosComision.Pendiente);
            if (comision is not null) comision.Estado = EstadosComision.Anulada;
        }
        Notificar(r.UsuarioId, "Reserva cancelada",
            pagado > 0 ? $"{aviso}. Se registró la devolución de Bs {pagado:0.00}." : $"{aviso}.");
    }

    private void Notificar(long usuarioId, string titulo, string mensaje) =>
        db.Notificaciones.Add(new Notificacion { UsuarioId = usuarioId, Titulo = titulo, Mensaje = mensaje });

    private async Task<Cancha> CanchaPublicaAsync(long canchaId)
    {
        var cancha = await db.Canchas.AsNoTracking()
            .Include(c => c.Complejo)
            .Include(c => c.Horarios)
            .Include(c => c.Deportes).ThenInclude(cd => cd.Deporte)
            .FirstOrDefaultAsync(c => c.Id == canchaId)
            ?? throw ErrorNegocio.NoEncontrado("Cancha no encontrada.");
        if (!cancha.Activa || cancha.Complejo.Estado != EstadosComplejo.Aprobado)
            throw ErrorNegocio.NoEncontrado("Cancha no disponible.");
        return cancha;
    }

    private static CanchaDeporte ElegirDeporte(Cancha cancha, long? deporteId)
    {
        if (cancha.Deportes.Count == 0) throw ErrorNegocio.Invalido("La cancha no tiene deportes configurados.");
        if (deporteId is null) return cancha.Deportes.OrderBy(d => d.DeporteId).First();
        return cancha.Deportes.FirstOrDefault(d => d.DeporteId == deporteId)
               ?? throw ErrorNegocio.Invalido("Esta cancha no admite ese deporte.");
    }

    private static void ValidarRango(DateTime inicio, DateTime fin, int maxHoras)
    {
        if (fin <= inicio) throw ErrorNegocio.Invalido("La hora de fin debe ser posterior a la de inicio.");
        if (inicio.Minute != 0 || inicio.Second != 0 || fin.Minute != 0 || fin.Second != 0)
            throw ErrorNegocio.Invalido("Las reservas van por horas completas (por ejemplo 20:00 a 21:00).");
        if ((fin - inicio).TotalHours > maxHoras) throw ErrorNegocio.Invalido($"Máximo {maxHoras} horas seguidas.");
        if (inicio < DateTime.UtcNow) throw ErrorNegocio.Invalido("No se puede reservar en el pasado.");
        if (inicio > DateTime.UtcNow.AddDays(60)) throw ErrorNegocio.Invalido("Solo se puede reservar hasta 60 días antes.");
    }

    private static void ValidarHorarioAtencion(Cancha cancha, DateTime inicio, DateTime fin)
    {
        var fecha = DateOnly.FromDateTime(HoraBolivia.ALocal(inicio));
        var horario = cancha.Horarios.FirstOrDefault(h => h.DiaSemana == (short)fecha.DayOfWeek)
                      ?? throw ErrorNegocio.Invalido("La cancha no atiende ese día.");
        var (abre, cierra) = RangoDelDia(fecha, horario);
        if (inicio < abre || fin > cierra)
            throw ErrorNegocio.Invalido($"La cancha atiende de {horario.HoraApertura:HH\\:mm} a {horario.HoraCierre:HH\\:mm}.");
    }

    /// <summary>Apertura y cierre en UTC. Si cierra a medianoche o después, el cierre cae al día siguiente.</summary>
    private static (DateTime abre, DateTime cierra) RangoDelDia(DateOnly fecha, HorarioAtencion h)
    {
        var abre = HoraBolivia.AUtc(fecha, h.HoraApertura);
        var cierra = HoraBolivia.AUtc(fecha, h.HoraCierre);
        if (cierra <= abre) cierra = cierra.AddDays(1);
        return (abre, cierra);
    }

    /// <summary>Precio por hora según tarifas (día y franja), feriados, o el precio base del deporte.</summary>
    private async Task<Func<int, decimal>> PreciosAsync(long canchaId, CanchaDeporte cd, DateOnly fecha)
    {
        var tarifas = await db.Tarifas.AsNoTracking()
            .Where(t => t.CanchaId == canchaId && t.DeporteId == cd.DeporteId).ToListAsync();
        var esFeriado = await db.Feriados.AnyAsync(f => f.Fecha == fecha);
        var dia = (short)fecha.DayOfWeek;

        return hora =>
        {
            var t = new TimeOnly(hora, 0);
            bool cubre(Tarifa x) => x.HoraInicio <= t && t < x.HoraFin;
            var tarifa = (esFeriado ? tarifas.FirstOrDefault(x => x.AplicaFeriado && cubre(x)) : null)
                         ?? tarifas.FirstOrDefault(x => !x.AplicaFeriado && x.DiaSemana == dia && cubre(x));
            return tarifa?.PrecioHora ?? cd.PrecioBase;
        };
    }

    private sealed record Ocupado(long CanchaId, DateTime Inicio, DateTime Fin, long? OrigenCanchaId);

    /// <summary>Rangos ocupados (por reservas o bloqueos) en esas canchas que se cruzan con [ini, fin).</summary>
    private async Task<List<Ocupado>> RangosOcupadosAsync(List<long> canchaIds, DateTime ini, DateTime fin)
    {
        var filas = await db.Ocupaciones.AsNoTracking()
            .Where(o => canchaIds.Contains(o.CanchaId) && o.Rango.LowerBound < fin && o.Rango.UpperBound > ini)
            .Select(o => new
            {
                o.CanchaId,
                o.Rango,
                OrigenReserva = o.Reserva != null ? (long?)o.Reserva.CanchaId : null,
                OrigenBloqueo = o.Bloqueo != null ? (long?)o.Bloqueo.CanchaId : null,
            })
            .ToListAsync();
        return filas.Select(f => new Ocupado(f.CanchaId, f.Rango.LowerBound.ToUniversalTime(), f.Rango.UpperBound.ToUniversalTime(),
            f.OrigenReserva ?? f.OrigenBloqueo)).ToList();
    }

    /// <summary>
    /// Canchas que se ocupan juntas: la elegida, sus padres (la grande que la contiene) y sus hijas.
    /// Así, si se reserva la de fútbol 11, sus mitades de fútbol 7 quedan ocupadas, y viceversa.
    /// </summary>
    private static HashSet<long> Relacionadas(long canchaId, IEnumerable<Cancha> todas, bool soloDescendientes = false)
    {
        var lista = todas.ToList();
        var porId = lista.ToDictionary(c => c.Id);
        var resultado = new HashSet<long> { canchaId };

        if (!soloDescendientes && porId.TryGetValue(canchaId, out var actual))
            while (actual.PadreId is long padreId && porId.TryGetValue(padreId, out var padre) && resultado.Add(padreId))
                actual = padre;

        var cola = new Queue<long>([canchaId]);
        while (cola.Count > 0)
        {
            var id = cola.Dequeue();
            foreach (var hija in lista.Where(c => c.PadreId == id))
                if (resultado.Add(hija.Id)) cola.Enqueue(hija.Id);
        }
        return resultado;
    }

    /// <summary>Canchas donde se escribe la ocupación de una reserva o bloqueo: la cancha y todas sus partes.</summary>
    private static HashSet<long> Ocupa(long canchaId, IEnumerable<Cancha> todas) => Relacionadas(canchaId, todas, soloDescendientes: true);

    /// <summary>La cancha y sus partes (para saber si se puede usar entera).</summary>
    private async Task<List<long>> DescendientesAsync(Cancha cancha)
    {
        var todas = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == cancha.ComplejoId).ToListAsync();
        return Ocupa(cancha.Id, todas).ToList();
    }

    private static NpgsqlRange<DateTime> Rango(DateTime inicio, DateTime fin) =>
        new(DateTime.SpecifyKind(inicio, DateTimeKind.Utc), true, DateTime.SpecifyKind(fin, DateTimeKind.Utc), false);

    /// <summary>Hasta 4 opciones: la misma cancha en otras horas del día, u otras canchas con el mismo deporte a la misma hora.</summary>
    private async Task<List<AlternativaDto>> AlternativasAsync(Cancha cancha, long deporteId, DateTime inicio, DateTime fin)
    {
        var duracion = fin - inicio;
        var opciones = new List<AlternativaDto>();
        var fecha = DateOnly.FromDateTime(HoraBolivia.ALocal(inicio));
        var horario = cancha.Horarios.FirstOrDefault(h => h.DiaSemana == (short)fecha.DayOfWeek);

        if (horario is not null)
        {
            var (abre, cierra) = RangoDelDia(fecha, horario);
            var ocupados = await RangosOcupadosAsync(await DescendientesAsync(cancha), abre, cierra);
            for (var ini = abre; ini.Add(duracion) <= cierra && opciones.Count < 3; ini = ini.AddHours(1))
            {
                var f = ini.Add(duracion);
                if (ini > DateTime.UtcNow && !ocupados.Any(o => o.Inicio < f && o.Fin > ini))
                    opciones.Add(new AlternativaDto(cancha.Id, cancha.Nombre, HoraBolivia.AOffset(ini), HoraBolivia.AOffset(f)));
            }
        }

        var otras = await db.Canchas.AsNoTracking()
            .Where(c => c.ComplejoId == cancha.ComplejoId && c.Id != cancha.Id && c.Activa && c.Deportes.Any(d => d.DeporteId == deporteId))
            .ToListAsync();
        if (otras.Count > 0)
        {
            var todasComplejo = await db.Canchas.AsNoTracking().Where(c => c.ComplejoId == cancha.ComplejoId && c.Activa).ToListAsync();
            var ocupadas = (await RangosOcupadosAsync(todasComplejo.Select(o => o.Id).ToList(), inicio, fin)).Select(o => o.CanchaId).ToHashSet();
            foreach (var o in otras.Where(o => !Ocupa(o.Id, todasComplejo).Overlaps(ocupadas)).Take(4 - opciones.Count))
                opciones.Add(new AlternativaDto(o.Id, o.Nombre, HoraBolivia.AOffset(inicio), HoraBolivia.AOffset(fin)));
        }
        return opciones;
    }

    private async Task<string> NuevoCodigoAsync()
    {
        const string letras = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // sin 0/O ni 1/I para que no se confundan
        while (true)
        {
            var codigo = "CY-" + new string(Enumerable.Range(0, 6).Select(_ => letras[Random.Shared.Next(letras.Length)]).ToArray());
            if (!await db.Reservas.AnyAsync(r => r.Codigo == codigo)) return codigo;
        }
    }

    /// <summary>Superadmin, el dueño del complejo o un empleado asignado a él.</summary>
    private async Task<bool> EsPersonalAsync(long usuarioId, string rol, Complejo complejo) => rol switch
    {
        Roles.SuperAdmin => true,
        Roles.Admin => complejo.PropietarioId == usuarioId,
        Roles.Empleado => await db.EmpleadosComplejo.AnyAsync(e => e.UsuarioId == usuarioId && e.ComplejoId == complejo.Id),
        _ => false,
    };

    private async Task ExigirPersonalAsync(long usuarioId, string rol, Complejo complejo)
    {
        if (!await EsPersonalAsync(usuarioId, rol, complejo))
            throw ErrorNegocio.Prohibido("No trabajas en este complejo.");
    }

    private IQueryable<Reserva> ConsultaReservas() =>
        db.Reservas.AsNoTracking()
            .Include(r => r.Cancha).ThenInclude(c => c.Complejo)
            .Include(r => r.Deporte)
            .Include(r => r.Usuario)
            .Include(r => r.Resena)
            .Include(r => r.Pagos);

    private async Task<ReservaDto> DetalleAsync(long id) =>
        ADto(await ConsultaReservas().FirstAsync(r => r.Id == id));

    private static ReservaDto ADto(Reserva r) => new(
        r.Id, r.Codigo, r.Estado,
        r.Cancha.ComplejoId, r.Cancha.Complejo.Nombre, r.CanchaId, r.Cancha.Nombre, r.DeporteId, r.Deporte.Nombre,
        HoraBolivia.AOffset(r.Inicio), HoraBolivia.AOffset(r.Fin), r.Total, r.Adelanto,
        HoraBolivia.AOffset(r.ExpiraEn), r.Origen, r.UsuarioId, r.NombreCliente ?? r.Usuario.Nombre, HoraBolivia.AOffset(r.CheckinEn),
        r.Pagos.OrderBy(p => p.Fecha).Select(p => new PagoDto(p.Id, p.Tipo, p.Metodo, p.Monto, p.Estado, p.ComprobanteUrl, HoraBolivia.AOffset(p.Fecha))).ToList(),
        r.Cancha.Complejo.Direccion, r.Cancha.Complejo.Latitud, r.Cancha.Complejo.Longitud, r.Cancha.Complejo.Telefono,
        PuedeCalificar(r), r.Resena?.Puntuacion);

    /// <summary>Solo califica quien de verdad jugó: llegó (check-in), la hora ya pasó y no lo hizo antes (hasta 30 días después).</summary>
    private static bool PuedeCalificar(Reserva r) =>
        r.Resena is null && r.CheckinEn is not null && r.Origen == "app"
        && r.Estado != EstadosReserva.Cancelada && r.Estado != EstadosReserva.NoAsistio
        && r.Fin <= DateTime.UtcNow && r.Fin > DateTime.UtcNow.AddDays(-30);

    // =====================================================================
    // RESEÑAS
    // =====================================================================

    /// <summary>El cliente califica el complejo después de haber jugado.</summary>
    public async Task<ReservaDto> CalificarAsync(long reservaId, long usuarioId, ResenaRequest req)
    {
        var r = await db.Reservas.Include(x => x.Resena).Include(x => x.Cancha)
                    .FirstOrDefaultAsync(x => x.Id == reservaId && x.UsuarioId == usuarioId)
                ?? throw ErrorNegocio.NoEncontrado("Reserva no encontrada.");
        if (r.Resena is not null) throw ErrorNegocio.Conflicto("Ya calificaste esta reserva.");
        if (r.CheckinEn is null || r.Estado == EstadosReserva.Cancelada || r.Estado == EstadosReserva.NoAsistio)
            throw ErrorNegocio.Invalido("Solo puedes calificar un complejo en el que jugaste.");
        if (r.Fin > DateTime.UtcNow) throw ErrorNegocio.Invalido("Podrás calificar cuando termine tu hora.");

        db.Resenas.Add(new Resena
        {
            ReservaId = r.Id, UsuarioId = usuarioId, ComplejoId = r.Cancha.ComplejoId,
            Puntuacion = req.Puntuacion,
            Comentario = string.IsNullOrWhiteSpace(req.Comentario) ? null : req.Comentario.Trim(),
        });
        await db.SaveChangesAsync();
        return await DetalleAsync(r.Id);
    }

    /// <summary>De esos complejos, los que tienen al menos una cancha abierta y libre en esa hora (filtro del mapa).</summary>
    public async Task<HashSet<long>> ComplejosLibresAsync(List<long> complejoIds, DateOnly fecha, TimeOnly hora, long? deporteId)
    {
        var ini = HoraBolivia.AUtc(fecha, hora);
        var fin = ini.AddHours(1);
        if (ini <= DateTime.UtcNow) return [];

        var canchas = await db.Canchas.AsNoTracking().Include(c => c.Horarios).Include(c => c.Deportes)
            .Where(c => complejoIds.Contains(c.ComplejoId) && c.Activa).ToListAsync();
        if (deporteId is not null) canchas = canchas.Where(c => c.Deportes.Any(d => d.DeporteId == deporteId)).ToList();

        var abiertas = canchas.Where(c =>
        {
            var h = c.Horarios.FirstOrDefault(x => x.DiaSemana == (short)fecha.DayOfWeek);
            if (h is null) return false;
            var (abre, cierra) = RangoDelDia(fecha, h);
            return ini >= abre && fin <= cierra;
        }).ToList();
        if (abiertas.Count == 0) return [];

        var ocupadas = (await RangosOcupadosAsync(canchas.Select(c => c.Id).ToList(), ini, fin)).Select(o => o.CanchaId).ToHashSet();
        var todasActivas = await db.Canchas.AsNoTracking().Where(c => complejoIds.Contains(c.ComplejoId) && c.Activa).ToListAsync();
        return abiertas.Where(c => !Ocupa(c.Id, todasActivas).Overlaps(ocupadas)).Select(c => c.ComplejoId).ToHashSet();
    }
}
