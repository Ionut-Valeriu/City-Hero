using System.Text;
using System.Text.Json;
using CityHero.Data;
using CityHero.DTOs;
using CityHero.Extensions;
using CityHero.Middleware;
using CityHero.Options;
using CityHero.Repositories;
using CityHero.Security;
using CityHero.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi;

var builder = WebApplication.CreateBuilder(args);

var jwtSection = builder.Configuration.GetSection(JwtOptions.SectionName);
var jwtOptions = jwtSection.Get<JwtOptions>() ?? new JwtOptions();
var envJwtKey = Environment.GetEnvironmentVariable("JWT_KEY");
if (!string.IsNullOrWhiteSpace(envJwtKey))
{
    jwtOptions.Key = envJwtKey;
}

builder.Services.Configure<JwtOptions>(opts =>
{
    opts.Issuer = jwtOptions.Issuer;
    opts.Audience = jwtOptions.Audience;
    opts.Key = jwtOptions.Key;
    opts.ExpirationMinutes = jwtOptions.ExpirationMinutes;
});

builder.Services.AddDbContext<CityHeroDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));

builder.Services.AddScoped<IUserRepository, UserRepository>();
builder.Services.AddScoped<IInstitutionMemberRepository, InstitutionMemberRepository>();
builder.Services.AddScoped<ICategoryRepository, CategoryRepository>();
builder.Services.AddScoped<IReportRepository, ReportRepository>();
builder.Services.AddScoped<IProfileRepository, ProfileRepository>();
builder.Services.AddScoped<ICityHealthRepository, CityHealthRepository>();
builder.Services.Configure<SmtpOptions>(opts =>
{
    var smtpSection = builder.Configuration.GetSection(SmtpOptions.SectionName);
    smtpSection.Bind(opts);
    if (!string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("SMTP_HOST")))
        opts.Host = Environment.GetEnvironmentVariable("SMTP_HOST");
    if (int.TryParse(Environment.GetEnvironmentVariable("SMTP_PORT"), out var smtpPort))
        opts.Port = smtpPort;
    if (!string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("SMTP_FROM")))
        opts.FromAddress = Environment.GetEnvironmentVariable("SMTP_FROM")!;
    if (!string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("SMTP_USER")))
        opts.Username = Environment.GetEnvironmentVariable("SMTP_USER");
    if (!string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("SMTP_PASSWORD")))
        opts.Password = Environment.GetEnvironmentVariable("SMTP_PASSWORD");
    if (bool.TryParse(Environment.GetEnvironmentVariable("SMTP_USE_SSL"), out var useSsl))
        opts.UseSsl = useSsl;
});

builder.Services.AddSingleton<IPasswordService, PasswordService>();
builder.Services.AddSingleton<IJwtTokenService, JwtTokenService>();
builder.Services.AddSingleton<IEmailSender, SmtpEmailSender>();
builder.Services.AddScoped<IAuthorityRoutingService, AuthorityRoutingService>();
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddScoped<IAccountService, AccountService>();
builder.Services.AddScoped<IAdminMemberService, AdminMemberService>();
builder.Services.AddScoped<IReportService, ReportService>();
builder.Services.AddScoped<IProfileService, ProfileService>();
builder.Services.AddScoped<ICityHealthService, CityHealthService>();
builder.Services.AddScoped<IAuthorizationHandler, ActiveAccountHandler>();
builder.Services.AddPhotoStorageFeature(builder.Configuration);

