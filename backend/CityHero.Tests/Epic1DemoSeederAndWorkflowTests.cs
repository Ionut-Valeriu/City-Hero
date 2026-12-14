using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using CityHero.Data;
using CityHero.DTOs.Admin;
using CityHero.DTOs.Auth;
using CityHero.DTOs.Authority;
using CityHero.DTOs.CityHealth;
using CityHero.DTOs.Profile;
using CityHero.DTOs.Reports;
using CityHero.Repositories;
using CityHero.Services;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;

namespace CityHero.Tests;

public class Epic1DemoSeederUnitTests
{
    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("short7!")]
    public async Task SeedAsync_WithMissingOrShortPassword_SkipsWithoutHardcodedCredentials(string? demoPassword)
    {
        var result = await Epic1DemoSeeder.SeedAsync(
            db: null!,
            userRepository: null!,
            reportRepository: null!,
            passwordService: new PasswordService(),
            demoPassword: demoPassword,
            logger: NullLogger.Instance);

        Assert.False(result.Seeded);
        Assert.Equal(0, result.UsersCreated);
        Assert.Equal(0, result.ReportsCreated);
        Assert.Equal(0, result.ActionsCreated);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("1234567")]
    public async Task ApplyAdminPasswordOverrideAsync_WithMissingOrShortPassword_ReturnsFalse(string? adminPassword)
    {
        var applied = await Epic1DemoSeeder.ApplyAdminPasswordOverrideAsync(
            db: null!,
            passwordService: new PasswordService(),
            adminPassword: adminPassword,
            logger: NullLogger.Instance);

        Assert.False(applied);
    }
}

