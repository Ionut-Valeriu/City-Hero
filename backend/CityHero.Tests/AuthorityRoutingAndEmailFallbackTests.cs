using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using CityHero.Data;
using CityHero.Data.Entities;
using CityHero.DTOs.Admin;
using CityHero.DTOs.Auth;
using CityHero.DTOs.Reports;
using CityHero.DTOs.Zones;
using CityHero.Services;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging.Abstractions;

namespace CityHero.Tests;

public class GeoZoneResolverUnitTests
{
    private static readonly List<CoverageZone> BucharestZones =
    [
        new() { Id = 1, Code = "BUC_ALL", Name = "București — Tot orașul", City = "București", IsCityWide = true, PolygonJson = BucharestCoverageData.CityWidePolygonJson },
        new() { Id = 2, Code = "BUC_S1", Name = "Sector 1", City = "București", IsCityWide = false, PolygonJson = BucharestCoverageData.Sector1PolygonJson },
        new() { Id = 3, Code = "BUC_S2", Name = "Sector 2", City = "București", IsCityWide = false, PolygonJson = BucharestCoverageData.Sector2PolygonJson },
        new() { Id = 4, Code = "BUC_S3", Name = "Sector 3", City = "București", IsCityWide = false, PolygonJson = BucharestCoverageData.Sector3PolygonJson },
        new() { Id = 5, Code = "BUC_S4", Name = "Sector 4", City = "București", IsCityWide = false, PolygonJson = BucharestCoverageData.Sector4PolygonJson },
        new() { Id = 6, Code = "BUC_S5", Name = "Sector 5", City = "București", IsCityWide = false, PolygonJson = BucharestCoverageData.Sector5PolygonJson },
        new() { Id = 7, Code = "BUC_S6", Name = "Sector 6", City = "București", IsCityWide = false, PolygonJson = BucharestCoverageData.Sector6PolygonJson }
    ];

    [Theory]
    [InlineData(44.4521, 26.0862, "BUC_S1")] // Piața Victoriei
    [InlineData(44.4712, 26.0827, "BUC_S1")] // Parcul Herăstrău
    [InlineData(44.5050, 26.0850, "BUC_S1")] // Băneasa
    [InlineData(44.4494, 26.1243, "BUC_S2")] // Piața Obor
    [InlineData(44.4461, 26.1069, "BUC_S2")] // Bd. Dacia
    [InlineData(44.4680, 26.1480, "BUC_S2")] // Colentina
    [InlineData(44.4262, 26.1318, "BUC_S3")] // Bd. Decebal
    [InlineData(44.4226, 26.1538, "BUC_S3")] // Parcul Titan
    [InlineData(44.4139, 26.1058, "BUC_S4")] // Tineretului
    [InlineData(44.4158, 26.0964, "BUC_S4")] // Parcul Carol
    [InlineData(44.3820, 26.1250, "BUC_S4")] // Berceni
    [InlineData(44.4328, 26.0912, "BUC_S5")] // Podul Izvor
    [InlineData(44.4050, 26.0650, "BUC_S5")] // Rahova
    [InlineData(44.4342, 26.0385, "BUC_S6")] // Bd. Iuliu Maniu
    [InlineData(44.4210, 26.0350, "BUC_S6")] // Drumul Taberei
    [InlineData(44.4520, 26.0480, "BUC_S6")] // Crângași
    public void ResolveZone_MapsBucharestLandmarksToExactSector(double lat, double lon, string expectedCode)
    {
        var zone = GeoZoneResolver.ResolveZone(BucharestZones, (decimal)lat, (decimal)lon);
        Assert.NotNull(zone);
        Assert.Equal(expectedCode, zone!.Code);
    }

