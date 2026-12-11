using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using CityHero.Data;
using CityHero.DTOs.Authority;
using CityHero.DTOs.Auth;
using CityHero.DTOs.CityHealth;
using CityHero.DTOs.Profile;
using CityHero.DTOs.Reports;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace CityHero.Tests;

public class Sprint3ApiEndToEndTests : IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        PropertyNameCaseInsensitive = true
    };

    private readonly string _testDbName = $"CityHeroDB_S3Test_{Guid.NewGuid():N}"[..28];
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
    public async Task Voting_AuthorityLifecycle_HeatScoreQueue_History_AndCityHealth_WorkEndToEnd()
    {
        Assert.NotNull(_factory);
        var client = _factory!.CreateClient();

        // 1. Register Citizen A, Citizen B, and Authority (then approve Authority in DB)
        var citizenA = await RegisterCitizenAsync(client, "Elena Autor", "elena.s3@test.local");
        var citizenB = await RegisterCitizenAsync(client, "Dan Votant", "dan.s3@test.local");
        var authorityToken = await RegisterAndApproveAuthorityAsync(client, "Primăria Sector 2", "11223344");

        // 2. Citizen A submits two reports: low severity (2) and high severity (5)
        var categories = await GetJsonAsync<List<CategoryDto>>(client, "/api/categories", citizenA.Token!);
        var catId = categories.First().Id;

        var lowResp = await PostJsonAsync(client, "/api/reports", citizenA.Token!, new CreateReportRequest(
            catId, "Coș de gunoi ușor deteriorat pe strada secundară.", 2, 44.440000m, 26.110000m));
        Assert.Equal(HttpStatusCode.Created, lowResp.StatusCode);
        var lowReport = (await lowResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!.Report;

        var highResp = await PostJsonAsync(client, "/api/reports", citizenA.Token!, new CreateReportRequest(
            catId, "Groapă periculoasă de dimensiuni mari pe bulevard principal.", 5, 44.445000m, 26.115000m));
        Assert.Equal(HttpStatusCode.Created, highResp.StatusCode);
        var highReport = (await highResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!.Report;

        // 3. Citizen B votes Confirm on highReport (+5 Heat, +2 XP) and Deny on lowReport (-5 Heat, +2 XP)
        var confirmResp = await PostJsonAsync(client, $"/api/reports/{highReport.Id}/votes", citizenB.Token!, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.OK, confirmResp.StatusCode);
        var confirmBody = await confirmResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts);
        Assert.NotNull(confirmBody);
        Assert.Equal("Confirmed", confirmBody!.Outcome);
        Assert.Equal(1, confirmBody.Report.Confirmations);
        Assert.Equal(55, confirmBody.Report.HeatScore);
        Assert.Equal(2, confirmBody.CurrentXp);

        var denyResp = await PostJsonAsync(client, $"/api/reports/{lowReport.Id}/votes", citizenB.Token!, new VoteReportRequest("Deny"));
        Assert.Equal(HttpStatusCode.OK, denyResp.StatusCode);
        var denyBody = await denyResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts);
        Assert.Equal("Denied", denyBody!.Outcome);
        Assert.Equal(1, denyBody.Report.Denials);
        Assert.Equal(15, denyBody.Report.HeatScore);
        Assert.Equal(4, denyBody.CurrentXp);

        // Self-vote and duplicate vote -> 409 Conflict
        var selfVoteResp = await PostJsonAsync(client, $"/api/reports/{highReport.Id}/votes", citizenA.Token!, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.Conflict, selfVoteResp.StatusCode);

        var dupVoteResp = await PostJsonAsync(client, $"/api/reports/{highReport.Id}/votes", citizenB.Token!, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.Conflict, dupVoteResp.StatusCode);

        // Citizen cannot call Authority endpoint -> 403 Forbidden
        var citizenStatusResp = await PutJsonAsync(client, $"/api/authority/reports/{highReport.Id}/status", citizenA.Token!,
            new UpdateReportStatusRequest("InReview", "Încercare neautorizată"));
        Assert.Equal(HttpStatusCode.Forbidden, citizenStatusResp.StatusCode);

        // 4. Authority fetches paginated queue sorted by HeatScore desc -> highReport (55) must come first
        var queue = await GetJsonAsync<PagedReportsDto>(client, "/api/authority/reports?page=1&pageSize=10", authorityToken);
        Assert.True(queue.TotalCount >= 2);
        Assert.Equal(highReport.Id, queue.Items.First().Id);
        Assert.True(queue.Items.First().HeatScore >= queue.Items.Last().HeatScore);

        // GET /api/reports?sort=heat_desc&page=1&pageSize=2 returns X-Total-Count header
        using (var pagedReq = new HttpRequestMessage(HttpMethod.Get, "/api/reports?sort=heat_desc&page=1&pageSize=2"))
        {
            pagedReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", authorityToken);
            var pagedResp = await client.SendAsync(pagedReq);
            Assert.Equal(HttpStatusCode.OK, pagedResp.StatusCode);
            Assert.True(pagedResp.Headers.TryGetValues("X-Total-Count", out var totalValues));
            Assert.True(int.Parse(totalValues.First()) >= 2);
        }

        // 5. Authority status lifecycle: empty note (400), illegal jump (400), then InReview -> InProgress -> Resolved
        var emptyNoteResp = await PutJsonAsync(client, $"/api/authority/reports/{highReport.Id}/status", authorityToken,
            new UpdateReportStatusRequest("InReview", ""));
        Assert.Equal(HttpStatusCode.BadRequest, emptyNoteResp.StatusCode);

        var jumpResp = await PutJsonAsync(client, $"/api/authority/reports/{highReport.Id}/status", authorityToken,
            new UpdateReportStatusRequest("Resolved", "Sărit peste pași"));
        Assert.Equal(HttpStatusCode.BadRequest, jumpResp.StatusCode);

        var baselineHealth = await GetJsonAsync<CityHealthDto>(client, "/api/cityhealth", citizenA.Token!);
        Assert.InRange(baselineHealth.CityHealth, 0, 100);

        var s1 = await PutJsonAsync(client, $"/api/authority/reports/{highReport.Id}/status", authorityToken,
            new UpdateReportStatusRequest("InReview", "Sesizare preluată de echipa de teren."));
        Assert.Equal(HttpStatusCode.OK, s1.StatusCode);

        var s2 = await PutJsonAsync(client, $"/api/authority/reports/{highReport.Id}/status", authorityToken,
            new UpdateReportStatusRequest("InProgress", "Lucrările de asfaltare au început."));
        Assert.Equal(HttpStatusCode.OK, s2.StatusCode);

        var s3 = await PutJsonAsync(client, $"/api/authority/reports/{highReport.Id}/status", authorityToken,
            new UpdateReportStatusRequest("Resolved", "Groapa a fost asfaltată complet."));
        Assert.Equal(HttpStatusCode.OK, s3.StatusCode);

        // 6. Verify GET /api/reports/{id} returns full chronological history, authority note & caller vote state (GDPR anonymous)
        var detailsForVoter = await GetJsonAsync<ReportDetailsDto>(client, $"/api/reports/{highReport.Id}", citizenB.Token!);
        Assert.Equal("Resolved", detailsForVoter.Status);
        Assert.Equal("Confirm", detailsForVoter.CurrentUserVote);
        Assert.False(detailsForVoter.IsOwnReport);
        Assert.Equal("Groapa a fost asfaltată complet.", detailsForVoter.LatestAuthorityNote);
        Assert.Equal(["Registered", "InReview", "InProgress", "Resolved"], detailsForVoter.History.Select(h => h.Status).ToList());
        Assert.Equal("Primăria Sector 2", detailsForVoter.History.Last().InstitutionName);

        var detailsForAuthor = await GetJsonAsync<ReportDetailsDto>(client, $"/api/reports/{highReport.Id}", citizenA.Token!);
        Assert.True(detailsForAuthor.IsOwnReport);

        // 7. Author received +20 XP resolution bonus (2 created = 20 + 1 resolved = 20 => 40 XP)
        var profileA = await GetJsonAsync<CitizenProfileDto>(client, "/api/profile", citizenA.Token!);
        Assert.Equal(2, profileA.CreatedReportsCount);
        Assert.Equal(1, profileA.ResolvedReportsCount);
        Assert.Equal(40, profileA.Xp);

        // 8. City Health increased after resolving the report
        var updatedHealth = await GetJsonAsync<CityHealthDto>(client, "/api/cityhealth", citizenA.Token!);
        Assert.True(updatedHealth.CityHealth > baselineHealth.CityHealth);
        Assert.Contains(updatedHealth.Tier, new[] { "Degraded", "Renovation", "Green" });
    }

    private async Task<string> RegisterAndApproveAuthorityAsync(HttpClient client, string institutionName, string cif)
    {
        var email = $"auth.{Guid.NewGuid():N}@primaria.ro";
        const string password = "Password123!";
        var regResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
            "Authority", "Inspector Teren", email, password, institutionName, cif));
        Assert.Equal(HttpStatusCode.Created, regResp.StatusCode);
        var regBody = (await regResp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!;

        using (var scope = _factory!.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
            var member = await db.InstitutionMembers.SingleAsync(m => m.UserId == regBody.User.Id);
            member.ApprovedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
        }

        var loginResp = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(email, password));
        Assert.Equal(HttpStatusCode.OK, loginResp.StatusCode);
        var loginBody = (await loginResp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!;
        return loginBody.Token!;
    }

    private static async Task<AuthResponse> RegisterCitizenAsync(HttpClient client, string fullName, string email)
    {
        var resp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
            "Citizen", fullName, email, "Password123!"));
        resp.EnsureSuccessStatusCode();
        return (await resp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!;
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