public class Epic1DemoSeederAndWorkflowTests : IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        PropertyNameCaseInsensitive = true
    };

    private readonly string _testDbName = $"CityHeroDB_E1_{Guid.NewGuid():N}"[..28];
    private WebApplicationFactory<Program>? _factory;
    private string? _testConnectionString;

    public async Task InitializeAsync()
    {
        if (!IsSqlServerReachable())
        {
            return;
        }

        var baseConn = ResolveBaseConnectionString();
        var csb = new SqlConnectionStringBuilder(baseConn)
        {
            InitialCatalog = _testDbName
        };
        _testConnectionString = csb.ConnectionString;

        _factory = new WebApplicationFactory<Program>()
            .WithWebHostBuilder(builder =>
            {
                builder.UseEnvironment("Development");
                builder.ConfigureAppConfiguration((_, cfg) =>
                {
                    cfg.AddInMemoryCollection(new Dictionary<string, string?>
                    {
                        ["ConnectionStrings:DefaultConnection"] = _testConnectionString
                    });
                });
            });

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
        await db.Database.MigrateAsync();
    }

    public async Task DisposeAsync()
    {
        if (_factory is not null)
        {
            await _factory.DisposeAsync();
        }

        if (_testConnectionString is null)
        {
            return;
        }

        var masterCsb = new SqlConnectionStringBuilder(_testConnectionString)
        {
            InitialCatalog = "master"
        };
        await using var conn = new SqlConnection(masterCsb.ConnectionString);
        await conn.OpenAsync();
        await using var cmd = new SqlCommand(
            $"""
             IF DB_ID(N'{_testDbName}') IS NOT NULL
             BEGIN
                 ALTER DATABASE [{_testDbName}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
                 DROP DATABASE [{_testDbName}];
             END
             """,
            conn);
        await cmd.ExecuteNonQueryAsync();
    }

    [SqlServerFact]
    public async Task Epic1DemoSeeder_DoesNotDuplicateData_AndPopulatesRealViewsThroughTriggers()
    {
        var ephemeralAdminPass = $"Adm_{Guid.NewGuid():N}"[..16] + "!";
        var ephemeralDemoPass = $"Demo_{Guid.NewGuid():N}"[..16] + "!";

        using var scope = _factory!.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
        var userRepo = scope.ServiceProvider.GetRequiredService<IUserRepository>();
        var reportRepo = scope.ServiceProvider.GetRequiredService<IReportRepository>();
        var passwordService = scope.ServiceProvider.GetRequiredService<IPasswordService>();

        var adminUpdated = await Epic1DemoSeeder.ApplyAdminPasswordOverrideAsync(
            db, passwordService, ephemeralAdminPass, NullLogger.Instance);
        Assert.True(adminUpdated);

        var firstRun = await Epic1DemoSeeder.SeedAsync(
            db, userRepo, reportRepo, passwordService, ephemeralDemoPass, NullLogger.Instance);
        Assert.True(firstRun.Seeded);
        Assert.Equal(6, firstRun.UsersCreated);
        Assert.Equal(14, firstRun.ReportsCreated);
        Assert.True(firstRun.ActionsCreated > 40);

        // Running the seeder a second time must not create duplicates.
        var secondRun = await Epic1DemoSeeder.SeedAsync(
            db, userRepo, reportRepo, passwordService, ephemeralDemoPass, NullLogger.Instance);
        Assert.True(secondRun.Seeded);
        Assert.Equal(0, secondRun.UsersCreated);
        Assert.Equal(0, secondRun.ReportsCreated);
        Assert.Equal(0, secondRun.ActionsCreated);

        // Verify live SQL views reflect calibrated EPIC 1 demo fixtures accurately.
        var totalReports = await db.ReportDetails.CountAsync();
        Assert.Equal(17, totalReports); // 3 from Sprint 2 migration + 14 EPIC 1 fixtures

        var resolvedCount = await db.ReportDetails.CountAsync(r => r.Status == "Resolved");
        Assert.Equal(12, resolvedCount);

        var r2 = await db.ReportDetails.FirstOrDefaultAsync(r => r.Description == Epic1DemoSeeder.Scenario2UnconfirmedReportDescription);
        Assert.NotNull(r2);
        Assert.Equal("Registered", r2!.Status);
        Assert.Equal(0, r2.Confirmations);
        Assert.Equal(0, r2.Denials);
        Assert.Equal(30, r2.HeatScore);

        var maxOpenHeat = await db.ReportDetails
            .Where(r => r.Status == "Registered" || r.Status == "InReview" || r.Status == "InProgress")
            .MaxAsync(r => r.HeatScore);
        Assert.True(maxOpenHeat <= 40);

        var citizen2 = await userRepo.GetByEmailWithInstitutionAsync(Epic1DemoSeeder.DemoCitizen2Email);
        var citizen2Score = await db.UserScores.FirstAsync(s => s.UserId == citizen2!.Id);
        Assert.Equal(88, citizen2Score.Xp);
        Assert.Equal(1, citizen2Score.Level);

        var health = await db.CityHealth.FirstOrDefaultAsync();
        Assert.NotNull(health);
        Assert.Equal(70, health!.CityHealth); // 12 / 17 = 70% Green (drops to 66% on R1 create, returns to 72% Green on R1 resolve)

        // Verify Health + Readiness endpoints and seeded credentials work via HTTP.
        var client = _factory.CreateClient();
        var healthResp = await client.GetAsync("/health");
        Assert.Equal(HttpStatusCode.OK, healthResp.StatusCode);

        var readyResp = await client.GetAsync("/health/ready");
        Assert.Equal(HttpStatusCode.OK, readyResp.StatusCode);

        var adminLogin = await client.PostAsJsonAsync(
            "/api/auth/login",
            new LoginRequest(Epic1DemoSeeder.AdminEmail, ephemeralAdminPass));
        Assert.Equal(HttpStatusCode.OK, adminLogin.StatusCode);

        var authLogin = await client.PostAsJsonAsync(
            "/api/auth/login",
            new LoginRequest(Epic1DemoSeeder.ApprovedAuthorityEmail, ephemeralDemoPass));
        Assert.Equal(HttpStatusCode.OK, authLogin.StatusCode);

        // Pending test authority must remain blocked until Admin reviews it on E12.
        var pendingLogin = await client.PostAsJsonAsync(
            "/api/auth/login",
            new LoginRequest(Epic1DemoSeeder.PendingInvalidAuthorityEmail, ephemeralDemoPass));
        Assert.Equal(HttpStatusCode.Forbidden, pendingLogin.StatusCode);
    }

    [SqlServerFact]
    public async Task Epic1CompleteLoop_AdminApprove_Report_Confirm_Prioritize_Resolve_XpAndCityHealth()
    {
        var client = _factory!.CreateClient();
        var ephemeralPass = $"Epic1_{Guid.NewGuid():N}"[..16] + "!";

        // 1. Set ephemeral admin password and log in as Admin.
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
            var passwordService = scope.ServiceProvider.GetRequiredService<IPasswordService>();
            await Epic1DemoSeeder.ApplyAdminPasswordOverrideAsync(db, passwordService, ephemeralPass, NullLogger.Instance);
        }

        var adminLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(Epic1DemoSeeder.AdminEmail, ephemeralPass));
        adminLogin.EnsureSuccessStatusCode();
        var adminToken = (await adminLogin.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        // 2. Register Citizen A, Citizen B, and a pending Authority.
        var citAResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest("Citizen", "Ana Popa", "ana.e1@test.ro", ephemeralPass));
        citAResp.EnsureSuccessStatusCode();
        var citAToken = (await citAResp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        var citBResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest("Citizen", "Dan Ionescu", "dan.e1@test.ro", ephemeralPass));
        citBResp.EnsureSuccessStatusCode();
        var citBToken = (await citBResp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        var authRegResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
            "Authority", "Elena Radu", "elena.e1@primarie.ro", ephemeralPass, "Primăria Demo EPIC 1", "99112233"));
        Assert.Equal(HttpStatusCode.Created, authRegResp.StatusCode);

        // Unapproved authority cannot log in before E12 approval.
        var blockedAuth = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest("elena.e1@primarie.ro", ephemeralPass));
        Assert.Equal(HttpStatusCode.Forbidden, blockedAuth.StatusCode);

        // 3. Admin approves Authority via E12 endpoint.
        var members = await GetJsonAsync<List<InstitutionMemberDto>>(client, "/api/admin/members?status=pending", adminToken);
        var pendingMember = Assert.Single(members, m => m.Email == "elena.e1@primarie.ro");
        var approveResp = await PutJsonAsync(client, $"/api/admin/members/{pendingMember.UserId}", adminToken, new ReviewMemberRequest(true));
        approveResp.EnsureSuccessStatusCode();

        var authLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest("elena.e1@primarie.ro", ephemeralPass));
        authLogin.EnsureSuccessStatusCode();
        var authToken = (await authLogin.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        // 4. Citizen A submits a critical report (+10 XP).
        var createResp = await PostJsonAsync(client, "/api/reports", citAToken, new CreateReportRequest(
            CategoryId: 1,
            Description: "Semafor avariat complet la intersecția centrală EPIC 1.",
            Severity: 5,
            Latitude: 44.460500m,
            Longitude: 26.110500m,
            PhotoPath: null,
            ForceCreate: false));
        Assert.Equal(HttpStatusCode.Created, createResp.StatusCode);
        var created = (await createResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Equal(10, created.CurrentXp);

        // 5. Citizen B confirms (+2 XP), Heat Score rises, duplicate & self-vote blocked (409).
        var confirmResp = await PostJsonAsync(client, $"/api/reports/{created.Report.Id}/votes", citBToken, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.OK, confirmResp.StatusCode);
        var confirmed = (await confirmResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Equal(2, confirmed.CurrentXp);
        Assert.True(confirmed.Report.HeatScore > created.Report.HeatScore);

        var dupVote = await PostJsonAsync(client, $"/api/reports/{created.Report.Id}/votes", citBToken, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.Conflict, dupVote.StatusCode);

        var selfVote = await PostJsonAsync(client, $"/api/reports/{created.Report.Id}/votes", citAToken, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.Conflict, selfVote.StatusCode);

        // 6. Authority sees report prioritized first by Heat Score desc and transitions to Resolved with notes.
        var healthBefore = await GetJsonAsync<CityHealthDto>(client, "/api/cityhealth", citAToken);
        var queue = await GetJsonAsync<PagedReportsDto>(client, "/api/authority/reports?sort=heat_desc&page=1&pageSize=10", authToken);
        Assert.Equal(created.Report.Id, queue.Items.First().Id);

        foreach (var (status, note) in new[]
                 {
                     ("InReview", "Echipa tehnică analizează avaria."),
                     ("InProgress", "Lucrările de remediere sunt în desfășurare."),
                     ("Resolved", "Semaforul a fost reparat și testat.")
                 })
        {
            var stepResp = await PutJsonAsync(client, $"/api/authority/reports/{created.Report.Id}/status", authToken, new UpdateReportStatusRequest(status, note));
            Assert.Equal(HttpStatusCode.OK, stepResp.StatusCode);
        }

        // 7. Citizen A receives +20 XP resolution bonus (10 + 20 = 30 XP), history is complete, and City Health rises.
        var citAProfile = await GetJsonAsync<CitizenProfileDto>(client, "/api/profile", citAToken);
        Assert.Equal(30, citAProfile.Xp);

        var details = await GetJsonAsync<ReportDetailsDto>(client, $"/api/reports/{created.Report.Id}", citAToken);
        Assert.Equal("Resolved", details.Status);
        Assert.Equal("Semaforul a fost reparat și testat.", details.LatestAuthorityNote);
        Assert.Equal(4, details.History.Count);

        var healthAfter = await GetJsonAsync<CityHealthDto>(client, "/api/cityhealth", citAToken);
        Assert.True(healthAfter.CityHealth > healthBefore.CityHealth);
    }

    private static async Task<T> GetJsonAsync<T>(HttpClient client, string url, string token)
    {
        using var req = new HttpRequestMessage(HttpMethod.Get, url);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        var resp = await client.SendAsync(req);
        resp.EnsureSuccessStatusCode();
        return (await resp.Content.ReadFromJsonAsync<T>(JsonOpts))!;
    }

    private static async Task<HttpResponseMessage> PostJsonAsync(HttpClient client, string url, string token, object payload)
    {
        using var req = new HttpRequestMessage(HttpMethod.Post, url) { Content = JsonContent.Create(payload) };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await client.SendAsync(req);
    }

    private static async Task<HttpResponseMessage> PutJsonAsync(HttpClient client, string url, string token, object payload)
    {
        using var req = new HttpRequestMessage(HttpMethod.Put, url) { Content = JsonContent.Create(payload) };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await client.SendAsync(req);
    }

    private static string ResolveBaseConnectionString()
    {
        var env = Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection");
        if (!string.IsNullOrWhiteSpace(env))
        {
            return env;
        }

        var config = new ConfigurationBuilder()
            .SetBasePath(AppContext.BaseDirectory)
            .AddJsonFile("appsettings.json", optional: true)
            .Build();

        return config.GetConnectionString("DefaultConnection")
            ?? throw new InvalidOperationException("ConnectionStrings:DefaultConnection is not configured.");
    }

    private static bool IsSqlServerReachable()
    {
        try
        {
            using var tcp = new System.Net.Sockets.TcpClient();
            var task = tcp.ConnectAsync("127.0.0.1", 1433);
            return task.Wait(TimeSpan.FromMilliseconds(500)) && tcp.Connected;
        }
        catch
        {
            return false;
        }
    }
}
