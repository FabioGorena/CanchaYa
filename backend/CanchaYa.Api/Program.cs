using System.Text;
using CanchaYa.Api.Common;
using CanchaYa.Api.Data;
using CanchaYa.Api.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;

var builder = WebApplication.CreateBuilder(args);

// ---------- Base de datos (PostgreSQL) ----------
// EnableRetryOnFailure: si la conexión se corta (por ejemplo al reiniciar la base), reintenta solo
builder.Services.AddSingleton<CanchaYa.Api.TiempoReal.AvisoCambios>();
builder.Services.AddDbContext<CanchaYaDbContext>((sp, opt) => opt
    .UseNpgsql(builder.Configuration.GetConnectionString("CanchaYa"), npg => npg.EnableRetryOnFailure(3))
    .AddInterceptors(sp.GetRequiredService<CanchaYa.Api.TiempoReal.AvisoCambios>()));
builder.Services.AddSignalR();

// ---------- Autenticacion JWT ----------
var jwtSection = builder.Configuration.GetSection("Jwt");
builder.Services.Configure<JwtOptions>(jwtSection);
var jwt = jwtSection.Get<JwtOptions>() ?? throw new InvalidOperationException("Falta la sección Jwt en appsettings.json");
if (jwt.Key.Length < 32)
    throw new InvalidOperationException("Jwt:Key debe tener al menos 32 caracteres.");

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = jwt.Issuer,
            ValidateAudience = true,
            ValidAudience = jwt.Audience,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwt.Key)),
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromMinutes(1),
        };
        // El navegador no puede mandar cabeceras al abrir el WebSocket de SignalR: el token llega por la URL
        o.Events = new JwtBearerEvents
        {
            OnMessageReceived = ctx =>
            {
                var token = ctx.Request.Query["access_token"];
                if (!string.IsNullOrEmpty(token) && ctx.HttpContext.Request.Path.StartsWithSegments("/hub")) ctx.Token = token;
                return Task.CompletedTask;
            },
        };
    });
builder.Services.AddAuthorization();

// ---------- Servicios (capa de negocio) ----------
builder.Services.AddScoped<ITokenService, TokenService>();
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddScoped<IDeporteService, DeporteService>();
builder.Services.AddScoped<IComplejoService, ComplejoService>();
builder.Services.AddScoped<ReservaService>();
builder.Services.AddScoped<CanchaService>();
builder.Services.AddScoped<CobroService>();
builder.Services.AddScoped<ReporteService>();
builder.Services.AddScoped<TorneoService>();
builder.Services.AddHostedService<TareasAutomaticas>();   // expira retenciones y marca inasistencias

// ---------- CORS: panel web (React/Vite) y Flutter web en desarrollo ----------
builder.Services.AddCors(o => o.AddPolicy("Frontends", p => p
    .SetIsOriginAllowed(origen => new Uri(origen).Host is "localhost" or "127.0.0.1")
    .AllowAnyHeader()
    .AllowAnyMethod()));

builder.Services.AddControllers();
builder.Services.AddProblemDetails();

// ---------- Swagger con boton "Authorize" para el JWT ----------
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new OpenApiInfo
    {
        Title = "CanchaYa API",
        Version = "v1",
        Description = "API REST del sistema de reserva de canchas deportivas (ASP.NET Core .NET 10 + PostgreSQL). Horas en Bolivia (-04:00).",
    });
    var xml = Path.Combine(AppContext.BaseDirectory, $"{typeof(Program).Assembly.GetName().Name}.xml");
    if (File.Exists(xml)) c.IncludeXmlComments(xml);
    c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Name = "Authorization",
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT",
        In = ParameterLocation.Header,
        Description = "Pega solo el token (sin la palabra Bearer).",
    });
    c.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        {
            new OpenApiSecurityScheme
            {
                Reference = new OpenApiReference { Type = ReferenceType.SecurityScheme, Id = "Bearer" },
            },
            Array.Empty<string>()
        },
    });
});

var app = builder.Build();

// Detrás de un túnel o proxy HTTPS (Cloudflare, Caddy) la API recibe http: con esto
// sabe que el cliente llegó por https y arma bien las URLs de las imágenes.
var reenviados = new ForwardedHeadersOptions
{
    ForwardedHeaders = Microsoft.AspNetCore.HttpOverrides.ForwardedHeaders.XForwardedFor | Microsoft.AspNetCore.HttpOverrides.ForwardedHeaders.XForwardedProto,
};
reenviados.KnownIPNetworks.Clear();
reenviados.KnownProxies.Clear();
app.UseForwardedHeaders(reenviados);

app.UseMiddleware<ManejoErroresMiddleware>();

app.UseSwagger();
app.UseSwaggerUI(c =>
{
    c.SwaggerEndpoint("/swagger/v1/swagger.json", "CanchaYa API v1");
    c.DocumentTitle = "CanchaYa API";
});

// Archivos públicos en wwwroot: subidas (comprobantes y QR de cobro) y app/ (la app Flutter compilada para web).
// Se usa un proveedor propio porque ASP.NET ignora wwwroot si no existía al arrancar.
var raizWeb = Path.Combine(app.Environment.ContentRootPath, "wwwroot");
Directory.CreateDirectory(Path.Combine(raizWeb, "subidas"));
var tipos = new Microsoft.AspNetCore.StaticFiles.FileExtensionContentTypeProvider();
tipos.Mappings[".wasm"] = "application/wasm";
tipos.Mappings[".mjs"] = "text/javascript";
tipos.Mappings[".apk"] = "application/vnd.android.package-archive";
// Shaders de Flutter (efecto de toque de los botones): sin este tipo ASP.NET responde 404 y la app lanza un error al tocar
tipos.Mappings[".frag"] = "application/octet-stream";
tipos.Mappings[".bin"] = "application/octet-stream";
var archivosWeb = new Microsoft.Extensions.FileProviders.PhysicalFileProvider(raizWeb);
app.UseDefaultFiles(new DefaultFilesOptions { FileProvider = archivosWeb });
app.UseStaticFiles(new StaticFileOptions
{
    FileProvider = archivosWeb, ContentTypeProvider = tipos,
    // La app web se actualiza seguido: que el navegador (y Safari del iPhone) siempre pregunte si hay versión nueva
    OnPrepareResponse = c =>
    {
        var n = c.File.Name;
        if (n.EndsWith(".html") || n.EndsWith(".js") || n.EndsWith(".json") || n.EndsWith(".mjs") || n.EndsWith(".wasm"))
            c.Context.Response.Headers.CacheControl = "no-cache";
    },
});

app.UseCors("Frontends");
app.UseAuthentication();
app.UseAuthorization();

app.MapControllers();
app.MapHub<CanchaYa.Api.TiempoReal.CanalHub>("/hub");
app.MapGet("/", () => Results.Redirect("/swagger")).ExcludeFromDescription();

app.Run();