var jsonErrorOptions = new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = jwtOptions.Issuer,
            ValidAudience = jwtOptions.Audience,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtOptions.Key)),
            ClockSkew = TimeSpan.FromMinutes(1)
        };

        options.Events = new JwtBearerEvents
        {
            OnChallenge = async context =>
            {
                context.HandleResponse();
                context.Response.StatusCode = StatusCodes.Status401Unauthorized;
                context.Response.ContentType = "application/json; charset=utf-8";
                var payload = new ApiErrorResponse("UNAUTHORIZED", "Autentificarea este necesară.");
                await context.Response.WriteAsync(JsonSerializer.Serialize(payload, jsonErrorOptions));
            },
            OnForbidden = async context =>
            {
                context.Response.StatusCode = StatusCodes.Status403Forbidden;
                context.Response.ContentType = "application/json; charset=utf-8";
                var payload = new ApiErrorResponse("FORBIDDEN", "Nu aveți permisiunea necesară pentru această acțiune.");
                await context.Response.WriteAsync(JsonSerializer.Serialize(payload, jsonErrorOptions));
            }
        };
    });

builder.Services.AddAuthorizationBuilder()
    .AddPolicy("ActiveAccount", policy =>
    {
        policy.RequireAuthenticatedUser();
        policy.AddRequirements(new ActiveAccountRequirement());
    });

builder.Services.AddCors(options =>
{
    options.AddPolicy("DevFrontend", policy =>
    {
        policy
            .SetIsOriginAllowed(origin =>
                Uri.TryCreate(origin, UriKind.Absolute, out var uri) &&
                (uri.Host == "localhost" || uri.Host == "127.0.0.1"))
            .AllowAnyHeader()
            .AllowAnyMethod()
            .WithExposedHeaders("X-Total-Count", "X-Page", "X-Page-Size");
    });
});

builder.Services.AddControllers();
builder.Services.AddOpenApi(options =>
{
    options.AddDocumentTransformer((document, _, _) =>
    {
        document.Components ??= new OpenApiComponents();
        document.Components.SecuritySchemes ??= new Dictionary<string, IOpenApiSecurityScheme>();
        document.Components.SecuritySchemes["Bearer"] = new OpenApiSecurityScheme
        {
            Type = SecuritySchemeType.Http,
            Scheme = "bearer",
            BearerFormat = "JWT",
            In = ParameterLocation.Header,
            Description = "Enter your JWT token (without the 'Bearer ' prefix)."
        };

        document.Security ??= [];
        document.Security.Add(new OpenApiSecurityRequirement
        {
            [new OpenApiSecuritySchemeReference("Bearer", document)] = []
        });

        return Task.CompletedTask;
    });
});

var app = builder.Build();

if (string.Equals(Environment.GetEnvironmentVariable("APPLY_MIGRATIONS"), "true", StringComparison.OrdinalIgnoreCase))
{
    using var scope = app.Services.CreateScope();
    var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
    var startupLogger = scope.ServiceProvider.GetRequiredService<ILoggerFactory>().CreateLogger("StartupMigrations");

    const int maxAttempts = 10;
    for (var attempt = 1; attempt <= maxAttempts; attempt++)
    {
        try
        {
            await db.Database.MigrateAsync();
            startupLogger.LogInformation("Database migrations applied successfully.");
            break;
        }
        catch (Exception ex) when (attempt < maxAttempts)
        {
            startupLogger.LogWarning(ex, "Database migration attempt {Attempt}/{MaxAttempts} failed; retrying in 2s...", attempt, maxAttempts);
            await Task.Delay(TimeSpan.FromSeconds(2));
        }
    }

    var adminPasswordOverride = Environment.GetEnvironmentVariable("ADMIN_SEED_PASSWORD");
    if (!string.IsNullOrWhiteSpace(adminPasswordOverride))
    {
        var passwordService = scope.ServiceProvider.GetRequiredService<IPasswordService>();
        await Epic1DemoSeeder.ApplyAdminPasswordOverrideAsync(db, passwordService, adminPasswordOverride, startupLogger);
    }

    if (string.Equals(Environment.GetEnvironmentVariable("SEED_EPIC1_DEMO"), "true", StringComparison.OrdinalIgnoreCase))
    {
        var userRepository = scope.ServiceProvider.GetRequiredService<IUserRepository>();
        var reportRepository = scope.ServiceProvider.GetRequiredService<IReportRepository>();
        var passwordService = scope.ServiceProvider.GetRequiredService<IPasswordService>();
        var demoPassword = Environment.GetEnvironmentVariable("DEMO_SEED_PASSWORD");
        await Epic1DemoSeeder.SeedAsync(db, userRepository, reportRepository, passwordService, demoPassword, startupLogger);
    }
}