    [Theory]
    [InlineData(44.5020, 25.9830)] // Chitila (Ilfov)
    [InlineData(44.5500, 26.0700)] // Otopeni (Ilfov)
    [InlineData(44.4920, 26.1850)] // Voluntari (Ilfov)
    [InlineData(44.4510, 26.2050)] // Pantelimon (Ilfov)
    [InlineData(44.3800, 26.1700)] // Popești-Leordeni (Ilfov)
    [InlineData(44.3500, 26.0300)] // Măgurele (Ilfov)
    [InlineData(44.3750, 25.9800)] // Bragadiru (Ilfov)
    [InlineData(45.2692, 27.9575)] // Brăila
    public void ResolveZone_OutsideBucharest_ReturnsNull(double lat, double lon)
    {
        var zone = GeoZoneResolver.ResolveZone(BucharestZones, (decimal)lat, (decimal)lon);
        Assert.Null(zone);
    }
}

public class AuthorityRoutingAndEmailFallbackTests : IAsyncLifetime
{
    private sealed class CapturingEmailSender : IEmailSender
    {
        public List<(string To, string Subject, string HtmlBody)> Sent { get; } = [];

        public Task<EmailSendResult> SendAsync(string toEmail, string subject, string htmlBody, CancellationToken ct = default)
        {
            Sent.Add((toEmail, subject, htmlBody));
            return Task.FromResult(new EmailSendResult("Sent"));
        }
    }

    private static readonly JsonSerializerOptions JsonOpts = new() { PropertyNameCaseInsensitive = true };

    private readonly string _testDbName = $"CityHeroDB_Rt_{Guid.NewGuid():N}"[..28];
    private readonly CapturingEmailSender _emailSender = new();
    private WebApplicationFactory<Program>? _factory;
    private string? _testConnectionString;

