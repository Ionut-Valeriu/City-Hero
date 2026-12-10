using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using CityHero.Data;
using CityHero.DTOs;
using CityHero.DTOs.Auth;
using CityHero.DTOs.Profile;
using CityHero.DTOs.Reports;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace CityHero.Tests;

/// End-to-end Sprint 2 integration tests running against an isolated, freshly migrated SQL Server database.
public class Sprint2ReportsAndProfileE2ETests : IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        PropertyNameCaseInsensitive = true
    };

    private readonly string _testDbName = $"CityHeroDB_S2Test_{Guid.NewGuid():N}"[..28];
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
                builder.ConfigureAppConfiguration((_, config) =>
                {
                    config.AddInMemoryCollection(new Dictionary<string, string?>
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
            using var scope = _factory.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
            await db.Database.EnsureDeletedAsync();
            await _factory.DisposeAsync();
        }
    }

    [SqlServerFact]
    public async Task ReportingProximity_GdprAnonymity_ProfileXp_AndDailyCap_WorkEndToEnd()
    {
        Assert.NotNull(_factory);
        var client = _factory!.CreateClient();

        // 1. Register three citizens
        var c1 = await RegisterCitizenAsync(client, "Elena Reporter", "elena.s2@test.local");
        var c2 = await RegisterCitizenAsync(client, "Mihai Vecin", "mihai.s2@test.local");
        var c3 = await RegisterCitizenAsync(client, "Andrei Cap", "andrei.s2@test.local");

        // 2. Fetch categories
        var categories = await SendAuthenticatedAsync<List<CategoryDto>>(client, HttpMethod.Get, "/api/categories", c1.Token!);
        Assert.True(categories.Count >= 13);
        var catId = categories[0].Id;

        // 3. Citizen 1 creates a report -> 201 Created, +10 XP
        var createResp = await PostJsonAuthenticatedAsync(client, "/api/reports", c1.Token!, new CreateReportRequest(
            catId,
            "Groapă foarte adâncă pe bulevardul central",
            4,
            44.430000m,
            26.100000m));
        Assert.Equal(HttpStatusCode.Created, createResp.StatusCode);
        var createdBody = await createResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts);
        Assert.Equal("Created", createdBody!.Outcome);
        Assert.Equal(10, createdBody.CurrentXp);
        Assert.Equal(1, createdBody.CurrentLevel);
        var report1Id = createdBody.Report.Id;

        // 4. GET /api/reports enforces GDPR anonymity, accent-insensitive search ("adanca" -> "adâncă"), and UTC timestamps ("Z")
        using (var listReq = new HttpRequestMessage(HttpMethod.Get, $"/api/reports?search=adanca&categoryId={catId}&hideResolved=true"))
        {
            listReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", c2.Token);
            var listResp = await client.SendAsync(listReq);
            Assert.Equal(HttpStatusCode.OK, listResp.StatusCode);
            var rawJson = await listResp.Content.ReadAsStringAsync();

            Assert.Contains("Groapă foarte adâncă", rawJson);
            Assert.DoesNotContain("Elena Reporter", rawJson, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("elena.s2@test.local", rawJson, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("authorId", rawJson, StringComparison.OrdinalIgnoreCase);

            var parsedList = JsonSerializer.Deserialize<List<ReportDto>>(rawJson, JsonOpts);
            Assert.NotNull(parsedList);
            Assert.Contains(parsedList!, r => r.Id == report1Id);
            Assert.All(parsedList!, r => Assert.Equal(DateTimeKind.Utc, r.CreatedAt.Kind));
        }

        // 5. Citizen 2 submits within <10m (~5.5m) -> 200 OK AutoConfirmed (+2 XP)
        var autoConfirmResp = await PostJsonAuthenticatedAsync(client, "/api/reports", c2.Token!, new CreateReportRequest(
            catId,
            "Aceeași groapă periculoasă de pe bulevard",
            4,
            44.430050m,
            26.100000m));
        Assert.Equal(HttpStatusCode.OK, autoConfirmResp.StatusCode);
        var autoBody = await autoConfirmResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts);
        Assert.Equal("AutoConfirmed", autoBody!.Outcome);
        Assert.Equal(report1Id, autoBody.Report.Id);
        Assert.Equal(1, autoBody.Report.Confirmations);
        Assert.Equal(2, autoBody.CurrentXp);

        // 6. Citizen 2 submits between 10m and 50m (~25m) -> 409 NEARBY_DUPLICATE_WARNING
        var warnResp = await PostJsonAuthenticatedAsync(client, "/api/reports", c2.Token!, new CreateReportRequest(
            catId,
            "Altă groapă pe aceeași stradă la 25m",
            3,
            44.430225m,
            26.100000m,
            ForceCreate: false));
        Assert.Equal(HttpStatusCode.Conflict, warnResp.StatusCode);
        var warnBody = await warnResp.Content.ReadFromJsonAsync<DuplicateWarningResponse>(JsonOpts);
        Assert.Equal("NEARBY_DUPLICATE_WARNING", warnBody!.Code);
        Assert.Equal(report1Id, warnBody.NearbyReport.Report.Id);
        Assert.InRange(warnBody.NearbyReport.DistanceMeters, 10.0, 50.0);

        // 7. Citizen 2 chooses "Nu, este altă problemă" (ForceCreate: true) -> 201 Created (+10 XP -> total 12 XP)
        var forcedResp = await PostJsonAuthenticatedAsync(client, "/api/reports", c2.Token!, new CreateReportRequest(
            catId,
            "Altă groapă pe aceeași stradă la 25m",
            3,
            44.430225m,
            26.100000m,
            ForceCreate: true));
        Assert.Equal(HttpStatusCode.Created, forcedResp.StatusCode);
        var forcedBody = await forcedResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts);
        Assert.Equal("Created", forcedBody!.Outcome);
        Assert.Equal(12, forcedBody.CurrentXp);
        var report2Id = forcedBody.Report.Id;

        // 8. Citizen 1 confirms report 2 via E6 confirm endpoint -> 200 OK (+2 XP -> total 12 XP)
        var confirmResp = await PostJsonAuthenticatedAsync(client, $"/api/reports/{report2Id}/confirm", c1.Token!, new { });
        Assert.Equal(HttpStatusCode.OK, confirmResp.StatusCode);
        var confirmBody = await confirmResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts);
        Assert.Equal("Confirmed", confirmBody!.Outcome);
        Assert.Equal(12, confirmBody.CurrentXp);

        // 9. GET /api/profile returns Citizen 1's XP, Level, and My Reports
        var profile = await SendAuthenticatedAsync<CitizenProfileDto>(client, HttpMethod.Get, "/api/profile", c1.Token!);
        Assert.Equal(12, profile.Xp);
        Assert.Equal(1, profile.Level);
        Assert.Equal(100, profile.NextLevelXp);
        Assert.Equal(1, profile.CreatedReportsCount);
        Assert.Equal(1, profile.VotesCount);
        Assert.Single(profile.MyReports);
        Assert.Equal(report1Id, profile.MyReports[0].Id);

        // 10. 5-reports/day limit enforced by SQL trigger 50019 -> 6th report fails with Romanian message
        for (var i = 0; i < 5; i++)
        {
            var r = await PostJsonAuthenticatedAsync(client, "/api/reports", c3.Token!, new CreateReportRequest(
                catId,
                $"Sesizare zilnică validă numărul {i + 1}",
                2,
                44.500000m + (i * 0.01m),
                26.200000m));
            Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        }

        var sixthResp = await PostJsonAuthenticatedAsync(client, "/api/reports", c3.Token!, new CreateReportRequest(
            catId,
            "A șasea sesizare trimisă în aceeași zi",
            2,
            44.580000m,
            26.200000m));
        Assert.Equal(HttpStatusCode.BadRequest, sixthResp.StatusCode);
        var sixthErr = await sixthResp.Content.ReadFromJsonAsync<ApiErrorResponse>(JsonOpts);
        Assert.Equal("BUSINESS_RULE_VIOLATION", sixthErr!.Code);
        Assert.Contains("5 sesizări pe zi", sixthErr.Message);
    }

    private static async Task<AuthResponse> RegisterCitizenAsync(HttpClient client, string fullName, string email)
    {
        var resp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
            "Citizen", fullName, email, "Password123!"));
        resp.EnsureSuccessStatusCode();
        return (await resp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!;
    }

    private static async Task<T> SendAuthenticatedAsync<T>(HttpClient client, HttpMethod method, string url, string token)
    {
        using var req = new HttpRequestMessage(method, url);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        var resp = await client.SendAsync(req);
        resp.EnsureSuccessStatusCode();
        return (await resp.Content.ReadFromJsonAsync<T>(JsonOpts))!;
    }

    private static async Task<HttpResponseMessage> PostJsonAuthenticatedAsync(
        HttpClient client, string url, string token, object payload)
    {
        using var req = new HttpRequestMessage(HttpMethod.Post, url)
        {
            Content = JsonContent.Create(payload)
        };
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
