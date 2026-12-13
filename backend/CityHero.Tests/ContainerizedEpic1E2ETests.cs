using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using CityHero.DTOs.Admin;
using CityHero.DTOs.Auth;
using CityHero.DTOs.Authority;
using CityHero.DTOs.CityHealth;
using CityHero.DTOs.Profile;
using CityHero.DTOs.Reports;

namespace CityHero.Tests;

public sealed class ContainerizedEpic1FactAttribute : FactAttribute
{
    public ContainerizedEpic1FactAttribute()
    {
        var baseUrl = Environment.GetEnvironmentVariable("CITYHERO_BASE_URL");
        if (string.IsNullOrWhiteSpace(baseUrl))
        {
            Skip = "Set CITYHERO_BASE_URL (e.g. http://localhost:8080) and ADMIN_SEED_PASSWORD to run live containerized EPIC 1 E2E tests.";
        }
    }
}

public class ContainerizedEpic1E2ETests
{
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        PropertyNameCaseInsensitive = true
    };

    // Minimal valid 1x1 PNG (68 bytes) for live photo upload & retrieval check.
    private static readonly byte[] TinyPng = Convert.FromBase64String(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=");

    [ContainerizedEpic1Fact]
    public async Task LiveContainerStack_ExecutesCompleteEpic1WorkflowEndToEnd()
    {
        var baseUrl = Environment.GetEnvironmentVariable("CITYHERO_BASE_URL")!.TrimEnd('/');
        var adminEmail = Environment.GetEnvironmentVariable("CITYHERO_ADMIN_EMAIL") ?? "admin@cityhero.ro";
        var adminPassword = Environment.GetEnvironmentVariable("ADMIN_SEED_PASSWORD")
            ?? Environment.GetEnvironmentVariable("CITYHERO_ADMIN_PASSWORD");

        Assert.False(
            string.IsNullOrWhiteSpace(adminPassword),
            "ADMIN_SEED_PASSWORD (or CITYHERO_ADMIN_PASSWORD) must be set when running live containerized E2E tests.");

        var skipSpaCheck = string.Equals(
            Environment.GetEnvironmentVariable("CITYHERO_SKIP_SPA_CHECK"),
            "true",
            StringComparison.OrdinalIgnoreCase);

        using var client = new HttpClient
        {
            BaseAddress = new Uri(baseUrl),
            Timeout = TimeSpan.FromSeconds(20)
        };

        var runId = $"{DateTimeOffset.UtcNow.ToUnixTimeSeconds()}{Convert.ToHexString(RandomNumberGenerator.GetBytes(3)).ToLowerInvariant()}";
        var ephemeralPass = $"E2e_{Convert.ToHexString(RandomNumberGenerator.GetBytes(6))}!1";
        var cif = RandomNumberGenerator.GetInt32(10_000_000, 99_999_999).ToString();

        var latOffset = (RandomNumberGenerator.GetInt32(-200, 200)) * 0.0001m;
        var lonOffset = (RandomNumberGenerator.GetInt32(-200, 200)) * 0.0001m;
        var baseLat = Math.Round(44.450000m + latOffset, 6);
        var baseLon = Math.Round(26.120000m + lonOffset, 6);

        // 1. Health & Readiness
        var healthResp = await client.GetAsync("/health");
        Assert.Equal(HttpStatusCode.OK, healthResp.StatusCode);

        var readyResp = await client.GetAsync("/health/ready");
        Assert.Equal(HttpStatusCode.OK, readyResp.StatusCode);
        var readyBody = await readyResp.Content.ReadAsStringAsync();
        Assert.Contains("connected", readyBody, StringComparison.OrdinalIgnoreCase);

        // 2. Flutter Web SPA serving & /api/* JSON 404 isolation
        if (!skipSpaCheck)
        {
            var rootResp = await client.GetAsync("/");
            Assert.Equal(HttpStatusCode.OK, rootResp.StatusCode);
            var rootHtml = await rootResp.Content.ReadAsStringAsync();
            Assert.Contains("<html", rootHtml, StringComparison.OrdinalIgnoreCase);

            var spaFallbackResp = await client.GetAsync("/login");
            Assert.Equal(HttpStatusCode.OK, spaFallbackResp.StatusCode);
            var spaHtml = await spaFallbackResp.Content.ReadAsStringAsync();
            Assert.Contains("<html", spaHtml, StringComparison.OrdinalIgnoreCase);

            var missingApiResp = await client.GetAsync("/api/nonexistent-route-check");
            Assert.Equal(HttpStatusCode.NotFound, missingApiResp.StatusCode);
            Assert.Equal("application/json", missingApiResp.Content.Headers.ContentType?.MediaType);
        }

        // 3. Unauthenticated guard & Admin login
        var anonReports = await client.GetAsync("/api/reports");
        Assert.Equal(HttpStatusCode.Unauthorized, anonReports.StatusCode);

        var adminLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(adminEmail, adminPassword!));
        Assert.Equal(HttpStatusCode.OK, adminLogin.StatusCode);
        var adminToken = (await adminLogin.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        // 4. Register Citizen A, Citizen B, and Pending Authority
        var citAEmail = $"citA.{runId}@e2e.cityhero.ro";
        var citBEmail = $"citB.{runId}@e2e.cityhero.ro";
        var authEmail = $"auth.{runId}@e2e.cityhero.ro";

        var citAReg = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest("Citizen", "Citizen A E2E", citAEmail, ephemeralPass));
        Assert.Equal(HttpStatusCode.Created, citAReg.StatusCode);
        var citAToken = (await citAReg.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        var citBReg = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest("Citizen", "Citizen B E2E", citBEmail, ephemeralPass));
        Assert.Equal(HttpStatusCode.Created, citBReg.StatusCode);
        var citBToken = (await citBReg.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        var authReg = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
            "Authority", "Authority E2E", authEmail, ephemeralPass, $"Instituție E2E {runId}", cif));
        Assert.Equal(HttpStatusCode.Created, authReg.StatusCode);

        var blockedAuthLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(authEmail, ephemeralPass));
        Assert.Equal(HttpStatusCode.Forbidden, blockedAuthLogin.StatusCode);

        // 5. Admin approves Authority (E12) & cross-role RBAC checks
        var pendingMembers = await GetJsonAsync<List<InstitutionMemberDto>>(client, "/api/admin/members?status=pending", adminToken);
        var pendingMember = Assert.Single(pendingMembers, m => m.Email == authEmail);

        var approveResp = await PutJsonAsync(client, $"/api/admin/members/{pendingMember.UserId}", adminToken, new ReviewMemberRequest(true));
        Assert.Equal(HttpStatusCode.OK, approveResp.StatusCode);

        var authLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(authEmail, ephemeralPass));
        Assert.Equal(HttpStatusCode.OK, authLogin.StatusCode);
        var authToken = (await authLogin.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

        Assert.Equal(HttpStatusCode.Forbidden, (await SendGetAsync(client, "/api/authority/reports", citAToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await SendGetAsync(client, "/api/admin/members", authToken)).StatusCode);

        // 6. Photo upload & retrieval from persistent storage volume
        var photoPath = await UploadPngAsync(client, citAToken);
        var photoResp = await SendGetAsync(client, photoPath, citAToken);
        Assert.Equal(HttpStatusCode.OK, photoResp.StatusCode);
        Assert.Equal("image/png", photoResp.Content.Headers.ContentType?.MediaType);
        Assert.Equal(TinyPng.Length, (await photoResp.Content.ReadAsByteArrayAsync()).Length);

        // 7. Citizen A creates Report #1 (+10 XP) & GDPR anonymity check
        var categories = await GetJsonAsync<List<CategoryDto>>(client, "/api/categories", citAToken);
        Assert.NotEmpty(categories);
        var cat1 = categories[0].Id;
        var cat2 = categories.Count > 1 ? categories[1].Id : cat1;

        var create1Resp = await PostJsonAsync(client, "/api/reports", citAToken, new CreateReportRequest(
            cat1,
            $"EPIC 1 E2E report #{runId}: groapă severă pe carosabil.",
            5,
            baseLat,
            baseLon,
            photoPath,
            false));
        Assert.Equal(HttpStatusCode.Created, create1Resp.StatusCode);
        var created1 = (await create1Resp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Equal(10, created1.CurrentXp);

        var det1Resp = await SendGetAsync(client, $"/api/reports/{created1.Report.Id}", citBToken);
        Assert.Equal(HttpStatusCode.OK, det1Resp.StatusCode);
        var det1Raw = await det1Resp.Content.ReadAsStringAsync();
        Assert.DoesNotContain(citAEmail, det1Raw, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("Citizen A E2E", det1Raw, StringComparison.OrdinalIgnoreCase);

        // 8. Proximity rules: <10m auto-confirm (+2 XP) & 10-50m duplicate warning (409)
        var autoConfirmResp = await PostJsonAsync(client, "/api/reports", citBToken, new CreateReportRequest(
            cat1,
            $"Duplicate <10m check {runId} same category.",
            4,
            Math.Round(baseLat + 0.00003m, 6),
            baseLon,
            null,
            false));
        Assert.Equal(HttpStatusCode.OK, autoConfirmResp.StatusCode);
        var autoConfirmed = (await autoConfirmResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Equal("AutoConfirmed", autoConfirmed.Outcome);
        Assert.Equal(2, autoConfirmed.CurrentXp);

        var dupWarnResp = await PostJsonAsync(client, "/api/reports", citBToken, new CreateReportRequest(
            cat1,
            $"Duplicate 10-50m check {runId} same category.",
            3,
            Math.Round(baseLat + 0.00022m, 6),
            baseLon,
            null,
            false));
        Assert.Equal(HttpStatusCode.Conflict, dupWarnResp.StatusCode);
        var dupWarnBody = await dupWarnResp.Content.ReadAsStringAsync();
        Assert.Contains("NEARBY_DUPLICATE_WARNING", dupWarnBody, StringComparison.Ordinal);

        // 9. Report #2 voting (+2 XP, Heat Score rise) & anti-abuse guards (409)
        var create2Resp = await PostJsonAsync(client, "/api/reports", citAToken, new CreateReportRequest(
            cat2,
            $"EPIC 1 E2E voting & lifecycle report #{runId}.",
            5,
            Math.Round(baseLat + 0.0020m, 6),
            Math.Round(baseLon + 0.0020m, 6),
            null,
            false));
        Assert.Equal(HttpStatusCode.Created, create2Resp.StatusCode);
        var created2 = (await create2Resp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Equal(20, created2.CurrentXp);

        var voteResp = await PostJsonAsync(client, $"/api/reports/{created2.Report.Id}/votes", citBToken, new VoteReportRequest("Confirm"));
        Assert.Equal(HttpStatusCode.OK, voteResp.StatusCode);
        var voted = (await voteResp.Content.ReadFromJsonAsync<CreateReportResponse>(JsonOpts))!;
        Assert.Equal(4, voted.CurrentXp);
        Assert.True(voted.Report.HeatScore > created2.Report.HeatScore);

        Assert.Equal(
            HttpStatusCode.Conflict,
            (await PostJsonAsync(client, $"/api/reports/{created2.Report.Id}/votes", citBToken, new VoteReportRequest("Confirm"))).StatusCode);
        Assert.Equal(
            HttpStatusCode.Conflict,
            (await PostJsonAsync(client, $"/api/reports/{created2.Report.Id}/votes", citAToken, new VoteReportRequest("Confirm"))).StatusCode);

        // 10. Authority Heat Score queue + validation + full sequential lifecycle
        var queue = await GetJsonAsync<PagedReportsDto>(client, "/api/authority/reports?page=1&pageSize=20&sort=heat_desc", authToken);
        Assert.NotEmpty(queue.Items);
        var heats = queue.Items.Select(i => i.HeatScore).ToList();
        Assert.Equal(heats.OrderByDescending(h => h).ToList(), heats);

        Assert.Equal(
            HttpStatusCode.BadRequest,
            (await PutJsonAsync(client, $"/api/authority/reports/{created2.Report.Id}/status", authToken, new UpdateReportStatusRequest("Resolved", "Illegal jump"))).StatusCode);
        Assert.Equal(
            HttpStatusCode.BadRequest,
            (await PutJsonAsync(client, $"/api/authority/reports/{created2.Report.Id}/status", authToken, new UpdateReportStatusRequest("InReview", "   "))).StatusCode);

        foreach (var (nextStatus, note) in new[]
                 {
                     ("InReview", "Verificare demarată de autoritate (E2E)."),
                     ("InProgress", "Echipa de intervenție lucrează la fața locului (E2E)."),
                     ("Resolved", "Problema a fost remediată complet (E2E).")
                 })
        {
            var stepResp = await PutJsonAsync(
                client,
                $"/api/authority/reports/{created2.Report.Id}/status",
                authToken,
                new UpdateReportStatusRequest(nextStatus, note));
            Assert.Equal(HttpStatusCode.OK, stepResp.StatusCode);
        }

        // 11. Resolution XP bonus (+20 XP -> 40 XP), chronological history & City Health
        var citAProfile = await GetJsonAsync<CitizenProfileDto>(client, "/api/profile", citAToken);
        Assert.Equal(40, citAProfile.Xp);

        var det2 = await GetJsonAsync<ReportDetailsDto>(client, $"/api/reports/{created2.Report.Id}", citAToken);
        Assert.Equal("Resolved", det2.Status);
        Assert.Equal("Problema a fost remediată complet (E2E).", det2.LatestAuthorityNote);
        Assert.Equal(4, det2.History.Count);

        var cityHealth = await GetJsonAsync<CityHealthDto>(client, "/api/cityhealth", citAToken);
        Assert.InRange(cityHealth.CityHealth, 0, 100);
        Assert.Contains(cityHealth.Tier, new[] { "Degraded", "Renovation", "Green" });
    }

    private static async Task<string> UploadPngAsync(HttpClient client, string token)
    {
        using var form = new MultipartFormDataContent();
        var fileContent = new ByteArrayContent(TinyPng);
        fileContent.Headers.ContentType = new MediaTypeHeaderValue("image/png");
        form.Add(fileContent, "file", "e2e-check.png");

        using var req = new HttpRequestMessage(HttpMethod.Post, "/api/photos") { Content = form };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        var resp = await client.SendAsync(req);
        Assert.Equal(HttpStatusCode.Created, resp.StatusCode);
        using var doc = JsonDocument.Parse(await resp.Content.ReadAsStringAsync());
        return doc.RootElement.GetProperty("photoPath").GetString()!;
    }

    private static async Task<HttpResponseMessage> SendGetAsync(HttpClient client, string path, string token)
    {
        using var req = new HttpRequestMessage(HttpMethod.Get, path);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await client.SendAsync(req);
    }

    private static async Task<T> GetJsonAsync<T>(HttpClient client, string path, string token)
    {
        var resp = await SendGetAsync(client, path, token);
        resp.EnsureSuccessStatusCode();
        return (await resp.Content.ReadFromJsonAsync<T>(JsonOpts))!;
    }

    private static async Task<HttpResponseMessage> PostJsonAsync(HttpClient client, string path, string token, object payload)
    {
        using var req = new HttpRequestMessage(HttpMethod.Post, path) { Content = JsonContent.Create(payload) };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await client.SendAsync(req);
    }

    private static async Task<HttpResponseMessage> PutJsonAsync(HttpClient client, string path, string token, object payload)
    {
        using var req = new HttpRequestMessage(HttpMethod.Put, path) { Content = JsonContent.Create(payload) };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await client.SendAsync(req);
    }
}
