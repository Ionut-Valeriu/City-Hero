using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Net.Sockets;
using System.Text.Json;
using CityHero.Data;
using CityHero.Data.Entities;
using CityHero.DTOs;
using CityHero.DTOs.Admin;
using CityHero.DTOs.Auth;
using CityHero.Services;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace CityHero.Tests;

public sealed class SqlServerFactAttribute : FactAttribute
{
    public SqlServerFactAttribute()
    {
        if (!IsSqlServerReachable())
        {
            Skip = "SQL Server is not reachable on 127.0.0.1:1433 (start via podman-compose up -d db).";
        }
    }

    private static bool IsSqlServerReachable()
    {
        try
        {
            using var tcp = new TcpClient();
            var task = tcp.ConnectAsync("127.0.0.1", 1433);
            return task.Wait(TimeSpan.FromMilliseconds(500)) && tcp.Connected;
        }
        catch
        {
            return false;
        }
    }
}

public class Sprint1EndToEndIntegrationTests : IClassFixture<WebApplicationFactory<Program>>
{
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        PropertyNameCaseInsensitive = true
    };

    private readonly WebApplicationFactory<Program> _factory;

    public Sprint1EndToEndIntegrationTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    [SqlServerFact]
    public async Task CitizenRegisterLogin_DuplicateEmail_AndRbacGuard()
    {
        var client = _factory.CreateClient();
        var run = Guid.NewGuid().ToString("N")[..8];
        var email = $"citizen.{run}@test.local";
        int? createdUserId = null;

        try
        {
            // 1. Register Citizen -> 201 Created + JWT
            var regResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
                "Citizen", "Ion Cetatean", email, "Password123!"));
            Assert.Equal(HttpStatusCode.Created, regResp.StatusCode);

            var regBody = await regResp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts);
            Assert.NotNull(regBody);
            Assert.False(regBody!.PendingApproval);
            Assert.False(string.IsNullOrWhiteSpace(regBody.Token));
            Assert.Equal("Citizen", regBody.User.Role);
            createdUserId = regBody.User.Id;

            // 2. Duplicate email -> 409 Conflict
            var dupResp = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
                "Citizen", "Ion Dup", email.ToUpperInvariant(), "Password123!"));
            Assert.Equal(HttpStatusCode.Conflict, dupResp.StatusCode);

            // 3. Wrong password -> 401 Unauthorized
            var badLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(email, "WrongPass123!"));
            Assert.Equal(HttpStatusCode.Unauthorized, badLogin.StatusCode);

            // 4. Valid login -> 200 OK
            var loginResp = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(email, "Password123!"));
            Assert.Equal(HttpStatusCode.OK, loginResp.StatusCode);
            var loginBody = await loginResp.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts);
            Assert.NotNull(loginBody?.Token);

            // 5. Authenticated /api/auth/me -> 200 OK
            using var meReq = new HttpRequestMessage(HttpMethod.Get, "/api/auth/me");
            meReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", loginBody!.Token);
            var meResp = await client.SendAsync(meReq);
            Assert.Equal(HttpStatusCode.OK, meResp.StatusCode);

            // 6. Citizen calling Admin endpoint -> 403 Forbidden
            using var adminReq = new HttpRequestMessage(HttpMethod.Get, "/api/admin/members");
            adminReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", loginBody.Token);
            var adminResp = await client.SendAsync(adminReq);
            Assert.Equal(HttpStatusCode.Forbidden, adminResp.StatusCode);

            // 7. Unauthenticated Admin endpoint -> 401 Unauthorized
            var unauthResp = await client.GetAsync("/api/admin/members");
            Assert.Equal(HttpStatusCode.Unauthorized, unauthResp.StatusCode);
        }
        finally
        {
            if (createdUserId.HasValue)
            {
                await CleanupUsersAsync([createdUserId.Value], null);
            }
        }
    }

    [SqlServerFact]
    public async Task AuthorityPending_BlockedLoginAndApi_AdminApproveAndRejectFlow()
    {
        var client = _factory.CreateClient();
        var run = Guid.NewGuid().ToString("N")[..6];
        var cif = $"{Random.Shared.Next(100000, 999999)}";
        var auth1Email = $"auth1.{run}@primaria.local";
        var auth2Email = $"auth2.{run}@primaria.local";
        var adminEmail = $"admin.{run}@cityhero.local";
        const string password = "Password123!";

        int? adminId = null;
        int? auth1Id = null;
        int? auth2Id = null;

        try
        {
            // Seed ephemeral Admin for this test run (never depends on production seed plaintext)
            adminId = await CreateEphemeralAdminAsync(adminEmail, password);

            // 1. Register two Authority accounts sharing the same CIF (atomic upsert in usp_RegisterAuthority)
            var reg1 = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
                "Authority", "Maria Auth", auth1Email, password, "Primaria Test", cif));
            Assert.Equal(HttpStatusCode.Created, reg1.StatusCode);
            var reg1Body = await reg1.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts);
            Assert.True(reg1Body!.PendingApproval);
            Assert.Null(reg1Body.Token);
            auth1Id = reg1Body.User.Id;

            var reg2 = await client.PostAsJsonAsync("/api/auth/register", new RegisterRequest(
                "Authority", "George Auth", auth2Email, password, "Primaria Test Duplicate", cif));
            Assert.Equal(HttpStatusCode.Created, reg2.StatusCode);
            var reg2Body = await reg2.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts);
            Assert.True(reg2Body!.PendingApproval);
            auth2Id = reg2Body.User.Id;

            // 2. Unapproved Authority login -> 403 INSTITUTION_NOT_APPROVED
            var blockedLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(auth1Email, password));
            Assert.Equal(HttpStatusCode.Forbidden, blockedLogin.StatusCode);
            var blockedErr = await blockedLogin.Content.ReadFromJsonAsync<ApiErrorResponse>(JsonOpts);
            Assert.Equal("INSTITUTION_NOT_APPROVED", blockedErr?.Code);

            // 3. Even a forged/pre-issued JWT for unapproved Authority is blocked by ActiveAccountHandler
            using (var scope = _factory.Services.CreateScope())
            {
                var jwtSvc = scope.ServiceProvider.GetRequiredService<IJwtTokenService>();
                var (forgedToken, _) = jwtSvc.GenerateToken(new User
                {
                    Id = auth1Id.Value,
                    Email = auth1Email,
                    FullName = "Maria Auth",
                    RoleCode = "Authority"
                });
                using var meReq = new HttpRequestMessage(HttpMethod.Get, "/api/auth/me");
                meReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", forgedToken);
                var meBlocked = await client.SendAsync(meReq);
                Assert.Equal(HttpStatusCode.Forbidden, meBlocked.StatusCode);
            }

            // 4. Admin logs in -> lists pending members -> approves auth1, rejects auth2
            var adminLogin = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(adminEmail, password));
            Assert.Equal(HttpStatusCode.OK, adminLogin.StatusCode);
            var adminToken = (await adminLogin.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

            using (var listReq = new HttpRequestMessage(HttpMethod.Get, "/api/admin/members?status=pending"))
            {
                listReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", adminToken);
                var listResp = await client.SendAsync(listReq);
                Assert.Equal(HttpStatusCode.OK, listResp.StatusCode);
                var pending = await listResp.Content.ReadFromJsonAsync<List<InstitutionMemberDto>>(JsonOpts);
                Assert.Contains(pending!, m => m.UserId == auth1Id && m.FiscalCode == cif);
                Assert.Contains(pending!, m => m.UserId == auth2Id && m.FiscalCode == cif);
            }

            // Approve auth1 -> 200 OK
            using (var approveReq = new HttpRequestMessage(HttpMethod.Put, $"/api/admin/members/{auth1Id}"))
            {
                approveReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", adminToken);
                approveReq.Content = JsonContent.Create(new ReviewMemberRequest(true));
                var approveResp = await client.SendAsync(approveReq);
                Assert.Equal(HttpStatusCode.OK, approveResp.StatusCode);
                var updated = await approveResp.Content.ReadFromJsonAsync<InstitutionMemberDto>(JsonOpts);
                Assert.NotNull(updated?.ApprovedAt);
            }

            // Attempt to reject already-approved auth1 -> 409 ALREADY_APPROVED
            using (var badRejectReq = new HttpRequestMessage(HttpMethod.Put, $"/api/admin/members/{auth1Id}"))
            {
                badRejectReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", adminToken);
                badRejectReq.Content = JsonContent.Create(new ReviewMemberRequest(false));
                var badRejectResp = await client.SendAsync(badRejectReq);
                Assert.Equal(HttpStatusCode.Conflict, badRejectResp.StatusCode);
            }

            // Reject pending auth2 -> 204 NoContent
            using (var rejectReq = new HttpRequestMessage(HttpMethod.Put, $"/api/admin/members/{auth2Id}"))
            {
                rejectReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", adminToken);
                rejectReq.Content = JsonContent.Create(new ReviewMemberRequest(false));
                var rejectResp = await client.SendAsync(rejectReq);
                Assert.Equal(HttpStatusCode.NoContent, rejectResp.StatusCode);
            }
            auth2Id = null; // already deleted on reject

            // 5. Approved auth1 can now log in and call /api/auth/me, but still gets 403 on Admin routes
            var auth1Login = await client.PostAsJsonAsync("/api/auth/login", new LoginRequest(auth1Email, password));
            Assert.Equal(HttpStatusCode.OK, auth1Login.StatusCode);
            var auth1Token = (await auth1Login.Content.ReadFromJsonAsync<AuthResponse>(JsonOpts))!.Token!;

            using (var meReq = new HttpRequestMessage(HttpMethod.Get, "/api/auth/me"))
            {
                meReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth1Token);
                var meResp = await client.SendAsync(meReq);
                Assert.Equal(HttpStatusCode.OK, meResp.StatusCode);
            }

            using (var adminReq = new HttpRequestMessage(HttpMethod.Get, "/api/admin/members"))
            {
                adminReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth1Token);
                var adminForbidden = await client.SendAsync(adminReq);
                Assert.Equal(HttpStatusCode.Forbidden, adminForbidden.StatusCode);
            }
        }
        finally
        {
            var ids = new[] { adminId, auth1Id, auth2Id }.Where(id => id.HasValue).Select(id => id!.Value).ToArray();
            await CleanupUsersAsync(ids, cif);
        }
    }

    [SqlServerFact]
    public async Task DatabaseTriggers_EnforceRoleImmutability_AndAuthorityOnlyInstitutionMembers()
    {
        var run = Guid.NewGuid().ToString("N")[..8];
        var cif = $"{Random.Shared.Next(100000, 999999)}";
        int? citizenId = null;

        try
        {
            using var scope = _factory.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();

            var citizen = new User
            {
                RoleCode = "Citizen",
                FullName = "Trigger Test Citizen",
                Email = $"trig.{run}@test.local",
                PasswordHash = "hash-value"
            };
            db.Users.Add(citizen);
            await db.SaveChangesAsync();
            citizenId = citizen.Id;

            var inst = new Institution { Name = "Trigger Inst", FiscalCode = cif };
            db.Institutions.Add(inst);
            await db.SaveChangesAsync();

            // trUsers_RoleChange -> SQL error 50001
            var roleEx = await Assert.ThrowsAsync<SqlException>(() =>
                db.Database.ExecuteSqlInterpolatedAsync($"UPDATE Users SET RoleCode = 'Admin' WHERE Id = {citizen.Id}"));
            Assert.Equal(50001, roleEx.Number);

            // trInstitutionMembers_Role -> SQL error 50002
            var memberEx = await Assert.ThrowsAsync<SqlException>(() =>
                db.Database.ExecuteSqlInterpolatedAsync(
                    $"INSERT INTO InstitutionMembers (UserId, InstitutionId) VALUES ({citizen.Id}, {inst.Id})"));
            Assert.Equal(50002, memberEx.Number);
        }
        finally
        {
            var ids = citizenId.HasValue ? new[] { citizenId.Value } : Array.Empty<int>();
            await CleanupUsersAsync(ids, cif);
        }
    }

    private async Task<int> CreateEphemeralAdminAsync(string email, string password)
    {
        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();
        var passwordService = scope.ServiceProvider.GetRequiredService<IPasswordService>();

        var admin = new User
        {
            RoleCode = "Admin",
            FullName = "Test Admin",
            Email = email,
            PasswordHash = string.Empty
        };
        admin.PasswordHash = passwordService.HashPassword(admin, password);
        db.Users.Add(admin);
        await db.SaveChangesAsync();
        return admin.Id;
    }

    private async Task CleanupUsersAsync(int[] userIds, string? fiscalCode)
    {
        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<CityHeroDbContext>();

        if (userIds.Length > 0)
        {
            var members = await db.InstitutionMembers.Where(m => userIds.Contains(m.UserId)).ToListAsync();
            db.InstitutionMembers.RemoveRange(members);
            await db.SaveChangesAsync();

            var users = await db.Users.Where(u => userIds.Contains(u.Id)).ToListAsync();
            db.Users.RemoveRange(users);
            await db.SaveChangesAsync();
        }

        if (!string.IsNullOrWhiteSpace(fiscalCode))
        {
            var inst = await db.Institutions.FirstOrDefaultAsync(i => i.FiscalCode == fiscalCode);
            if (inst is not null)
            {
                db.Institutions.Remove(inst);
                await db.SaveChangesAsync();
            }
        }
    }
}