    public async Task InitializeAsync()
    {
        if (!IsSqlServerReachable()) return;

        var baseConn = ResolveBaseConnectionString();
        var csb = new SqlConnectionStringBuilder(baseConn) { InitialCatalog = _testDbName };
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
                builder.ConfigureServices(services =>
                {
                    services.RemoveAll<IEmailSender>();
                    services.AddSingleton<IEmailSender>(_emailSender);
                });
            });

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
        await db.Database.MigrateAsync();
    }

    public async Task DisposeAsync()
    {
        if (_factory is not null) await _factory.DisposeAsync();
        if (_testConnectionString is null) return;

        var masterCsb = new SqlConnectionStringBuilder(_testConnectionString) { InitialCatalog = "master" };
        await using var conn = new SqlConnection(masterCsb.ConnectionString);
        await conn.OpenAsync();
        await using var cmd = new SqlCommand(
            $"""
             IF DB_ID(N'{_testDbName}') IS NOT NULL
             BEGIN
                 ALTER DATABASE [{_testDbName}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
                 DROP DATABASE [{_testDbName}];
             END
             """, conn);
        await cmd.ExecuteNonQueryAsync();
    }

    [SqlServerFact]
    public async Task CoverageRouting_FiltersAuthorityQueue_AndDispatchesFallbackEmailWhenUncovered()
    {
        var client = _factory!.CreateClient();
        var pass = $"Route_{Guid.NewGuid():N}"[..16] + "!";

        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
            var pwd = scope.ServiceProvider.GetRequiredService<IPasswordService>();
            await Epic1DemoSeeder.ApplyAdminPasswordOverrideAsync(db, pwd, pass, NullLogger.Instance);
        }

        // Login Admin & Register Citizen + Sector 3 Authority
        var adminTok = (await (await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(Epic1DemoSeeder.AdminEmail, pass)))
            .Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        var citTok = (await (await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest("Citizen", "Vlad Test", "vlad.rt@test.ro", pass)))
            .Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        // Fetch zones and categories unauthenticated (as used by the E2 Authority registration form)
        var zones = (await client.GetFromJsonAsync<List<CoverageZoneDto>>("/api/zones", JsonOpts))!;
        Assert.Equal(7, zones.Count);
        var sector3 = Assert.Single(zones, z => z.Code == "BUC_S3");

        var cats = (await client.GetFromJsonAsync<List<CategoryDto>>("/api/categories", JsonOpts))!;
        var roadsCat = Assert.Single(cats, c => c.Name.Contains("Străzi"));

        // Authority registers proposing Sector 3 + Roads (pending Admin confirmation)
        var regAuthResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
            "Authority", "Director S3", "s3.rt@primarie3.ro", pass, "Primăria Sectorului 3", "4420465",
            [sector3.Id], [roadsCat.Id]));
        Assert.Equal(HttpStatusCode.Created, regAuthResp.StatusCode);

        // Before approval, Admin sees the proposed coverage, but routing ignores the unapproved account
        var pending = await GetJsonAsync<List<InstitutionMemberDto>>(client, "/api/admin/members?status=pending", adminTok);
        var s3Member = Assert.Single(pending, m => m.Email == "s3.rt@primarie3.ro");
        Assert.NotNull(s3Member.ZoneIds);
        Assert.NotNull(s3Member.CategoryIds);
        Assert.Contains(sector3.Id, s3Member.ZoneIds!);
        Assert.Contains(roadsCat.Id, s3Member.CategoryIds!);

        var previewBeforeApprove = await GetJsonAsync<ReportRoutingPreviewDto>(
            client, $"/api/zones/resolve?lat=44.4262&lon=26.1318&categoryId={roadsCat.Id}", citTok);
        Assert.False(previewBeforeApprove.HasRegisteredAuthority);

        // Admin approves confirming the proposed coverage as-is
        var approveResp = await PutJsonAsync(
            client,
            $"/api/admin/members/{s3Member.UserId}",
            adminTok,
            new ReviewMemberRequest(true));
        approveResp.EnsureSuccessStatusCode();

        var s3Tok = (await (await client.PostAsJsonAsync("/api/auth/login", new LoginRequest("s3.rt@primarie3.ro", pass)))
            .Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        // Preview routing: Sector 3 + Roads -> Active Authority; Sector 6 + Roads -> Fallback Email
        var previewS3 = await GetJsonAsync<ReportRoutingPreviewDto>(
            client, $"/api/zones/resolve?lat=44.4262&lon=26.1318&categoryId={roadsCat.Id}", citTok);
        Assert.True(previewS3.HasRegisteredAuthority);
        Assert.Equal("Sector 3", previewS3.ZoneName);
        Assert.Equal("Primăria Sectorului 3", previewS3.AssignedInstitutionName);

        var previewS6 = await GetJsonAsync<ReportRoutingPreviewDto>(
            client, $"/api/zones/resolve?lat=44.4342&lon=26.0385&categoryId={roadsCat.Id}", citTok);
        Assert.False(previewS6.HasRegisteredAuthority);
        Assert.Equal("Sector 6", previewS6.ZoneName);
        Assert.Equal("sesizari@primarie6.ro", previewS6.FallbackEmail);

        // Outside Bucharest (Brăila) -> must NOT route to PMB or send Bucharest fallback email
        var previewOutside = await GetJsonAsync<ReportRoutingPreviewDto>(
            client, $"/api/zones/resolve?lat=45.2692&lon=27.9575&categoryId={roadsCat.Id}", citTok);
        Assert.Null(previewOutside.ZoneName);
        Assert.False(previewOutside.HasRegisteredAuthority);
        Assert.Null(previewOutside.FallbackEmail);

        // Create report in Sector 3 (covered by S3 Authority -> NO fallback email)
        var rS3Resp = await PostJsonAsync(client, "/api/reports", citTok, new CreateReportRequest(
            roadsCat.Id, "Groapă mare pe Bulevardul Decebal Sector 3.", 4, 44.426200m, 26.131800m, null, false));
        Assert.Equal(HttpStatusCode.Created, rS3Resp.StatusCode);
        var rS3 = (await rS3Resp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Empty(_emailSender.Sent);

        // Create report in Sector 6 (uncovered -> automatic fallback email to Primăria Sector 6!)
        var rS6Resp = await PostJsonAsync(client, "/api/reports", citTok, new CreateReportRequest(
            roadsCat.Id, "Trotuar avariat pe Bulevardul Iuliu Maniu Sector 6.", 4, 44.434200m, 26.038500m, null, false));
        Assert.Equal(HttpStatusCode.Created, rS6Resp.StatusCode);
        var rS6 = (await rS6Resp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;

        var sentEmail = Assert.Single(_emailSender.Sent);
        Assert.Equal("sesizari@primarie6.ro", sentEmail.To);
        Assert.Contains("Sector 6", sentEmail.Subject);
        Assert.DoesNotContain("vlad.rt@test.ro", sentEmail.HtmlBody); // GDPR anonymous!

        // Verify details endpoint includes emailDispatch metadata
        var rS6Details = await GetJsonAsync<ReportDetailsDto>(client, $"/api/reports/{rS6.Report.Id}", citTok);
        Assert.NotNull(rS6Details.EmailDispatch);
        Assert.Equal("sesizari@primarie6.ro", rS6Details.EmailDispatch!.RecipientEmail);
        Assert.Equal("Sent", rS6Details.EmailDispatch.Status);

        // Authority queue scope=assigned shows ONLY Sector 3 Roads report; scope=all shows Sector 6 too
        var assignedQueue = await GetJsonAsync<PagedReportsDto>(client, "/api/authority/reports?scope=assigned", s3Tok);
        Assert.Contains(assignedQueue.Items, r => r.Id == rS3.Report.Id);
        Assert.DoesNotContain(assignedQueue.Items, r => r.Id == rS6.Report.Id);

        var allQueue = await GetJsonAsync<PagedReportsDto>(client, "/api/authority/reports?scope=all", s3Tok);
        Assert.Contains(allQueue.Items, r => r.Id == rS3.Report.Id);
        Assert.Contains(allQueue.Items, r => r.Id == rS6.Report.Id);

        // Admin CRUD on /api/admin/external-contacts (and Citizen RBAC 403 check)
        var forbiddenResp = await PostJsonAsync(client, "/api/admin/external-contacts", citTok,
            new UpsertExternalContactRequest(sector3.Id, null, "Test", "test@test.ro"));
        Assert.Equal(HttpStatusCode.Forbidden, forbiddenResp.StatusCode);

        var contacts = await GetJsonAsync<List<ExternalAuthorityContactDto>>(client, "/api/admin/external-contacts", adminTok);
        var s6Contact = Assert.Single(contacts, c => c.Email == "sesizari@primarie6.ro");

        // Admin updates Sector 6 email contact -> immediately reflected in /api/zones/resolve
        var updateContactResp = await PutJsonAsync(client, $"/api/admin/external-contacts/{s6Contact.Id}", adminTok,
            new UpsertExternalContactRequest(s6Contact.ZoneId, null, "Primăria Sectorului 6 (Actualizat)", "nou@primarie6.ro"));
        Assert.Equal(HttpStatusCode.OK, updateContactResp.StatusCode);

        var previewUpdatedS6 = await GetJsonAsync<ReportRoutingPreviewDto>(
            client, $"/api/zones/resolve?lat=44.4342&lon=26.0385&categoryId={roadsCat.Id}", citTok);
        Assert.Equal("nou@primarie6.ro", previewUpdatedS6.FallbackEmail);

        // Admin creates a category-specific Sector 6 contact and then deletes it
        var createContactResp = await PostJsonAsync(client, "/api/admin/external-contacts", adminTok,
            new UpsertExternalContactRequest(s6Contact.ZoneId, roadsCat.Id, "ADPDU Sector 6", "drumuri@adpdu6.ro"));
        Assert.Equal(HttpStatusCode.Created, createContactResp.StatusCode);
        var createdContact = (await createContactResp.Content.ReadFromJsonAsync<ExternalAuthorityContactDto>(JsonOpts))!;

        var previewSpecific = await GetJsonAsync<ReportRoutingPreviewDto>(
            client, $"/api/zones/resolve?lat=44.4342&lon=26.0385&categoryId={roadsCat.Id}", citTok);
        Assert.Equal("drumuri@adpdu6.ro", previewSpecific.FallbackEmail);

        using var delReq = new HttpRequestMessage(HttpMethod.Delete, $"/api/admin/external-contacts/{createdContact.Id}");
        delReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", adminTok);
        var delResp = await client.SendAsync(delReq);
        Assert.Equal(HttpStatusCode.NoContent, delResp.StatusCode);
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
        if (!string.IsNullOrWhiteSpace(env)) return env;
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
        catch { return false; }
    }
}