app.UseMiddleware<ExceptionHandlingMiddleware>();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.UseSwaggerUI(options =>
    {
        options.SwaggerEndpoint("/openapi/v1.json", "CityHero API v1");
        options.RoutePrefix = "swagger";
    });
    app.UseCors("DevFrontend");

    // Development-only fallback if APPLY_MIGRATIONS is not enabled on startup.
    if (!string.Equals(Environment.GetEnvironmentVariable("APPLY_MIGRATIONS"), "true", StringComparison.OrdinalIgnoreCase))
    {
        var devAdminPassword = Environment.GetEnvironmentVariable("ADMIN_SEED_PASSWORD");
        if (!string.IsNullOrWhiteSpace(devAdminPassword))
        {
            using var scope = app.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
            var passwordService = scope.ServiceProvider.GetRequiredService<IPasswordService>();
            var startupLogger = scope.ServiceProvider.GetRequiredService<ILoggerFactory>().CreateLogger("StartupSeed");
            await Epic1DemoSeeder.ApplyAdminPasswordOverrideAsync(db, passwordService, devAdminPassword, startupLogger);
        }
    }
}

var webRootPath = app.Environment.WebRootPath ?? Path.Combine(app.Environment.ContentRootPath, "wwwroot");
var spaIndexPath = Path.Combine(webRootPath, "index.html");
var hasWebBundle = File.Exists(spaIndexPath);

if (hasWebBundle)
{
    app.UseDefaultFiles();
    app.UseStaticFiles(new StaticFileOptions
    {
        OnPrepareResponse = ctx =>
        {
            var name = ctx.File.Name;
            if (name.Equals("index.html", StringComparison.OrdinalIgnoreCase) ||
                name.Equals("flutter_bootstrap.js", StringComparison.OrdinalIgnoreCase) ||
                name.Equals("flutter_service_worker.js", StringComparison.OrdinalIgnoreCase) ||
                name.Equals("main.dart.js", StringComparison.OrdinalIgnoreCase) ||
                name.Equals("version.json", StringComparison.OrdinalIgnoreCase))
            {
                ctx.Context.Response.Headers.CacheControl = "no-cache, no-store, must-revalidate";
            }
        }
    });
}

app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/health", () => Results.Ok(new { status = "healthy" })).AllowAnonymous();
app.MapGet("/health/ready", async (CityHeroDbContext db, CancellationToken ct) =>
{
    try
    {
        var connected = await db.Database.CanConnectAsync(ct);
        return connected
            ? Results.Ok(new { status = "ready", database = "connected" })
            : Results.Json(new { status = "unready", database = "disconnected" }, statusCode: StatusCodes.Status503ServiceUnavailable);
    }
    catch
    {
        return Results.Json(new { status = "unready", database = "error" }, statusCode: StatusCodes.Status503ServiceUnavailable);
    }
}).AllowAnonymous();
app.MapControllers();

if (hasWebBundle)
{
    app.MapFallback(async context =>
    {
        if (context.Request.Path.StartsWithSegments("/api") ||
            context.Request.Path.StartsWithSegments("/swagger") ||
            context.Request.Path.StartsWithSegments("/openapi"))
        {
            context.Response.StatusCode = StatusCodes.Status404NotFound;
            context.Response.ContentType = "application/json; charset=utf-8";
            var payload = new ApiErrorResponse("NOT_FOUND", "Resursa solicitată nu există.");
            await context.Response.WriteAsync(JsonSerializer.Serialize(payload, jsonErrorOptions));
            return;
        }

        context.Response.Headers.CacheControl = "no-cache, no-store, must-revalidate";
        context.Response.ContentType = "text/html; charset=utf-8";
        await context.Response.SendFileAsync(spaIndexPath);
    });
}

app.Run();

public partial class Program;
